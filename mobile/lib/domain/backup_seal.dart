import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Passphrase protection for a backup file, the same as the website's: AES-GCM with a key made from
/// the passphrase (PBKDF2, SHA-256). The passphrase never leaves the phone and is not stored.
const sealedFormat = 'learivo-backup-encrypted';
const sealIterations = 310000;
const minPassphrase = 8;

Future<SecretKey> _key(String pass, List<int> salt, int iterations) => Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256).deriveKeyFromPassword(password: pass, nonce: salt);

/// True when the text is a passphrase-protected backup envelope.
bool isSealed(String text) => _envelope(text) != null;

Map<String, dynamic>? _envelope(String text) {
  try {
    final o = jsonDecode(text);
    if (o is! Map<String, dynamic>) return null;
    final it = o['iterations'];
    if (o['format'] == sealedFormat && o['version'] == 1 && o['salt'] is String && o['iv'] is String && o['data'] is String && it is int && it >= 100000 && it <= 2000000) return o;
  } catch (_) {}
  return null;
}

/// Encrypts [text] into the file body. Runs off the main thread: the key derivation is slow.
Future<String> seal(String text, String pass) => Isolate.run(() => _sealNow(text, pass));

Future<String> _sealNow(String text, String pass) async {
  final rnd = Random.secure();
  final salt = Uint8List.fromList([for (var i = 0; i < 16; i++) rnd.nextInt(256)]);
  final iv = Uint8List.fromList([for (var i = 0; i < 12; i++) rnd.nextInt(256)]);
  final key = await _key(pass, salt, sealIterations);
  final box = await AesGcm.with256bits().encrypt(utf8.encode(text), secretKey: key, nonce: iv);
  // The web keeps the 16-byte tag at the end of the ciphertext.
  final data = Uint8List.fromList([...box.cipherText, ...box.mac.bytes]);
  return jsonEncode({'format': sealedFormat, 'version': 1, 'iterations': sealIterations, 'salt': base64.encode(salt), 'iv': base64.encode(iv), 'data': base64.encode(data)});
}

class WrongPassphrase implements Exception {
  const WrongPassphrase();
  @override
  String toString() => 'That passphrase does not open this backup, or the file is damaged.';
}

/// Decrypts a protected backup. Throws [WrongPassphrase] for a wrong passphrase or a damaged file.
Future<String> unseal(String text, String pass) {
  final env = _envelope(text);
  if (env == null) throw const FormatException('This file is not a protected Learivo backup.');
  return Isolate.run(() => _unsealNow(env, pass));
}

Future<String> _unsealNow(Map<String, dynamic> env, String pass) async {
  try {
    final key = await _key(pass, base64.decode(env['salt'] as String), env['iterations'] as int);
    final data = base64.decode(env['data'] as String);
    final cut = data.length - 16;
    final box = SecretBox(data.sublist(0, cut), nonce: base64.decode(env['iv'] as String), mac: Mac(data.sublist(cut)));
    return utf8.decode(await AesGcm.with256bits().decrypt(box, secretKey: key));
  } catch (_) {
    throw const WrongPassphrase();
  }
}
