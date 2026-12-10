import http from 'k6/http';
import { check, sleep } from 'k6';

const baseUrl = __ENV.BASE_URL || 'http://127.0.0.1:8075';
const accessToken = __ENV.ACCESS_TOKEN || '';

export const options = {
  summaryTrendStats: ['avg', 'min', 'med', 'max', 'p(50)', 'p(90)', 'p(95)', 'p(99)'],
  scenarios: {
    baseline: {
      executor: 'constant-vus',
      exec: 'authorizedProbe',
      vus: 2,
      duration: '2m',
      startTime: '0s',
      gracefulStop: '30s',
    },
    average: {
      executor: 'ramping-vus',
      exec: 'authorizedProbe',
      startVUs: 5,
      stages: [
        { duration: '2m', target: 20 },
        { duration: '5m', target: 20 },
        { duration: '2m', target: 0 },
      ],
      startTime: '2m10s',
      gracefulStop: '30s',
    },
    spike: {
      executor: 'ramping-vus',
      exec: 'authorizedProbe',
      startVUs: 1,
      stages: [
        { duration: '20s', target: 50 },
        { duration: '30s', target: 50 },
        { duration: '20s', target: 1 },
      ],
      startTime: '11m',
      gracefulStop: '30s',
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<1000', 'p(99)<2000'],
  },
};

export function authorizedProbe() {
  const headers = accessToken
    ? { Authorization: `Bearer ${accessToken}` }
    : {};

  const readiness = http.get(`${baseUrl}/actuator/health/readiness`, {
    headers,
    tags: { endpoint: 'readiness' },
  });
  check(readiness, {
    'readiness 200': (r) => r.status === 200,
  });

  const me = http.get(`${baseUrl}/api/v1/users/me`, {
    headers,
    tags: { endpoint: 'users-me' },
  });
  check(me, {
    'protected endpoint responds': (r) => r.status === 200 || r.status === 401,
  });

  sleep(1);
}
