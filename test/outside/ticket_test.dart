import 'package:flutter_test/flutter_test.dart';
import 'package:night_test/link.dart';
import 'package:night_test/outside/server_line.dart';
import 'package:night_test/outside/ticket.dart';
import 'package:night_test/pairing/noise.dart';

void main() {
  test('reads a setup link, however it was typed', () {
    for (final text in [
      'https://monitor.example.org/#ABCD-EFGH-JKLM-NPQR',
      ' monitor.example.org#abcd efgh jklm npqr ',
      'https://monitor.example.org/some/page?x=1#ABCDEFGHJKLMNPQR',
    ]) {
      final server = OutsideServer.parse(text)!;
      expect('${server.address}', 'https://monitor.example.org');
      expect(server.code, 'ABCDEFGHJKLMNPQR');
      expect(OutsideServer.parse(server.link)!.link, server.link);
    }
  });

  test('takes no server that would be called without encryption', () {
    for (final text in [
      'http://monitor.example.org/#ABCDEFGHJKLMNPQR',
      'http://192.168.1.2/#ABCDEFGHJKLMNPQR',
      'https://me@monitor.example.org/#ABCDEFGHJKLMNPQR',
      'https://monitor.example.org/#ABCD',
      'https://monitor.example.org/',
      'nightmonitor:2:ABCD',
      '',
    ]) {
      expect(OutsideServer.parse(text), isNull, reason: text);
    }
  });

  test('every phone has a token of its own, the same every evening', () async {
    final server = OutsideServer.parse('https://a.example/#ABCDEFGHJKLMNPQR')!;
    final key = await NoiseKey.generate();
    final names = await FamilyNames.of(key);
    final again = await FamilyNames.of(
      await NoiseKey.fromPrivate(await key.private()),
    );
    final other = await FamilyNames.of(await NoiseKey.generate());
    final ticket = names.ticket(server, 'ana');
    expect(ticket, again.ticket(server, 'ana'));
    expect(ticket.token, isNot(names.ticket(server, 'rui').token));
    expect(ticket.token, isNot(other.ticket(server, 'ana').token));
    expect(ticket.family, isNot(other.family));
    expect(ticket.token, isNot(names.owner));
    expect(OutsideTicket.fromJson(ticket.toJson()), ticket);
  });

  test('keeps the relay on TLS and drops port 53', () {
    final servers = iceServersOf([
      {
        'urls': [
          'turn:turn.example:3478?transport=udp',
          'turn:turn.example:53?transport=udp',
          'turns:turn.example:5349?transport=tcp',
        ],
        'username': 'u',
        'credential': 'c',
      },
      {'urls': 'not a list'},
    ]);
    expect(servers.single['urls'], [
      'turn:turn.example:3478?transport=udp',
      'turns:turn.example:5349?transport=tcp',
    ]);
  });

  test('asks for steady sound, and changes nothing else', () {
    const sdp =
        'v=0\r\na=rtpmap:111 opus/48000/2\r\n'
        'a=fmtp:111 minptime=10;useinbandfec=1\r\na=fmtp:98 profile-id=0\r\n';
    expect(
      steadySound(sdp),
      sdp.replaceFirst('useinbandfec=1', 'useinbandfec=1;cbr=1'),
    );
  });
}
