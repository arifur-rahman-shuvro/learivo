import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

// MD5 and the question content hash. The account stores md5(normalized stem + "|" + type)
// and the web app reproduces it to spot copies before importing; this does the same.
// Port of src/modules/question-bank/domain/hash.ts.

const _mask = 0xFFFFFFFF;
const _s = [7, 12, 17, 22, 5, 9, 14, 20, 4, 11, 16, 23, 6, 10, 15, 21];
final _k = List<int>.generate(64, (i) => (math.sin(i + 1).abs() * 4294967296).floor() & _mask);

/// MD5 of the UTF-8 bytes of [input], as lowercase hex.
String md5Hex(String input) {
  final bytes = utf8.encode(input);
  final len = bytes.length;
  final paddedLen = (((len + 8) >> 6) << 6) + 64;
  final p = Uint8List(paddedLen)..setAll(0, bytes);
  p[len] = 0x80;
  final bd = ByteData.sublistView(p);
  bd.setUint32(paddedLen - 8, (len * 8) & _mask, Endian.little);
  bd.setUint32(paddedLen - 4, (len * 8) >> 32, Endian.little);

  var a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
  for (var off = 0; off < paddedLen; off += 64) {
    final m = [for (var i = 0; i < 16; i++) bd.getUint32(off + i * 4, Endian.little)];
    var a = a0, b = b0, c = c0, d = d0;
    for (var i = 0; i < 64; i++) {
      int f, g;
      if (i < 16) {
        f = (b & c) | ((~b & _mask) & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | ((~d & _mask) & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | (~d & _mask));
        g = (7 * i) % 16;
      }
      final tmp = d;
      d = c;
      c = b;
      final x = (a + f + _k[i] + m[g]) & _mask;
      final s = _s[(i >> 4) * 4 + (i % 4)];
      b = (b + (((x << s) & _mask) | (x >> (32 - s)))) & _mask;
      a = tmp;
    }
    a0 = (a0 + a) & _mask;
    b0 = (b0 + b) & _mask;
    c0 = (c0 + c) & _mask;
    d0 = (d0 + d) & _mask;
  }
  final out = ByteData(16)
    ..setUint32(0, a0, Endian.little)
    ..setUint32(4, b0, Endian.little)
    ..setUint32(8, c0, Endian.little)
    ..setUint32(12, d0, Endian.little);
  return [for (var i = 0; i < 16; i++) out.getUint8(i).toRadixString(16).padLeft(2, '0')].join();
}

/// Same rule as the database: trim spaces, collapse whitespace, lower-case.
String normalizeStem(String stem) =>
    stem.replaceAll(RegExp(r'^ +| +$'), '').replaceAll(RegExp(r'[ \t\n\r\f\v]+'), ' ').toLowerCase();

String contentHash(String stem, String qtype) => md5Hex('${normalizeStem(stem)}|$qtype');
