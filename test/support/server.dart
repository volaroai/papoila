import 'dart:async';
import 'dart:convert';
import 'dart:io';

const _program = 'server/node_modules/.bin/workerd';

/// Why the tests that need the real server can't run here. Null when they can.
String? get noServer => File(_program).existsSync()
    ? null
    : 'Run "npm ci" in server/ first, to have the server on this machine';

/// The real server, on this machine, with nothing from an earlier test.
class LocalServer {
  LocalServer._(this._process, this.port, this._folder);

  static const code = 'ABCDEFGHJKLMNPQR';
  final Process _process;
  final int port;
  final Directory _folder;

  static Future<LocalServer> start({
    int? port,
    Directory? folder,
    Map<String, String> settings = const {},
  }) async {
    if (port == null) {
      final free = await ServerSocket.bind('127.0.0.1', 0);
      port = free.port;
      await free.close();
    }
    folder ??= await Directory.systemTemp.createTemp('server');
    final env = File('${folder.path}/env');
    await env.writeAsString(
      {
        'SETUP_CODE': code,
        ...settings,
      }.entries.map((it) => '${it.key}=${it.value}\n').join(),
    );
    final process = await Process.start(_program, [
      'serve', 'server', '-s', 'http=127.0.0.1:$port', //
      '--data-dir', folder.path, '--env-file', env.path,
    ]);
    unawaited(process.stdout.drain<void>());
    process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .where((line) => line.contains('rror'))
        .listen(stderr.writeln);
    final server = LocalServer._(process, port, folder);
    for (var i = 0; ; i++) {
      try {
        (await Socket.connect('127.0.0.1', port)).destroy();
        return server;
      } on SocketException {
        if (i == 100) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  }

  String get link => 'http://127.0.0.1:$port/#$code';

  Future<void> kill() async {
    _process.kill(ProcessSignal.sigkill);
    await _process.exitCode;
  }

  /// The same server after a crash, with what it had stored.
  Future<LocalServer> restart() => start(port: port, folder: _folder);

  Future<void> remove() async {
    await kill();
    await _folder.delete(recursive: true);
  }
}
