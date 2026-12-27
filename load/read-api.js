import http from 'k6/http';
import { check, sleep } from 'k6';

const base = (__ENV.BASE_URL || 'http://host.docker.internal:5173').replace(/\/$/, '');
const profileName = __ENV.PROFILE || 'load';
const profiles = {
  smoke: {
    users: 1,
    stages: [{ duration: '10s', target: 1 }, { duration: '5s', target: 0 }],
  },
  load: {
    users: 20,
    stages: [
      { duration: '30s', target: 5 },
      { duration: '1m', target: 20 },
      { duration: '2m', target: 20 },
      { duration: '30s', target: 0 },
    ],
  },
  stress: {
    users: 50,
    stages: [
      { duration: '30s', target: 10 },
      { duration: '30s', target: 25 },
      { duration: '1m', target: 50 },
      { duration: '1m', target: 50 },
      { duration: '30s', target: 25 },
      { duration: '30s', target: 0 },
    ],
  },
  spike: {
    users: 50,
    stages: [
      { duration: '5s', target: 1 },
      { duration: '5s', target: 50 },
      { duration: '30s', target: 50 },
      { duration: '5s', target: 1 },
      { duration: '10s', target: 0 },
    ],
  },
  soak: {
    users: 20,
    stages: [
      { duration: '30s', target: 5 },
      { duration: '30s', target: 20 },
      { duration: '30m', target: 20 },
      { duration: '30s', target: 0 },
    ],
  },
};
const profile = profiles[profileName];
if (!profile) {
  throw new Error(`Unknown PROFILE "${profileName}"; choose smoke, load, stress, spike, or soak`);
}

export const options = {
  setupTimeout: '5m',
  summaryTrendStats: ['avg', 'min', 'med', 'max', 'p(50)', 'p(90)', 'p(95)', 'p(99)'],
  stages: profile.stages,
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
  for (let i = 0; i < profile.users; i++) {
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
