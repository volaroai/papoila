import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../pairing/noise.dart';
import '../pairing/pairing_code.dart';

String _text(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

bool _isHash(Object? text) =>
    text is String && RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(text);

/// Only the name of the server and its port are kept. What goes to it has to be
/// encrypted on the way, except on this very phone, which tests use.
Uri? _serverAddress(String text) {
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
  final here = uri.host == '127.0.0.1' && uri.scheme == 'http';
  if (uri.scheme != 'https' && !here) return null;
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
  );
}

/// The server that a family uses to listen from outside home, as the nursery
/// phone keeps it.
class OutsideServer {
  const OutsideServer._(this.address, this.code);

  /// Reads the setup link that the person got when the server was set up:
  /// `https://monitor.example.org/#ABCD-EFGH-JKLM-NPQR`. Null for anything else.
  static OutsideServer? parse(String text) {
    final link = text.trim();
    final address = _serverAddress(
      link.contains('://') ? link : 'https://$link',
    );
    final mark = link.indexOf('#');
    if (address == null || mark < 0) return null;
    final code = normalizeCode(link.substring(mark + 1));
    return code.length < 16 ? null : OutsideServer._(address, code);
  }

  final Uri address;

  /// Lets a nursery phone use the server. Parent phones never see it.
  final String code;

  String get link => '$address/#$code';
}

/// What a parent phone needs to call the nursery phone from outside home.
///
/// It opens a line to the nursery phone and no more. The nursery phone still
/// asks for the key that it remembers, and turns away any other.
class OutsideTicket {
  const OutsideTicket({
    required this.address,
    required this.family,
    required this.token,
  });

  static OutsideTicket? fromJson(Object? json) {
    if (json is! Map) return null;
    final address = _serverAddress('${json['address']}');
    final family = json['family'], token = json['token'];
    if (address == null || !_isHash(family) || !_isHash(token)) return null;
    return OutsideTicket(
      address: address,
      family: family as String,
      token: token as String,
    );
  }

  final Uri address;
  final String family;
  final String token;

  Map<String, dynamic> toJson() => {
    'address': '$address',
    'family': family,
    'token': token,
  };

  @override
  bool operator ==(Object other) =>
      other is OutsideTicket &&
      other.address == address &&
      other.family == family &&
      other.token == token;

  @override
  int get hashCode => Object.hash(address, family, token);
}

/// The names under which one family is known to its server.
///
/// All of them come from the nursery phone's own key, so there is nothing more
/// to keep, and a nursery phone that starts afresh is a new family.
class FamilyNames {
  FamilyNames._(this._secret);

  static Future<FamilyNames> of(NoiseKey nursery) async => FamilyNames._(
    Hmac(
      sha256,
      await nursery.private(),
    ).convert(utf8.encode('nightmonitor outside 1')).bytes,
  );

  final List<int> _secret;

  String _named(String what) =>
      _text(Hmac(sha256, _secret).convert(utf8.encode(what)).bytes);

  static String hash(String token) =>
      _text(sha256.convert(utf8.encode(token)).bytes);

  /// Proves to the server that this is the family's nursery phone.
  late final String owner = _named('nursery');

  /// The server knows a family by the hash of [owner], so nobody can pretend.
  late final String family = hash(owner);

  /// What the parent phone with the public key [phone] shows the server.
  String tokenOf(String phone) => _named('parent $phone');

  OutsideTicket ticket(OutsideServer server, String phone) => OutsideTicket(
    address: server.address,
    family: family,
    token: tokenOf(phone),
  );
}
