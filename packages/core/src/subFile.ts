/**
 * The viewer's own subtitle file (#91): which names count, and turning its bytes into text.
 * Subtitles collected from the internet come as UTF-8, UTF-16 (Windows Notepad "Unicode") or old
 * Windows-1252 files; all three must read right, or accented / Bangla text turns into boxes.
 */

export const SUB_EXT = ['srt', 'ass', 'ssa', 'vtt'] as const;

/** "Movie.2024.bn.srt" → true */
export function isSubtitleName(name: string): boolean {
  const m = /\.([a-z0-9]+)$/i.exec(name.trim());
  return !!m && (SUB_EXT as readonly string[]).indexOf(m[1].toLowerCase()) >= 0;
}

/** "Movie.2024.bn.srt" → "Movie.2024.bn" (the name shown in the Subtitles menu) */
export function subLabel(name: string): string {
  return name.trim().replace(/\.(srt|ass|ssa|vtt)$/i, '') || name;
}

/** bytes of a subtitle file → text (BOM-aware; not valid UTF-8 → Windows-1252) */
export function decodeSubtitle(b: Uint8Array): string {
  const dec = (enc: string, fatal = false, from = 0) => new TextDecoder(enc, { fatal }).decode(b.subarray(from));
  if (b.length >= 3 && b[0] === 0xef && b[1] === 0xbb && b[2] === 0xbf) return dec('utf-8', false, 3);
  if (b.length >= 2 && b[0] === 0xff && b[1] === 0xfe) return dec('utf-16le', false, 2);
  if (b.length >= 2 && b[0] === 0xfe && b[1] === 0xff) return dec('utf-16be', false, 2);
  // UTF-16 without a BOM: every other byte of the ASCII timing lines is 0
  if (b.length >= 4 && b[1] === 0 && b[3] === 0 && b[0] !== 0) return dec('utf-16le');
  if (b.length >= 4 && b[0] === 0 && b[2] === 0 && b[1] !== 0) return dec('utf-16be');
  try {
    return dec('utf-8', true);
  } catch {
    try {
      return dec('windows-1252');
    } catch {
      return dec('utf-8');
    }
  }
}
