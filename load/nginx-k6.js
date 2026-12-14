import http from 'k6/http';
import { check } from 'k6';

const base = (__ENV.BASE_URL || 'http://127.0.0.1:18080').replace(/\/$/, '');

export const options = {
  scenarios: {
    ramp: {
      executor: 'ramping-vus',
      startVUs: 1,
      stages: [
        { duration: '30s', target: 10 },
        { duration: '1m', target: 25 },
        { duration: '1m', target: 50 },
        { duration: '30s', target: 0 },
      ],
      gracefulRampDown: '10s',
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<200', 'p(99)<500'],
    checks: ['rate>0.99'],
  },
};

export default function () {
  const response = http.get(`${base}/healthz`, { tags: { route: 'nginx-healthz' } });
  check(response, {
    'Nginx health endpoint returns 200': (r) => r.status === 200,
    'Nginx health body is exact': (r) => r.body.trim() === 'ok',
    'security header is present': (r) => r.headers['X-Content-Type-Options'] === 'nosniff',
  });
}
