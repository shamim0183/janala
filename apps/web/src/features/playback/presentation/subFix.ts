/**
 * Broken subtitle letters (#127): "â™ªThere is meaning…â™ª" instead of "♪…♪", "donâ€™t" instead of "don’t" — a UTF-8
 * file that was read (or saved) as Windows-1252. Each broken run is turned back into its real letter; a run that
 * doesn't become one real letter stays as it is, so good text (Bangla, Chinese, "¿Qué?") is never changed.
 * Same rules as the Android players (SubFix.java) and Janala Next (sub_fix.dart).
 */

// Windows-1252 0x80–0x9F; the five empty places keep their own code (U+0081 …)
const HI = '€\u0081‚ƒ„…†‡ˆ‰Š‹Œ\u008DŽ\u008F\u0090‘’“”•–—˜™š›œ\u009DžŸ';
const BYTE = new Map<string, number>([...HI].map((c, i) => [c, 0x80 + i]));
const CONT = '[\\u0080-\\u00BF\\u0152\\u0153\\u0160\\u0161\\u0178\\u017D\\u017E\\u0192\\u02C6\\u02DC\\u2013\\u2014\\u2018-\\u201E\\u2020-\\u2022\\u2026\\u2030\\u2039\\u203A\\u20AC\\u2122]';
const RUN = new RegExp('[\\u00C2-\\u00F4]' + CONT + '{1,3}', 'g');
const utf8 = new TextDecoder('utf-8', { fatal: true });

function undo(run: string): string | null {
  const b = new Uint8Array(run.length);
  for (let i = 0; i < run.length; i++) {
    const c = run[i];
    const code = c.charCodeAt(0);
    const v = BYTE.get(c) ?? (code >= 0xa0 && code <= 0xff ? code : -1);
    if (v < 0) return null;
    b[i] = v;
  }
  try {
    const u = utf8.decode(b);
    return [...u].length === 1 ? u : null;
  } catch {
    return null;
  }
}

/** fix letters broken this way (twice: some files were broken two times) */
export function repairSubText(s: string): string {
  for (let pass = 0; pass < 2; pass++) {
    let any = false;
    const out = s.replace(RUN, (m) => {
      const r = undo(m);
      if (r == null) return m;
      any = true;
      return r;
    });
    if (!any) break;
    s = out;
  }
  return s;
}

/** a subtitle file's bytes → text: BOM, valid UTF-8, else Windows-1252; then repaired */
export function decodeSubBytes(b: Uint8Array): string {
  if (b[0] === 0xef && b[1] === 0xbb && b[2] === 0xbf) return repairSubText(new TextDecoder('utf-8').decode(b.subarray(3)));
  if (b[0] === 0xff && b[1] === 0xfe) return new TextDecoder('utf-16le').decode(b.subarray(2));
  if (b[0] === 0xfe && b[1] === 0xff) return new TextDecoder('utf-16be').decode(b.subarray(2));
  try {
    return repairSubText(utf8.decode(b));
  } catch {
    return repairSubText(new TextDecoder('windows-1252').decode(b));
  }
}
