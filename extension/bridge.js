// Passes messages between page.js, which can see the player, and background.js,
// which can reach the Wheels of Steel app.
let port = null;

function open() {
  if (!chrome.runtime?.id) return; // The extension was updated or removed.
  port = chrome.runtime.connect();
  port.onMessage.addListener((m) =>
    window.postMessage({ wheelsOfSteel: 'command', name: m.name, value: m.value }, location.origin));
  port.onDisconnect.addListener(() => { port = null; });
}

window.addEventListener('message', (e) => {
  if (e.source !== window || e.data?.wheelsOfSteel !== 'state') return;
  if (!port) open();
  port?.postMessage(e.data.state);
});
