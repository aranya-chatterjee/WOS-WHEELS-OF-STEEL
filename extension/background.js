// Talks to the Wheels of Steel app on this computer, and nothing else.
const APP = 'ws://127.0.0.1:47823';
const PICTURES = /^https:\/\/([a-z0-9-]+\.googleusercontent\.com|i\.ytimg\.com)\//;

let socket = null;
let speaker = null; // The tab whose music is on the deck.
let sent = new Set(); // Covers the app already has.
const tabs = new Map(); // Port to its latest state.

function connect() {
  if (socket) return;
  const s = new WebSocket(APP);
  socket = s;
  s.onopen = () => { sent = new Set(); tell(); };
  s.onmessage = (e) => {
    const m = JSON.parse(e.data);
    // The app says hello now and then, which also keeps this script awake.
    if (m.type === 'command') speaker?.postMessage(m);
  };
  s.onclose = () => { if (socket === s) socket = null; };
  s.onerror = () => {}; // The app isn't open. The next report tries again.
}

const say = (m) => { if (socket?.readyState === WebSocket.OPEN) socket.send(JSON.stringify(m)); };

function tell() {
  const state = tabs.get(speaker) ?? null;
  say({ type: 'state', state });
  if (!state) return;
  for (const url of [state.art, ...state.upNext.map((s) => s.art)]) sendPicture(url);
}

async function sendPicture(url) {
  if (!url || sent.has(url) || !PICTURES.test(url) || socket?.readyState !== WebSocket.OPEN) return;
  sent.add(url);
  try {
    const bytes = new Uint8Array(await (await fetch(url)).arrayBuffer());
    if (bytes.length > 2_000_000) return;
    let raw = '';
    for (let i = 0; i < bytes.length; i += 8192) raw += String.fromCharCode(...bytes.subarray(i, i + 8192));
    say({ type: 'art', url, data: btoa(raw) });
  } catch {
    sent.delete(url);
  }
}

chrome.runtime.onConnect.addListener((port) => {
  tabs.set(port, null);
  port.onMessage.addListener((state) => {
    tabs.set(port, state);
    // Follow the tab that is playing; otherwise stay with the one we had.
    if (state?.playing || !tabs.get(speaker)) speaker = port;
    connect();
    if (port === speaker) tell();
  });
  port.onDisconnect.addListener(() => {
    tabs.delete(port);
    if (port !== speaker) return;
    speaker = [...tabs.keys()][0] ?? null;
    tell();
  });
});
