/// Writes JSON exactly the way the web's JSON.stringify does (compact, same escapes, same number
/// text). A backup file's SHA-256 is taken over that text, so the app and the website must agree
/// to the byte.
String jsJson(Object? v) {
  final b = StringBuffer();
  _write(b, v);
  return b.toString();
}

const _hex = '0123456789abcdef';

void _string(StringBuffer b, String s) {
  b.write('"');
  for (var i = 0; i < s.length; i++) {
    final c = s.codeUnitAt(i);
    switch (c) {
      case 0x22:
        b.write(r'\"');
      case 0x5c:
        b.write(r'\\');
      case 0x08:
        b.write(r'\b');
      case 0x0c:
        b.write(r'\f');
      case 0x0a:
        b.write(r'\n');
      case 0x0d:
        b.write(r'\r');
      case 0x09:
        b.write(r'\t');
      default:
        final high = c >= 0xd800 && c <= 0xdbff;
        final low = c >= 0xdc00 && c <= 0xdfff;
        if (c < 0x20) {
          b.write('\\u00${_hex[c >> 4]}${_hex[c & 15]}');
        } else if (high && i + 1 < s.length && s.codeUnitAt(i + 1) >= 0xdc00 && s.codeUnitAt(i + 1) <= 0xdfff) {
          b.writeCharCode(c);
          b.writeCharCode(s.codeUnitAt(++i));
        } else if (high || low) {
          // A surrogate with no partner is written as an escape, as the web does.
          b.write('\\u${c.toRadixString(16)}');
        } else {
          b.writeCharCode(c);
        }
    }
  }
  b.write('"');
}

String _number(num n) {
  if (n is int) return n.toString();
  final d = n.toDouble();
  if (d.isNaN || d.isInfinite) return 'null';
  if (d == d.truncateToDouble() && d.abs() < 1e21) return d.toInt().toString();
  return d.toString();
}

void _write(StringBuffer b, Object? v) {
  if (v == null) {
    b.write('null');
  } else if (v is bool) {
    b.write(v ? 'true' : 'false');
  } else if (v is num) {
    b.write(_number(v));
  } else if (v is String) {
    _string(b, v);
  } else if (v is List) {
    b.write('[');
    for (var i = 0; i < v.length; i++) {
      if (i > 0) b.write(',');
      _write(b, v[i]);
    }
    b.write(']');
  } else if (v is Map) {
    b.write('{');
    var first = true;
    for (final e in v.entries) {
      if (!first) b.write(',');
      first = false;
      _string(b, e.key.toString());
      b.write(':');
      _write(b, e.value);
    }
    b.write('}');
  } else {
    throw ArgumentError('Cannot write ${v.runtimeType} as JSON');
  }
}
