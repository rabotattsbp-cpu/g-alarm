import assert from 'node:assert/strict';
const base = new URL(process.env.CI_PAGES_URL);
const expected = process.env.CI_COMMIT_SHA;
assert.match(expected, /^[a-f0-9]{40}$/);
const token = process.env.G_ALARM_PAGES_READ_TOKEN;
async function get(path) {
  const url = new URL(path, base.href.replace(/\/?$/, '/'));
  url.searchParams.set('_verify', Date.now().toString());
  const response = await fetch(url, {
    redirect: 'manual', cache: 'no-store', signal: AbortSignal.timeout(12000),
    headers: token ? { Authorization: 'Bearer ' + token } : {}
  });
  if (response.status === 401 || response.status === 403 || response.status >= 300 && response.status < 400) {
    throw new Error('ACCESS_BLOCKED HTTP ' + response.status + ': Pages login/access required');
  }
  if (!response.ok) throw new Error('HTTP ' + response.status + ' ' + path);
  return response.text();
}
for (let attempt = 1; attempt <= 8; attempt++) {
  try {
    const data = JSON.parse(await get('version.json'));
    assert.equal(data.build, expected, 'Live manifest must identify current deployment');
    const html = await get('index.html');
    assert(html.includes('name="g-alarm-build" content="' + expected + '"'), 'Live HTML must match manifest');
    const worker = await get('sw.js');
    assert(worker.includes('const BUILD="' + expected + '"'), 'Live offline worker must match manifest');
    console.log('LIVE VERIFIED ' + expected + (token ? ' (authenticated)' : ' (anonymous)'));
    process.exit(0);
  } catch (error) {
    console.error('Live check ' + attempt + ': ' + error.message);
    if (error.message.startsWith('ACCESS_BLOCKED')) process.exit(2);
    if (attempt === 8) process.exit(1);
    await new Promise(resolve => setTimeout(resolve, 10000));
  }
}
