// Loads the real extension into a real browser, on a stand-in for YouTube
// Music, connected to the app's real server. Run from the project root:
//   node extension_test/test.js
process.env.PW_EXPERIMENTAL_SERVICE_WORKER_NETWORK_EVENTS = '1';
const { chromium } = require('playwright');
const { spawn } = require('child_process');
const fs = require('fs');
const http = require('http');
const os = require('os');
const path = require('path');

const root = path.join(__dirname, '..');
let latest, seen = false, failed = 0;
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function expect(what, test) {
  for (let i = 0; i < 100; i++) {
    if (seen && test(latest)) return console.log('ok    ' + what);
    await sleep(100);
  }
  failed++;
  console.log('FAIL  ' + what + '\n      ' + JSON.stringify(latest));
}

/** What a web page trying to snoop gets. */
const knock = (origin, host = '127.0.0.1:47823') => new Promise((done) => {
  const r = http.get({ port: 47823, host: '127.0.0.1', headers: { origin, host, connection: 'Upgrade',
    upgrade: 'websocket', 'sec-websocket-version': 13, 'sec-websocket-key': 'dGhlIHNhbXBsZSBub25jZQ==' } }, (x) => done(x.statusCode));
  r.on('upgrade', () => done(101));
});

(async () => {
  const peer = spawn('dart', ['run', 'extension_test/peer.dart'], { cwd: root, stdio: ['pipe', 'pipe', 'inherit'] });
  let buffer = '';
  peer.stdout.on('data', (d) => {
    buffer += d;
    const lines = buffer.split('\n');
    buffer = lines.pop();
    for (const l of lines) if (/^(null|\{)/.test(l)) { latest = JSON.parse(l); seen = true; }
  });
  const send = (name, value) => peer.stdin.write(JSON.stringify({ name, value }) + '\n');

  const folder = path.join(root, 'extension');
  const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'wos-'));
  const browser = await chromium.launchPersistentContext(profile, { channel: 'chromium',
    args: ['--no-sandbox', `--disable-extensions-except=${folder}`, `--load-extension=${folder}`] });
  await browser.route('https://music.youtube.com/**', (r) =>
    r.fulfill({ contentType: 'text/html', body: fs.readFileSync(path.join(__dirname, 'page.html')) }));
  await browser.route('https://lh3.googleusercontent.com/**', (r) =>
    r.fulfill({ contentType: 'image/png', body: Buffer.from('cover') }));
  const page = await browser.newPage();
  await page.goto('https://music.youtube.com/');

  await expect('sees the song', (t) => t?.title === 'First' && t.artist === 'Band' && t.album === 'Album');
  await expect('knows where it is', (t) => t.playing && t.position === 60 && t.duration === 200);
  await expect('lists what comes next, in order', (t) => t.upNext.map((s) => s.replace(/ \d+$/, '')).join('|') ===
    '1 Andra låten (Band 1)|2 Third (Band 2)|3 Fourth (Band 3)|4 From the radio (Band 9)');
  await expect('brings the covers', (t) => t.art === 5 && t.upNext.every((s) => s.endsWith(' 5')));
  send('pause');
  await expect('pauses', (t) => !t.playing);
  send('play');
  await expect('plays', (t) => t.playing);
  send('seek', 120.5);
  await expect('seeks', (t) => t.position === 120);
  send('next');
  await expect('skips, and the queue moves up', (t) => t.title === 'Andra låten' && t.upNext.length === 3);
  send('playUpNext', 3);
  await expect('plays a song from the queue', (t) => t.title === 'Fourth');
  send('playUpNext', 4);
  await expect('plays a radio song without breaking the queue', (t) => t.title === 'From the radio');
  send('previous');
  send('previous');
  send('previous');
  await expect('goes back', (t) => t.title === 'Andra låten');
  await page.evaluate(() => { window.brokenDispatch = true; });
  send('playUpNext', 3);
  await expect('still gets there if the page changes how its queue works', (t) => t.title === 'Fourth');
  await page.evaluate(() => document.querySelector('#movie_player').classList.add('ad-showing'));
  await expect('notices an advertisement', (t) => t.ad);
  const doors = [await knock('https://evil.example'), await knock('https://music.youtube.com'),
    await knock('chrome-extension://' + 'a'.repeat(32)), await knock('chrome-extension://kkpkcbhgjahdebphieleilfamfnodokn', 'evil.example')];
  if (doors.every((d) => d === 403)) console.log('ok    turns everyone else away');
  else { failed++; console.log('FAIL  turns everyone else away ' + doors); }
  await page.close();
  await expect('clears the deck when the tab closes', (t) => t === null);

  await browser.close();
  peer.kill();
  console.log(failed ? 'FAILED' : 'All extension checks passed');
  process.exit(failed ? 1 : 0);
})();
