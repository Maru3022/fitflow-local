import http from 'k6/http';
import { check, sleep } from 'k6';

const base = (__ENV.BASE_URL || 'http://127.0.0.1:8075').replace(/\/$/, '');
const managementBase = (__ENV.MANAGEMENT_URL || base.replace(/:8075$/, ':8081')).replace(/\/$/, '');
// Each VU has its own JS runtime; reuse its token instead of repeatedly hitting the
// anonymous per-IP auth limiter. Refresh before the default 15-minute token expiry.
let cachedAccessToken = null;
let refreshTokenAt = 0;
const TOKEN_REFRESH_INTERVAL_MS = 10 * 60 * 1000;
const profileName = __ENV.PROFILE || 'smoke';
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
    'http_req_failed{phase:business}': ['rate<0.01'],
    'http_req_duration{phase:business,service:gateway}': ['p(95)<1500', 'p(99)<3000'],
    'http_req_duration{phase:business,service:auth}': ['p(95)<2500', 'p(99)<4000'],
    'http_req_duration{phase:business,service:training}': ['p(95)<1500', 'p(99)<3000'],
    'http_req_duration{phase:business,service:nutrition}': ['p(95)<1500', 'p(99)<3000'],
    'http_req_duration{phase:business,service:recommendation}': ['p(95)<1500', 'p(99)<3000'],
    checks: ['rate>0.99'],
  },
};

export function setup() {
  const run = `${Date.now()}_${Math.floor(Math.random() * 1000000)}`;
  const users = [];
  for (let i = 0; i < profile.users; i++) {
    const email = `k6_${run}_${i}@example.test`;
    const password = `Load-${run}-Aa1!`;
    const response = http.post(`${base}/api/v1/auth/register`, JSON.stringify({
      username: `k6_${run}_${i}`,
      email,
      fullName: 'FitFlow K6 Test',
      password,
    }), {
      headers: { 'Content-Type': 'application/json' },
      tags: { phase: 'setup', service: 'auth', name: 'POST /api/v1/auth/register' },
    });
    if (response.status !== 200 && response.status !== 201) {
      throw new Error(`Disposable account registration failed: HTTP ${response.status}`);
    }
    users.push({ email, password });
    sleep(1);
  }
  return users;
}

export default function (users) {
  const user = users[__VU - 1];
  if (!user) throw new Error(`No disposable account assigned to VU ${__VU}`);

  // Authenticate once per VU, with staggered first logins to respect the
  // anonymous per-IP auth rate limiter. Refresh before the access token expires.
  if (!cachedAccessToken || Date.now() >= refreshTokenAt) {
    if (!cachedAccessToken) sleep(__VU);

    const login = http.post(`${base}/api/v1/auth/login`, JSON.stringify({
      login: user.email,
      password: user.password,
    }), {
      headers: { 'Content-Type': 'application/json' },
      tags: { phase: 'business', service: 'auth', name: 'POST /api/v1/auth/login' },
    });
    const loginOk = check(login, {
      'auth login succeeds': r => r.status === 200,
      'auth returns access token': r => {
        try { return Boolean(r.json('accessToken')); } catch (_) { return false; }
      },
    });
    if (!loginOk) {
      cachedAccessToken = null;
      refreshTokenAt = 0;
      sleep(1);
      return;
    }

    cachedAccessToken = login.json('accessToken');
    refreshTokenAt = Date.now() + TOKEN_REFRESH_INTERVAL_MS;
  }

  const token = cachedAccessToken;
  const headers = {
    Authorization: `Bearer ${token}`,
    'Content-Type': 'application/json',
  };
  const get = (url, service, name) => http.get(`${base}${url}`, {
    headers,
    tags: { phase: 'business', service, name },
  });
  const post = (url, body, service, name) => http.post(`${base}${url}`, JSON.stringify(body), {
    headers,
    tags: { phase: 'business', service, name },
  });

  const readiness = http.get(`${managementBase}/actuator/health/readiness`, {
    tags: { phase: 'business', service: 'gateway', name: 'GET /actuator/health/readiness' },
  });
  check(readiness, { 'gateway readiness responds': r => r.status === 200 });

  const profileResponse = get('/api/v1/users/me', 'training', 'GET /api/v1/users/me');
  check(profileResponse, { 'authenticated profile is available': r => r.status === 200 });

  const today = new Date().toISOString().slice(0, 10);
  const training = post('/api/v1/trainings', {
    training_date: today,
    training_name: 'K6 disposable workout',
    training_status: 'PLANNED',
    durationMinutes: 45,
    sets: [],
  }, 'training', 'POST /api/v1/trainings');
  check(training, { 'training workflow accepts test record': r => r.status === 202 });

  const meal = post('/api/v1/meal-logs', {
    foodName: 'K6 disposable meal',
    calories: 420,
    protein: 30,
    carbs: 45,
    fats: 12,
    consumedAt: new Date().toISOString(),
  }, 'nutrition', 'POST /api/v1/meal-logs');
  const mealCreated = check(meal, {
    'nutrition workflow accepts test record': r => r.status === 200 || r.status === 201,
  });
  if (mealCreated) {
    const mealId = meal.json('id');
    const meals = get('/api/v1/meal-logs', 'nutrition', 'GET /api/v1/meal-logs');
    check(meals, {
      'nutrition record is returned': r => {
        try {
          const records = Array.isArray(r.json()) ? r.json() : r.json('content') || [];
          return r.status === 200 && records.some(record => record.id === mealId);
        } catch (_) {
          return false;
        }
      },
    });
  }

  const tips = get('/api/v1/tips', 'nutrition', 'GET /api/v1/tips');
  check(tips, { 'nutrition recommendations respond': r => r.status === 200 });

  const advice = get('/api/v1/advice', 'nutrition', 'GET /api/v1/advice');
  check(advice, { 'nutrition advice responds': r => r.status === 200 });

  const feed = get('/api/v1/feed/trending', 'recommendation', 'GET /api/v1/feed/trending');
  check(feed, { 'recommendation feed responds': r => r.status === 200 });

  sleep(1);
}
