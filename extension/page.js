// Runs inside the YouTube Music page. Reads the player and its queue, and
// carries out commands. Everything goes through bridge.js.
//
// It asks the player itself rather than reading buttons and labels off the
// screen, because YouTube changes how those look quite often.
(() => {
  const player = () => document.querySelector('#movie_player');
  const text = (t) => t?.runs?.map((r) => r.text).join('') ?? t?.simpleText ?? '';

  /** The page's own record of the queue, or null if it has moved. */
  function store() {
    const s = document.querySelector('#queue')?.queue?.store;
    return s?.store?.getState ? s.store : s?.getState ? s : null;
  }

  const songOf = (item) =>
    item?.playlistPanelVideoRenderer ??
    item?.playlistPanelVideoWrapperRenderer?.primaryRenderer?.playlistPanelVideoRenderer;

  const picture = (list) => list?.length ? list[list.length - 1].url ?? list[list.length - 1].src : '';

  /** Google's pictures come in any size you ask for. */
  const sized = (url, px) => (url ?? '').replace(/=w\d+-h\d+.*$/, `=w${px}-h${px}-l90-rj`);

  function readStore() {
    const q = store()?.getState()?.queue;
    if (!q?.items) return null;
    const songs = [...q.items, ...(q.automixItems ?? [])].map(songOf);
    const at = q.selectedItemIndex ?? songs.findIndex((s) => s?.selected);
    return { at, songs: songs.map((s, index) => s && {
      index,
      id: s.videoId ?? '',
      title: text(s.title),
      artist: text(s.shortBylineText) || text(s.longBylineText),
      art: sized(picture(s.thumbnail?.thumbnails), 240),
    }) };
  }

  /** Reads the rows on screen instead, if the page's record can't be found. */
  function readRows() {
    const rows = visibleRows();
    if (!rows.length) return null;
    return { at: rows.findIndex((r) => r.hasAttribute('selected')), songs: rows.map((r, index) => ({
      index,
      id: '',
      title: r.querySelector('.song-title')?.textContent?.trim() ?? '',
      artist: r.querySelector('.byline')?.textContent?.trim() ?? '',
      art: /^https:/.test(r.querySelector('img')?.src ?? '') ? sized(r.querySelector('img').src, 240) : '',
    })) };
  }

  const visibleRows = () =>
    [...document.querySelectorAll('ytmusic-player-queue ytmusic-player-queue-item')]
      .filter((r) => !r.closest('#counterpart-renderer'));

  function read() {
    const p = player(), video = document.querySelector('video');
    if (!p?.getPlayerState && !video) return null;
    const data = p?.getVideoData?.() ?? {};
    const about = navigator.mediaSession?.metadata;
    const state = p?.getPlayerState?.();
    const queue = readStore() ?? readRows() ?? { at: -1, songs: [] };
    const now = queue.songs[queue.at];
    const title = about?.title || data.title || now?.title || '';
    if (!title) return null;
    return {
      title,
      artist: about?.artist || data.author || now?.artist || '',
      album: about?.album || '',
      id: data.video_id || now?.id || '',
      art: sized(picture(about?.artwork) || now?.art, 544),
      position: p?.getCurrentTime?.() ?? video?.currentTime ?? 0,
      duration: p?.getDuration?.() || video?.duration || 0,
      // 1 is playing and 3 is loading, which is not worth lifting the needle for.
      playing: state === undefined ? !video?.paused : state === 1 || state === 3,
      ad: Boolean(p?.classList.contains('ad-showing') || p?.classList.contains('ad-interrupting')),
      upNext: queue.at < 0 ? [] :
        queue.songs.slice(queue.at + 1).filter((s) => s?.title).slice(0, 15),
    };
  }

  const wait = (ms) => new Promise((done) => setTimeout(done, ms));
  const current = () => {
    const q = readStore() ?? readRows();
    return q ? q.at : -1;
  };

  /** Tries each way of jumping in the queue until one of them works. */
  async function playQueued(index) {
    const ways = [
      () => {
        // Radio songs sit behind the queue, not in it. Pointing the queue at
        // one of those would leave it pointing at nothing.
        const queued = store()?.getState().queue.items.length ?? 0;
        if (index < queued) store().dispatch({ type: 'SET_INDEX', payload: index });
      },
      () => {
        const row = visibleRows()[index];
        (row?.querySelector('ytmusic-play-button-renderer') ?? row?.querySelector('.play-button'))?.click();
      },
      async () => {
        for (let i = current(); i < index && i >= 0; i++) {
          player()?.nextVideo?.();
          await wait(250);
        }
      },
    ];
    for (const way of ways) {
      try { await way(); } catch { /* The page has changed. Try the next. */ }
      await wait(700);
      if (current() === index) break;
    }
    player()?.playVideo?.();
  }

  const commands = {
    play: () => player()?.playVideo ? player().playVideo() : document.querySelector('video')?.play(),
    pause: () => player()?.pauseVideo ? player().pauseVideo() : document.querySelector('video')?.pause(),
    next: () => player()?.nextVideo?.(),
    previous: () => player()?.previousVideo?.(),
    seek: (seconds) => player()?.seekTo?.(seconds, true),
    playUpNext: (index) => playQueued(index),
  };

  let last = '', lastSent = 0, lastPosition = 0;
  function report() {
    let state = null;
    try { state = read(); } catch { /* Reported as nothing playing. */ }
    const position = state?.position ?? 0;
    const same = JSON.stringify({ ...state, position: 0 });
    const since = (Date.now() - lastSent) / 1000;
    const expected = lastPosition + (state?.playing ? since : 0);
    // Only speak up when something happened, or to say we are still here.
    if (same === last && Math.abs(position - expected) < 1.5 && since < 5) return;
    last = same;
    lastSent = Date.now();
    lastPosition = position;
    window.postMessage({ wheelsOfSteel: 'state', state }, location.origin);
  }

  window.addEventListener('message', (e) => {
    if (e.source !== window || e.data?.wheelsOfSteel !== 'command') return;
    const run = Object.hasOwn(commands, e.data.name) && commands[e.data.name];
    if (!run) return;
    Promise.resolve(run(e.data.value)).then(() => setTimeout(report, 300));
  });
  for (const event of ['play', 'pause', 'seeked', 'loadedmetadata']) {
    document.addEventListener(event, () => setTimeout(report, 50), true);
  }
  setInterval(report, 1000);
})();
