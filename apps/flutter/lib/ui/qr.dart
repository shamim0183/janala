/// Pure-Dart QR Code (ISO/IEC 18004, Byte mode, ECC Level M, Versions 1–6) + Flutter widget.
/// Zero external packages — works identically on Android, Android TV, Windows and Web.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// Generates a square boolean matrix (`true` = dark module) for [text] (up to 106 UTF-8 bytes).
List<List<bool>> encodeQrMatrix(String text) {
  final bytes = Uint8List.fromList(utf8.encode(text));
  // Version capacities (Byte mode, ECC Level M) and RS block specs:
  // [version, dataCodewords, ecPerBlock, blocks]
  const specs = [
    (1, 16, 10, 1),
    (2, 28, 16, 1),
    (3, 44, 26, 1),
    (4, 64, 18, 2),
    (5, 86, 24, 2),
    (6, 108, 16, 4),
  ];
  final needBits = 4 + 8 + bytes.length * 8;
  final spec = specs.firstWhere(
    (s) => s.$2 * 8 >= needBits,
    orElse: () => throw ArgumentError('QR payload too long (${bytes.length} bytes)'),
  );
  final ver = spec.$1;
  final dataCw = spec.$2;
  final ecPerBlock = spec.$3;
  final blocks = spec.$4;
  final size = 17 + ver * 4;

  // 1. Build bit stream: Byte mode (0100) + 8-bit length + bytes + terminator + pad bytes.
  final bits = <int>[];
  void pushBits(int v, int n) {
    for (var i = n - 1; i >= 0; i--) {
      bits.add((v >> i) & 1);
    }
  }

  pushBits(0x4, 4);
  pushBits(bytes.length, 8);
  for (final b in bytes) {
    pushBits(b, 8);
  }
  final maxBits = dataCw * 8;
  for (var i = 0; i < 4 && bits.length < maxBits; i++) {
    bits.add(0);
  }
  while (bits.length % 8 != 0) {
    bits.add(0);
  }
  final data = <int>[];
  for (var i = 0; i < bits.length; i += 8) {
    var b = 0;
    for (var j = 0; j < 8; j++) {
      b = (b << 1) | bits[i + j];
    }
    data.add(b);
  }
  var padToggle = true;
  while (data.length < dataCw) {
    data.add(padToggle ? 0xEC : 0x11);
    padToggle = !padToggle;
  }

  // 2. Reed-Solomon ECC per block and interleave (for versions 1–6 M, all blocks are equal length).
  final blockLen = dataCw ~/ blocks;
  final gen = _rsGenerator(ecPerBlock);
  final dataBlocks = <List<int>>[];
  final ecBlocks = <List<int>>[];
  for (var b = 0; b < blocks; b++) {
    final slice = data.sublist(b * blockLen, (b + 1) * blockLen);
    dataBlocks.add(slice);
    ecBlocks.add(_rsRemainder(slice, gen));
  }
  final codewords = <int>[];
  for (var i = 0; i < blockLen; i++) {
    for (var b = 0; b < blocks; b++) {
      codewords.add(dataBlocks[b][i]);
    }
  }
  for (var i = 0; i < ecPerBlock; i++) {
    for (var b = 0; b < blocks; b++) {
      codewords.add(ecBlocks[b][i]);
    }
  }

  // 3. Place function patterns.
  final mod = List.generate(size, (_) => List<bool>.filled(size, false));
  final isFn = List.generate(size, (_) => List<bool>.filled(size, false));

  void setFn(int r, int c, bool dark) {
    mod[r][c] = dark;
    isFn[r][c] = true;
  }

  void finder(int r0, int c0) {
    for (var dr = -1; dr <= 7; dr++) {
      for (var dc = -1; dc <= 7; dc++) {
        final r = r0 + dr, c = c0 + dc;
        if (r < 0 || r >= size || c < 0 || c >= size) continue;
        final inBox = dr >= 0 && dr <= 6 && dc >= 0 && dc <= 6;
        final dark = inBox &&
            (dr == 0 || dr == 6 || dc == 0 || dc == 6 || (dr >= 2 && dr <= 4 && dc >= 2 && dc <= 4));
        setFn(r, c, dark);
      }
    }
  }

  finder(0, 0);
  finder(0, size - 7);
  finder(size - 7, 0);

  // Timing patterns
  for (var i = 8; i < size - 8; i++) {
    setFn(6, i, i % 2 == 0);
    setFn(i, 6, i % 2 == 0);
  }

  // Alignment pattern for versions 2..6
  const alignPos = {2: 18, 3: 22, 4: 26, 5: 30, 6: 34};
  final ap = alignPos[ver];
  if (ap != null) {
    for (var dr = -2; dr <= 2; dr++) {
      for (var dc = -2; dc <= 2; dc++) {
        final d = dr.abs() > dc.abs() ? dr.abs() : dc.abs();
        setFn(ap + dr, ap + dc, d != 1);
      }
    }
  }

  // Dark module + reserve format areas
  setFn(4 * ver + 9, 8, true);
  for (var i = 0; i < 9; i++) {
    if (i != 6) {
      isFn[8][i] = true;
      isFn[i][8] = true;
    }
  }
  for (var i = 0; i < 8; i++) {
    isFn[8][size - 1 - i] = true;
    isFn[size - 1 - i][8] = true;
  }

  // 4. Place data bits in zigzag columns.
  final allBits = <bool>[];
  for (final cw in codewords) {
    for (var i = 7; i >= 0; i--) {
      allBits.add(((cw >> i) & 1) == 1);
    }
  }
  var bi = 0;
  var upward = true;
  for (var right = size - 1; right >= 1; right -= 2) {
    if (right == 6) right = 5;
    for (var step = 0; step < size; step++) {
      final r = upward ? size - 1 - step : step;
      for (var dx = 0; dx < 2; dx++) {
        final c = right - dx;
        if (!isFn[r][c]) {
          mod[r][c] = bi < allBits.length ? allBits[bi++] : false;
        }
      }
    }
    upward = !upward;
  }

  // 5. Try all 8 masks and pick the lowest-penalty pattern.
  List<List<bool>>? best;
  var bestScore = 1 << 30;
  for (var mask = 0; mask < 8; mask++) {
    final cand = List.generate(size, (r) => List<bool>.from(mod[r]));
    for (var r = 0; r < size; r++) {
      for (var c = 0; c < size; c++) {
        if (!isFn[r][c] && _maskBit(mask, r, c)) cand[r][c] = !cand[r][c];
      }
    }
    _applyFormat(cand, mask);
    final sc = _penalty(cand);
    if (sc < bestScore) {
      bestScore = sc;
      best = cand;
    }
  }
  return best!;
}

