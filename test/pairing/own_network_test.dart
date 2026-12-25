import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/pairing/own_network.dart';

void main() {
  test('every phone makes another name and password', () {
    final made = [for (var i = 0; i < 100; i++) OwnNetwork.random()];
    expect({for (final network in made) network.password}, hasLength(100));
    for (final network in made) {
      // What Android accepts for a network of this kind.
      expect(network.name, matches(RegExp(r'^DIRECT-[A-Za-z0-9]{2}-Papoila$')));
      expect(network.password, matches(RegExp(r'^[A-Za-z0-9]{20}$')));
      expect(OwnNetwork.parse(network.text), network);
    }
  });

  test('nothing but a network of this app is one', () {
    for (final other in [
      null,
      7,
      '',
      'HomeWifi,password1234',
      'DIRECT-ab-Papoila',
      'DIRECT-ab-Papoila,short',
      'DIRECT-ab-Papoila,password with spaces',
      'DIRECT-ab-Papoila,password1234,more',
    ]) {
      expect(OwnNetwork.parse(other), isNull, reason: '$other');
    }
  });
}
