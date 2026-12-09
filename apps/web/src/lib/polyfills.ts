/**
 * Runtime polyfills for older Smart TV engines (e.g. LG webOS 3.x ≈ Chromium 38,
 * webOS 4 ≈ Chromium 53, Samsung Tizen 4 ≈ Chromium 56).
 * Modern browsers skip every block below at zero cost.
 */

// 1. Element.prototype.matches & Element.prototype.closest (Chrome < 41)
if (typeof Element !== 'undefined') {
  const proto = Element.prototype as Element & {
    webkitMatchesSelector?: (s: string) => boolean;
    msMatchesSelector?: (s: string) => boolean;
  };
  if (!proto.matches) {
    proto.matches = proto.webkitMatchesSelector || proto.msMatchesSelector || function (this: Element, s: string) {
      const list = (this.ownerDocument || document).querySelectorAll(s);
      for (let i = 0; i < list.length; i++) if (list[i] === this) return true;
      return false;
    };
  }
  if (!proto.closest) {
    proto.closest = function (this: Element, s: string): Element | null {
      let el: Element | null = this;
      while (el && el.nodeType === 1) {
        if (el.matches(s)) return el;
        el = el.parentElement || (el.parentNode as Element | null);
      }
      return null;
    };
  }
}

// 2. NodeList.prototype.forEach (Chrome < 51)
if (typeof NodeList !== 'undefined' && !NodeList.prototype.forEach) {
  NodeList.prototype.forEach = Array.prototype.forEach as unknown as NodeList['forEach'];
}

// 3. Minimal fetch() + Headers polyfill for Chromium < 42 (LG webOS 3.x)
if (typeof window !== 'undefined' && typeof window.fetch !== 'function') {
  class SimpleHeaders {
    private map: Record<string, string> = {};
    constructor(init?: HeadersInit) {
      if (!init) return;
      if (Array.isArray(init)) {
        for (const [k, v] of init) this.set(k, v);
      } else if (typeof (init as Headers).forEach === 'function') {
        (init as Headers).forEach((v, k) => this.set(k, v));
      } else {
        for (const k of Object.keys(init as Record<string, string>)) {
          this.set(k, (init as Record<string, string>)[k]);
        }
      }
    }
    set(k: string, v: string) {
      this.map[String(k).toLowerCase()] = String(v);
    }
    append(k: string, v: string) {
      const key = String(k).toLowerCase();
      this.map[key] = this.map[key] ? `${this.map[key]}, ${v}` : String(v);
    }
    get(k: string) {
      const key = String(k).toLowerCase();
      return key in this.map ? this.map[key] : null;
    }
    has(k: string) {
      return String(k).toLowerCase() in this.map;
    }
    delete(k: string) {
      delete this.map[String(k).toLowerCase()];
    }
    forEach(cb: (v: string, k: string) => void) {
      for (const k of Object.keys(this.map)) cb(this.map[k], k);
    }
  }

  if (typeof (window as unknown as Record<string, unknown>).Headers === 'undefined') {
    (window as unknown as Record<string, unknown>).Headers = SimpleHeaders;
  }

  (window as unknown as Record<string, unknown>).fetch = function (input: RequestInfo | URL, init?: RequestInit) {
    return new Promise((resolve, reject) => {
      const url = typeof input === 'string' ? input : input instanceof URL ? input.href : (input as Request).url;
      const method = (init?.method || 'GET').toUpperCase();
      const xhr = new XMLHttpRequest();
      const signal = init?.signal;

      if (signal?.aborted) {
        const err = new Error('The operation was aborted.');
        err.name = 'AbortError';
        reject(err);
        return;
      }

      const onAbort = () => {
        try {
          xhr.abort();
        } catch {
          /* ignore */
        }
        const err = new Error('The operation was aborted.');
        err.name = 'AbortError';
        reject(err);
      };
      if (signal) signal.addEventListener('abort', onAbort, { once: true });

      const cleanup = () => {
        if (signal) signal.removeEventListener('abort', onAbort);
      };

      xhr.open(method, url, true);
      if (init?.credentials === 'include') xhr.withCredentials = true;

      if (init?.headers) {
        const hdrs = new SimpleHeaders(init.headers);
        hdrs.forEach((v, k) => {
          try {
            xhr.setRequestHeader(k, v);
          } catch {
            /* forbidden header */
          }
        });
      }

      xhr.onload = () => {
        cleanup();
        const resHeaders = new SimpleHeaders();
        const raw = xhr.getAllResponseHeaders() || '';
        for (const line of raw.trim().split(/[\r\n]+/)) {
          const idx = line.indexOf(':');
          if (idx > 0) resHeaders.append(line.slice(0, idx).trim(), line.slice(idx + 1).trim());
        }
        const status = xhr.status === 1223 ? 204 : xhr.status;
        const bodyText = typeof xhr.responseText === 'string' ? xhr.responseText : '';
        const makeRes = () => ({
          ok: status >= 200 && status < 300,
          status,
          statusText: xhr.statusText || '',
          url: xhr.responseURL || url,
          headers: resHeaders,
          text: () => Promise.resolve(bodyText),
          json: () => Promise.resolve().then(() => JSON.parse(bodyText)),
          blob: () => Promise.resolve(new Blob([bodyText])),
          arrayBuffer: () => {
            const buf = new ArrayBuffer(bodyText.length);
            const view = new Uint8Array(buf);
            for (let i = 0; i < bodyText.length; i++) view[i] = bodyText.charCodeAt(i) & 0xff;
            return Promise.resolve(buf);
          },
          clone: () => makeRes(),
        });
        resolve(makeRes());
      };

      xhr.onerror = () => {
        cleanup();
        reject(new TypeError('Network request failed'));
      };
      xhr.ontimeout = () => {
        cleanup();
        reject(new TypeError('Network request timed out'));
      };

      try {
        xhr.send((init?.body as XMLHttpRequestBodyInit | null | undefined) ?? null);
      } catch (e) {
        cleanup();
        reject(e);
      }
    });
  };
}
