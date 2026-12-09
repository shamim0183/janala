/**
 * Zero-dependency ISO/IEC 18004 QR Code encoder (Byte mode, ECC Level M, Versions 1–6).
 * Safe on ES5 / Chrome 38 (LG webOS 3.9+, Samsung Tizen, Android, Desktop Web).
 */

const SPECS: ReadonlyArray<readonly [number, number, number, number]> = [
  [1, 16, 10, 1],
  [2, 28, 16, 1],
  [3, 44, 26, 1],
  [4, 64, 18, 2],
  [5, 86, 24, 2],
  [6, 108, 16, 4],
];

function utf8Bytes(str: string): number[] {
  const out: number[] = [];
  for (let i = 0; i < str.length; i++) {
    let c = str.charCodeAt(i);
    if (c < 0x80) out.push(c);
    else if (c < 0x800) out.push(0xc0 | (c >> 6), 0x80 | (c & 0x3f));
    else if (c >= 0xd800 && c <= 0xdbff && i + 1 < str.length) {
      const c2 = str.charCodeAt(++i);
      const cp = 0x10000 + ((c - 0xd800) << 10) + (c2 - 0xdc00);
      out.push(0xf0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3f), 0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f));
    } else {
      out.push(0xe0 | (c >> 12), 0x80 | ((c >> 6) & 0x3f), 0x80 | (c & 0x3f));
    }
  }
  return out;
}

function gfMul(x: number, y: number): number {
  let r = 0, a = x, b = y;
  while (b > 0) {
    if (b & 1) r ^= a;
    a = (a << 1) ^ (a & 0x80 ? 0x11d : 0);
    b >>= 1;
  }
  return r;
}

function rsGenerator(deg: number): number[] {
  let poly = [1];
  let root = 1;
  for (let i = 0; i < deg; i++) {
    const next = new Array<number>(poly.length + 1).fill(0);
    for (let j = 0; j < poly.length; j++) {
      next[j] ^= poly[j];
      next[j + 1] ^= gfMul(poly[j], root);
    }
    poly = next;
    root = gfMul(root, 2);
  }
  return poly.slice(1);
}

function rsRemainder(data: number[], gen: number[]): number[] {
  const res = new Array<number>(gen.length).fill(0);
  for (let di = 0; di < data.length; di++) {
    const factor = data[di] ^ (res.shift() ?? 0);
    res.push(0);
    for (let i = 0; i < gen.length; i++) res[i] ^= gfMul(gen[i], factor);
  }
  return res;
}

function maskBit(m: number, r: number, c: number): boolean {
  if (m === 0) return (r + c) % 2 === 0;
  if (m === 1) return r % 2 === 0;
  if (m === 2) return c % 3 === 0;
  if (m === 3) return (r + c) % 3 === 0;
  if (m === 4) return (Math.floor(r / 2) + Math.floor(c / 3)) % 2 === 0;
  if (m === 5) return ((r * c) % 2) + ((r * c) % 3) === 0;
  if (m === 6) return (((r * c) % 2) + ((r * c) % 3)) % 2 === 0;
  return (((r + c) % 2) + ((r * c) % 3)) % 2 === 0;
}

function applyFormat(m: boolean[][], mask: number) {
  const data = mask; // ECC Level M = 00
  let rem = data;
  for (let i = 0; i < 10; i++) rem = (rem << 1) ^ (((rem >> 9) & 1) * 0x537);
  const bits = ((data << 10) | rem) ^ 0x5412;
  const n = m.length;
  const bit = (i: number) => ((bits >> i) & 1) === 1;
  for (let i = 0; i <= 5; i++) m[i][8] = bit(i);
  m[7][8] = bit(6);
  m[8][8] = bit(7);
  m[8][7] = bit(8);
  for (let i = 9; i < 15; i++) m[8][14 - i] = bit(i);
  for (let i = 0; i < 8; i++) m[8][n - 1 - i] = bit(i);
  for (let i = 8; i < 15; i++) m[n - 15 + i][8] = bit(i);
}

function penalty(m: boolean[][]): number {
  const n = m.length;
  let score = 0;
  for (let r = 0; r < n; r++) {
    let run = 1;
    for (let c = 1; c < n; c++) {
      if (m[r][c] === m[r][c - 1]) {
        run++;
        if (run === 5) score += 3;
        if (run > 5) score++;
      } else run = 1;
    }
  }
  for (let c = 0; c < n; c++) {
    let run = 1;
    for (let r = 1; r < n; r++) {
      if (m[r][c] === m[r - 1][c]) {
        run++;
        if (run === 5) score += 3;
        if (run > 5) score++;
      } else run = 1;
    }
  }
  for (let r = 0; r < n - 1; r++) {
    for (let c = 0; c < n - 1; c++) {
      const v = m[r][c];
      if (m[r][c + 1] === v && m[r + 1][c] === v && m[r + 1][c + 1] === v) score += 3;
    }
  }
  return score;
}