bool _maskBit(int m, int r, int c) => switch (m) {
      0 => (r + c) % 2 == 0,
      1 => r % 2 == 0,
      2 => c % 3 == 0,
      3 => (r + c) % 3 == 0,
      4 => ((r ~/ 2) + (c ~/ 3)) % 2 == 0,
      5 => ((r * c) % 2) + ((r * c) % 3) == 0,
      6 => (((r * c) % 2) + ((r * c) % 3)) % 2 == 0,
      _ => (((r + c) % 2) + ((r * c) % 3)) % 2 == 0,
    };

void _applyFormat(List<List<bool>> m, int mask) {
  // ECC Level M = 00
  final data = (0x00 << 3) | mask;
  var rem = data;
  for (var i = 0; i < 10; i++) {
    rem = (rem << 1) ^ (((rem >> 9) & 1) * 0x537);
  }
  final bits = ((data << 10) | rem) ^ 0x5412;
  final n = m.length;
  bool bit(int i) => ((bits >> i) & 1) == 1;

  for (var i = 0; i <= 5; i++) {
    m[i][8] = bit(i);
  }
  m[7][8] = bit(6);
  m[8][8] = bit(7);
  m[8][7] = bit(8);
  for (var i = 9; i < 15; i++) {
    m[8][14 - i] = bit(i);
  }
  for (var i = 0; i < 8; i++) {
    m[8][n - 1 - i] = bit(i);
  }
  for (var i = 8; i < 15; i++) {
    m[n - 15 + i][8] = bit(i);
  }
}

int _penalty(List<List<bool>> m) {
  final n = m.length;
  var score = 0;
  for (var r = 0; r < n; r++) {
    var run = 1;
    for (var c = 1; c < n; c++) {
      if (m[r][c] == m[r][c - 1]) {
        run++;
        if (run == 5) score += 3;
        if (run > 5) score++;
      } else {
        run = 1;
      }
    }
  }
  for (var c = 0; c < n; c++) {
    var run = 1;
    for (var r = 1; r < n; r++) {
      if (m[r][c] == m[r - 1][c]) {
        run++;
        if (run == 5) score += 3;
        if (run > 5) score++;
      } else {
        run = 1;
      }
    }
  }
  for (var r = 0; r < n - 1; r++) {
    for (var c = 0; c < n - 1; c++) {
      final v = m[r][c];
      if (m[r][c + 1] == v && m[r + 1][c] == v && m[r + 1][c + 1] == v) score += 3;
    }
  }
  return score;
}

int _gfMul(int x, int y) {
  var r = 0;
  var a = x, b = y;
  while (b > 0) {
    if ((b & 1) != 0) r ^= a;
    a = (a << 1) ^ ((a & 0x80) != 0 ? 0x11D : 0);
    b >>= 1;
  }
  return r;
}

List<int> _rsGenerator(int deg) {
  var poly = [1];
  var root = 1;
  for (var i = 0; i < deg; i++) {
    final next = List<int>.filled(poly.length + 1, 0);
    for (var j = 0; j < poly.length; j++) {
      next[j] ^= poly[j];
      next[j + 1] ^= _gfMul(poly[j], root);
    }
    poly = next;
    root = _gfMul(root, 2);
  }
  return poly.sublist(1);
}

List<int> _rsRemainder(List<int> data, List<int> gen) {
  final res = List<int>.filled(gen.length, 0, growable: true);
  for (final b in data) {
    final factor = b ^ res.removeAt(0);
    res.add(0);
    for (var i = 0; i < gen.length; i++) {
      res[i] ^= _gfMul(gen[i], factor);
    }
  }
  return res;
}

class QrCodeView extends StatelessWidget {
  const QrCodeView({super.key, required this.data, this.size = 180, this.accent});
  final String data;
  final double size;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final matrix = encodeQrMatrix(data);
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: CustomPaint(
        painter: _QrPainter(matrix),
        size: Size.square(size - 20),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.matrix);
  final List<List<bool>> matrix;

  @override
  void paint(Canvas canvas, Size size) {
    final n = matrix.length;
    final cell = size.width / n;
    final paint = Paint()..color = const Color(0xFF07070A);
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (matrix[r][c]) {
          canvas.drawRect(Rect.fromLTWH(c * cell, r * cell, cell + 0.35, cell + 0.35), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) => oldDelegate.matrix != matrix;
}
