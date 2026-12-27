import http from 'k6/http';
import { check, sleep } from 'k6';
import { Counter } from 'k6/metrics';

const authFailures = new Counter('fitflow_auth_failures');
const baseUrl = (__ENV.BASE_URL || 'http://127.0.0.1:8075').replace(/\/$/, '');

export const options = {
  scenarios: {
    smoke: {
      executor: 'constant-vus',
      vus: 1,
      duration: '15s',
    },
  },
  summaryTrendStats: ['avg', 'min', 'med', 'max', 'p(50)', 'p(90)', 'p(95)', 'p(99)'],
  thresholds: {
    fitflow_auth_failures: ['count==0'],
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<1500', 'p(99)<3000'],
    checks: ['rate>0.99'],
  },
};

export default function () {
  const suffix = `${__VU}_${__ITER}_${Date.now()}`;
  const password = 'K6-Test-Password-42!';
  const email = `k6_${suffix}@example.test`;

  const register = http.post(
    `${baseUrl}/api/v1/auth/register`,
    JSON.stringify({
      username: `k6_${suffix}`,
      email,
      fullName: 'FitFlow K6 Test',
      password,
    }),
    { headers: { 'Content-Type': 'application/json' } },
  );

  const registered = check(register, {
    'register succeeds': (r) => r.status === 200 || r.status === 201,
  });
  if (!registered) {
    authFailures.add(1);
    const correlationId = register.headers['X-Correlation-Id'] || register.headers['X-Request-ID'] || 'unavailable';
    const contentType = register.headers['Content-Type'] || 'unavailable';
    console.error(JSON.stringify({
      event: 'fitflow_auth_register_failed',
      status: register.status,
      contentType,
      correlationId,
    }));
    sleep(1);
    return;
  }

  // Registration and login both match /api/v1/auth/** and share the
  // anonymous IP bucket (1 token/second, burst 5). Pace them rather than
  // weakening the production rate limiter or accepting HTTP 429.
  sleep(1);

  const login = http.post(
    `${baseUrl}/api/v1/auth/login`,
    JSON.stringify({ login: email, password }),
    { headers: { 'Content-Type': 'application/json' } },
  );

  const loggedIn = check(login, {
    'login 200': (r) => r.status === 200,
  });
  if (!loggedIn) {
    authFailures.add(1);
    sleep(1);
    return;
  }

  const accessToken = login.json('accessToken');
  const tokenPresent = check(accessToken, {
    'login returns access token': (token) => Boolean(token),
  });
  if (!tokenPresent) {
    authFailures.add(1);
    return;
  }

  if (accessToken) {
    const me = http.get(`${baseUrl}/api/v1/users/me`, {
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    const profileLoaded = check(me, {
      'me 200': (r) => r.status === 200,
    });
    if (!profileLoaded) {
      authFailures.add(1);
    }
  }

  sleep(1);
}
