import 'dart:math';

const _letters = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789';
const _passwordLength = 20;

/// Name and password of the small Wi-Fi that a nursery phone makes itself
/// where there is none. How that works is in `docs/without-wifi.md`.
///
/// They stay the same for as long as a phone is paired. That lets a parent
/// phone go back without scanning, and without Android asking again.
///
/// The password only keeps strangers off that network. Whoever is on it still
/// has to be a paired phone to hear anything.
class OwnNetwork {
  const OwnNetwork({required this.name, required this.password});

  /// Over 110 random bits.
  factory OwnNetwork.random() {
    final random = Random.secure();
    String letters(int count) => List.generate(
      count,
      (_) => _letters[random.nextInt(_letters.length)],
    ).join();
    // Android wants names of this kind to start like this. The rest is what a
    // parent sees when their phone asks whether to connect.
    return OwnNetwork(
      name: 'DIRECT-${letters(2)}-Papoila',
      password: letters(_passwordLength),
    );
  }

  /// Null for anything that this app would not have made.
  static OwnNetwork? parse(Object? text) {
    if (text is! String) return null;
    final match = RegExp(
      r'^(DIRECT-[A-Za-z0-9]{2}-[A-Za-z0-9]{1,20}),([A-Za-z0-9]{8,63})$',
    ).firstMatch(text);
    if (match == null) return null;
    return OwnNetwork(name: match[1]!, password: match[2]!);
  }

  final String name;
  final String password;

  String get text => '$name,$password';

  @override
  bool operator ==(Object other) => other is OwnNetwork && other.text == text;

  @override
  int get hashCode => text.hashCode;
}
