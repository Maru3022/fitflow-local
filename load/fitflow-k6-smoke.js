import http from 'k6/http';
import { check, sleep } from 'k6';

export const options = {
  vus: 2,
  duration: '15s',
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<500'],
    checks: ['rate>0.99'],
  },
};

export default function () {
  const gateway = http.get('http://127.0.0.1:8075/actuator/health/readiness', {
    tags: { check: 'gateway-readiness' },
  });
  check(gateway, { 'gateway readiness responds': (r) => r.status === 200 });

  const frontend = http.get('http://127.0.0.1:5173/healthz', {
    tags: { check: 'frontend-health' },
  });
  check(frontend, {
    'frontend health is exact endpoint': (r) => r.status === 200 && r.body.trim() === 'ok',
  });
  sleep(1);
}
