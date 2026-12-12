const https = require('https');
const { URL } = require('url');

const BASE = process.env.GREETER_BASE_URL;

function post(bodyObj, rawBody) {
  const u = new URL(BASE.replace(/\/$/, '') + '/greetings');
  const body = rawBody !== undefined ? rawBody : JSON.stringify(bodyObj);
  const opts = {
    method: 'POST',
    hostname: u.hostname,
    path: u.pathname,
    headers: {
      'Content-Type': 'application/json',
      'Idempotency-Key': `canary-${Date.now()}-${Math.random().toString(16).slice(2)}`,
      'x-greeter-synthetic': 'true',
    },
  };
  return new Promise((resolve, reject) => {
    const req = https.request(opts, (res) => {
      let data = '';
      res.on('data', (c) => (data += c));
      res.on('end', () => resolve({ status: res.statusCode, body: data }));
    });
    req.on('error', reject);
    req.write(body);
    req.end();
  });
}

const handler = async function () {
  // Check 1: valid greeting increments.
  const guest = `canary guest ${Date.now()}`;
  const r1 = await post({ name: guest });
  const r2 = await post({ name: guest });
  if (r1.status < 200 || r1.status >= 300 || r2.status < 200 || r2.status >= 300) {
    throw new Error(`valid greeting not 2xx: ${r1.status}/${r2.status}`);
  }
  const c1 = JSON.parse(r1.body).count;
  const c2 = JSON.parse(r2.body).count;
  if (!(typeof c1 === 'number' && typeof c2 === 'number' && c2 > c1)) {
    throw new Error(`count did not increment: ${c1} -> ${c2}`);
  }

  // Check 2: malformed body -> 400.
  const bad = await post(null, '{"name": ');
  if (bad.status !== 400) throw new Error(`malformed not 400: ${bad.status}`);
};

exports.handler = handler;
