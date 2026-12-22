/**
 * Android app: hls.js reads playlists through the app itself. A page request goes through Capacitor's own address, so
 * hls.js would look for the video pieces next to that address (and after a redirect to another server, on the wrong
 * one). The app tells the playlist's real, final address. The pieces themselves load the normal way.
 */
import type { Loader, LoaderCallbacks, LoaderConfiguration, LoaderStats, PlaylistLoaderContext } from 'hls.js';
import { httpClient } from '../../../lib/http';

export class AppPlaylistLoader implements Loader<PlaylistLoaderContext> {
  context: PlaylistLoaderContext | null = null;
  stats: LoaderStats = {
    aborted: false,
    loaded: 0,
    retry: 0,
    total: 0,
    chunkCount: 0,
    bwEstimate: 0,
    loading: { start: 0, first: 0, end: 0 },
    parsing: { start: 0, end: 0 },
    buffering: { start: 0, first: 0, end: 0 },
  };
  private over = false;

  load(context: PlaylistLoaderContext, config: LoaderConfiguration, callbacks: LoaderCallbacks<PlaylistLoaderContext>) {
    this.context = context;
    const s = this.stats;
    s.loading.start = performance.now();
    const timeoutMs = config.loadPolicy?.maxLoadTimeMs || 10_000;
    const timer = setTimeout(() => {
      if (this.over) return;
      this.over = true;
      callbacks.onTimeout(s, context, null);
    }, timeoutMs);
    httpClient()({ url: context.url, timeoutMs, headers: { 'User-Agent': 'VLC/3.0.18' } }).then(
      (r) => {
        clearTimeout(timer);
        if (this.over) return;
        this.over = true;
        s.loading.first = s.loading.end = performance.now();
        s.loaded = s.total = r.text.length;
        if (r.status < 200 || r.status >= 300) return callbacks.onError({ code: r.status, text: '' }, context, null, s);
        callbacks.onSuccess({ url: r.url || context.url, data: r.text, code: r.status }, s, context, null);
      },
      (e: unknown) => {
        clearTimeout(timer);
        if (this.over) return;
        this.over = true;
        callbacks.onError({ code: 0, text: String(e) }, context, null, s);
      },
    );
  }

  abort() {
    this.over = true;
    this.stats.aborted = true;
  }

  destroy() {
    this.over = true;
    this.context = null;
  }
}
