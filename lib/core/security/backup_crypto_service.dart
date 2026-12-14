import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

/// Cryptographic utilities for Spendly local backups.
/// Uses genuine AES-256-GCM authenticated encryption with PBKDF2-HMAC-SHA256
/// key derivation (100,000 iterations), a random 16-byte salt, and a random
/// 12-byte nonce. Never relies on a fake file extension.
///
/// Binary container format:
/// [4 bytes magic "SPBK"] [1 byte version=1] [16 bytes salt] [12 bytes nonce]
/// [N bytes ciphertext + 16 bytes GCM authentication tag]
class BackupCryptoService {
  static const List<int> _magic = [0x53, 0x50, 0x42, 0x4B]; // "SPBK"
  static const int _formatVersion = 1;
  static const int _saltLength = 16;
  static const int _nonceLength = 12;
  static const int _keyLength = 32; // 256-bit key
  static const int _pbkdf2Iterations = 100000;

  static String sha256Hex(Uint8List bytes) => sha256.convert(bytes).toString();

  static bool isEncryptedContainer(Uint8List bytes) {
    if (bytes.length < 4 + 1 + _saltLength + _nonceLength + 16) return false;
    for (var i = 0; i < 4; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    return bytes[4] == _formatVersion;
  }

  static Uint8List encryptBytes({
    required Uint8List plaintext,
    required String passphrase,
  }) {
    if (passphrase.isEmpty) {
      throw ArgumentError('Passphrase cannot be empty for encrypted backup.');
    }
    final rng = Random.secure();
    final salt = Uint8List.fromList(
      List<int>.generate(_saltLength, (_) => rng.nextInt(256)),
    );
    final nonce = Uint8List.fromList(
      List<int>.generate(_nonceLength, (_) => rng.nextInt(256)),
    );
    final key = _deriveKey(passphrase, salt);

    final cipher = GCMBlockCipher(AESEngine());
    final params = AEADParameters(
      KeyParameter(key),
      128, // 128-bit GCM auth tag
      nonce,
      Uint8List.fromList([..._magic, _formatVersion]), // AAD header
    );
    cipher.init(true, params);
    final cipherText = cipher.process(plaintext);

    final out = BytesBuilder(copy: false)
      ..add(_magic)
      ..addByte(_formatVersion)
      ..add(salt)
      ..add(nonce)
      ..add(cipherText);
    return out.toBytes();
  }

  static Uint8List decryptBytes({
    required Uint8List container,
    required String passphrase,
  }) {
    if (!isEncryptedContainer(container)) {
      throw const FormatException('File is not a valid Spendly encrypted backup.');
    }
    final saltStart = 5;
    final nonceStart = saltStart + _saltLength;
    final payloadStart = nonceStart + _nonceLength;

    final salt = container.sublist(saltStart, nonceStart);
    final nonce = container.sublist(nonceStart, payloadStart);
    final cipherText = container.sublist(payloadStart);
    final key = _deriveKey(passphrase, salt);

    final cipher = GCMBlockCipher(AESEngine());
    final params = AEADParameters(
      KeyParameter(key),
      128,
      nonce,
      Uint8List.fromList([..._magic, _formatVersion]),
    );
    cipher.init(false, params);
    try {
      return cipher.process(cipherText);
    } on InvalidCipherTextException {
      throw const FormatException(
        'Decryption failed: incorrect passphrase or corrupted backup file.',
      );
    }
  }

  static Uint8List _deriveKey(String passphrase, Uint8List salt) {
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(salt, _pbkdf2Iterations, _keyLength));
    return derivator.process(Uint8List.fromList(utf8.encode(passphrase)));
  }
}
