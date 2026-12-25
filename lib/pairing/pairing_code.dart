import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'secure_link.dart';

const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const _codeLength = 16;

/// 80 random bits, in letters and digits that are hard to mix up.
String newPairingCode() {
  final random = Random.secure();
  return List.generate(
    _codeLength,
    (_) => _alphabet[random.nextInt(32)],
  ).join();
}

String normalizeCode(String code) =>
    code.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

bool isPairingCode(String typed) => normalizeCode(typed).length == _codeLength;

/// What the handshake needs in place of [code]: 32 bytes used for nothing else.
List<int> pairingSecret(String code) =>
    sha256.convert(utf8.encode('nightmonitor pairing 2|$code')).bytes;

/// What the nursery phone shows: where it is, which key is its own, and a code
/// that lets one phone in.
class PairingInvitation {
  const PairingInvitation({
    required this.code,
    required this.addresses,
    this.nurseryKey,
  });

  /// Null for anything that is not one of our codes.
  static PairingInvitation? parse(String text) {
    final parts = text.trim().split(':');
    if (parts.length != 5 || '${parts[0]}:${parts[1]}' != _mark) return null;
    final code = normalizeCode(parts[2]);
    final key = parts[3];
    final addresses = parts[4].split(',');
    if (code.length != _codeLength ||
        !isPhoneKey(key) ||
        addresses.length > 8 ||
        addresses.any((it) => InternetAddress.tryParse(it) == null)) {
      return null;
    }
    return PairingInvitation(code: code, addresses: addresses, nurseryKey: key);
  }

  static const _mark = 'nightmonitor:2';

  final String code;

  /// Every address the nursery phone has. Only some may be reachable.
  final List<String> addresses;

  /// Null when a person typed the code. Then knowing the code is the only
  /// proof that it is the nursery phone.
  final String? nurseryKey;

  String get payload => '$_mark:$code:$nurseryKey:${addresses.join(',')}';

  /// In groups of four, for a person to type.
  String get spacedCode =>
      RegExp('.{1,4}').allMatches(code).map((m) => m[0]).join(' ');
}
