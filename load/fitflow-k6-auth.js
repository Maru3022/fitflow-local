import http from 'k6/http';
import { check, sleep } from 'k6';
import { Counter } from 'k6/metrics';

const authFailures = new Counter('fitflow_auth_failures');

export const options = {
  scenarios: {
    smoke: {
      executor: 'constant-vus',
      vus: 1,
      duration: '15s',
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.05'],
    http_req_duration: ['p(95)<1500'],
  },
};

export default function () {
  const suffix = `${__VU}_${__ITER}_${Date.now()}`;
  const password = 'K6-Test-Password-42!';
  const email = `k6_${suffix}@example.test`;

  const register = http.post(
    'http://127.0.0.1:8077/api/v1/auth/register',
    JSON.stringify({
      username: `k6_${suffix}`,
      email,
      fullName: 'FitFlow K6 Test',
      password,
    }),
    { headers: { 'Content-Type': 'application/json' } },
  );

  const registered = check(register, {
    'register 200': (r) => r.status === 200 || r.status === 201,
  });
  if (!registered) {
    authFailures.add(1);
    sleep(1);
    return;
  }

  const login = http.post(
    'http://127.0.0.1:8077/api/v1/auth/login',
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

  let accessToken = '';
  try {
    accessToken = login.json('accessToken');
  } catch (_) {
    authFailures.add(1);
  }

  if (accessToken) {
    const me = http.get('http://127.0.0.1:8077/api/v1/users/me', {
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    check(me, {
      'me 200': (r) => r.status === 200,
    });
  }

  sleep(1);
}
