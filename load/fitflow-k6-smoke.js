import http from 'k6/http';
import { check, sleep } from 'k6';

const baseUrl = (__ENV.BASE_URL || 'http://127.0.0.1:8075').replace(/\/$/, '');
const managementBase = (__ENV.MANAGEMENT_URL || baseUrl.replace(/:8075$/, ':8081')).replace(/\/$/, '');

export const options = {
  vus: 1,
  duration: '15s',
  summaryTrendStats: ['avg', 'min', 'med', 'max', 'p(50)', 'p(90)', 'p(95)', 'p(99)'],
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<1500'],
    checks: ['rate>0.99'],
  },
};

export default function () {
  const gateway = http.get(`${managementBase}/actuator/health/readiness`, {
    tags: { check: 'gateway-readiness' },
  });
  check(gateway, {
    'gateway readiness responds': (r) => r.status === 200,
  });

  sleep(0.5);
}
