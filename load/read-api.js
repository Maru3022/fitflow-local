import http from 'k6/http';
import { check, sleep } from 'k6';

const base = (__ENV.BASE_URL || 'http://host.docker.internal:5173').replace(/\/$/, '');
const users = Number(__ENV.USERS || 20);
if (!Number.isInteger(users) || users < 1 || users > 200) {
  throw new Error('USERS must be an integer between 1 and 200');
}
export const options = {
  setupTimeout: '5m',
  stages: [
    { duration: '30s', target: Math.min(5, users) },
    { duration: '1m', target: users },
    { duration: '2m', target: users },
    { duration: '30s', target: 0 },
  ],
  thresholds: {
    'http_req_failed{phase:read}': ['rate<0.01'],
    'http_req_duration{phase:read}': ['p(95)<500', 'p(99)<1000'],
    checks: ['rate>0.99'],
  },
};

// Creates isolated test accounts. Run only on a disposable test database.
export function setup() {
  const run = `${Date.now()}_${Math.floor(Math.random() * 1000000)}`;
  const tokens = [];
  for (let i = 0; i < users; i++) {
    const response = http.post(`${base}/api/v1/auth/register`, JSON.stringify({
      username: `load_${run}_${i}`,
      email: `load_${run}_${i}@example.com`,
      fullName: 'Load Test',
      password: `Load-${run}-Aa1!`,
    }), { headers: { 'Content-Type': 'application/json' }, tags: { phase: 'setup' } });
    if (response.status !== 200 && response.status !== 201) {
      throw new Error(`Registration failed: HTTP ${response.status}`);
    }
    const token = response.json('accessToken');
    if (!token) throw new Error('Registration returned no token');
    tokens.push(token);
    sleep(0.3);
  }
  return tokens;
}

export default function (tokens) {
  const response = http.get(`${base}/api/v1/users/me`, {
    headers: { Authorization: `Bearer ${tokens[(__VU - 1) % tokens.length]}` },
    tags: { phase: 'read', name: 'GET /api/v1/users/me' },
  });
  check(response, {
    'profile is available': r => r.status === 200,
    'profile has identity': r => {
      try { return Boolean(r.json('id')); } catch (_) { return false; }
    },
  });
  sleep(0.5);
}