export function encodeQrMatrix(text: string): boolean[][] {
  const bytes = utf8Bytes(text);
  const needBits = 4 + 8 + bytes.length * 8;
  const spec = SPECS.find((s) => s[1] * 8 >= needBits);
  if (!spec) throw new Error('QR payload too long');
  const [ver, dataCw, ecPerBlock, blocks] = spec;
  const size = 17 + ver * 4;

  const bits: number[] = [];
  const pushBits = (v: number, n: number) => {
    for (let i = n - 1; i >= 0; i--) bits.push((v >> i) & 1);
  };
  pushBits(0x4, 4);
  pushBits(bytes.length, 8);
  for (let i = 0; i < bytes.length; i++) pushBits(bytes[i], 8);
  const maxBits = dataCw * 8;
  for (let i = 0; i < 4 && bits.length < maxBits; i++) bits.push(0);
  while (bits.length % 8 !== 0) bits.push(0);
  const data: number[] = [];
  for (let i = 0; i < bits.length; i += 8) {
    let b = 0;
    for (let j = 0; j < 8; j++) b = (b << 1) | bits[i + j];
    data.push(b);
  }
  let padToggle = true;
  while (data.length < dataCw) {
    data.push(padToggle ? 0xec : 0x11);
    padToggle = !padToggle;
  }

  const blockLen = Math.floor(dataCw / blocks);
  const gen = rsGenerator(ecPerBlock);
  const dBlocks: number[][] = [];
  const eBlocks: number[][] = [];
  for (let b = 0; b < blocks; b++) {
    const slice = data.slice(b * blockLen, (b + 1) * blockLen);
    dBlocks.push(slice);
    eBlocks.push(rsRemainder(slice, gen));
  }
  const codewords: number[] = [];
  for (let i = 0; i < blockLen; i++) for (let b = 0; b < blocks; b++) codewords.push(dBlocks[b][i]);
  for (let i = 0; i < ecPerBlock; i++) for (let b = 0; b < blocks; b++) codewords.push(eBlocks[b][i]);

  const mod: boolean[][] = Array.from({ length: size }, () => new Array<boolean>(size).fill(false));
  const isFn: boolean[][] = Array.from({ length: size }, () => new Array<boolean>(size).fill(false));
  const setFn = (r: number, c: number, dark: boolean) => {
    mod[r][c] = dark;
    isFn[r][c] = true;
  };
  const finder = (r0: number, c0: number) => {
    for (let dr = -1; dr <= 7; dr++) {
      for (let dc = -1; dc <= 7; dc++) {
        const r = r0 + dr, c = c0 + dc;
        if (r < 0 || r >= size || c < 0 || c >= size) continue;
        const inBox = dr >= 0 && dr <= 6 && dc >= 0 && dc <= 6;
        const dark = inBox && (dr === 0 || dr === 6 || dc === 0 || dc === 6 || (dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4));
        setFn(r, c, dark);
      }
    }
  };
  finder(0, 0);
  finder(0, size - 7);
  finder(size - 7, 0);
  for (let i = 8; i < size - 8; i++) {
    setFn(6, i, i % 2 === 0);
    setFn(i, 6, i % 2 === 0);
  }
  const alignPos: Record<number, number> = { 2: 18, 3: 22, 4: 26, 5: 30, 6: 34 };
  const ap = alignPos[ver];
  if (ap) {
    for (let dr = -2; dr <= 2; dr++) {
      for (let dc = -2; dc <= 2; dc++) {
        setFn(ap + dr, ap + dc, Math.max(Math.abs(dr), Math.abs(dc)) !== 1);
      }
    }
  }
  setFn(4 * ver + 9, 8, true);
  for (let i = 0; i < 9; i++) {
    if (i !== 6) {
      isFn[8][i] = true;
      isFn[i][8] = true;
    }
  }
  for (let i = 0; i < 8; i++) {
    isFn[8][size - 1 - i] = true;
    isFn[size - 1 - i][8] = true;
  }

  const allBits: boolean[] = [];
  for (let i = 0; i < codewords.length; i++) {
    for (let b = 7; b >= 0; b--) allBits.push(((codewords[i] >> b) & 1) === 1);
  }
  let bi = 0;
  let upward = true;
  for (let right = size - 1; right >= 1; right -= 2) {
    if (right === 6) right = 5;
    for (let step = 0; step < size; step++) {
      const r = upward ? size - 1 - step : step;
      for (let dx = 0; dx < 2; dx++) {
        const c = right - dx;
        if (!isFn[r][c]) mod[r][c] = bi < allBits.length ? allBits[bi++] : false;
      }
    }
    upward = !upward;
  }

  let best: boolean[][] | null = null;
  let bestScore = 1e9;
  for (let mask = 0; mask < 8; mask++) {
    const cand = mod.map((row) => row.slice());
    for (let r = 0; r < size; r++) {
      for (let c = 0; c < size; c++) {
        if (!isFn[r][c] && maskBit(mask, r, c)) cand[r][c] = !cand[r][c];
      }
    }
    applyFormat(cand, mask);
    const sc = penalty(cand);
    if (sc < bestScore) {
      bestScore = sc;
      best = cand;
    }
  }
  return best!;
}
