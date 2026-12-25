import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'crying.dart';
import 'host.dart';
import 'light.dart';
import 'outside/server_line.dart';
import 'outside/ticket.dart';
import 'pairing/finder.dart';
import 'pairing/noise.dart';
import 'pairing/own_network.dart';
import 'pairing/paired_phones.dart';
import 'pairing/secure_link.dart';
import 'trouble.dart';

const beatEvery = Duration(seconds: 5);
const _staleAfter = Duration(seconds: 12);
const _connectWithin = Duration(seconds: 15);
const _video = {'width': 1280, 'height': 720, 'frameRate': 15};

/// Needs about half the data of VP8, WebRTC's own first choice, for the same
/// picture. See docs/video.md.
const _codec = 'video/vp9';

/// Setting up the camera. A parent who calls must not wait longer for it.
const _cameraWithin = Duration(seconds: 3);

const _joinWithin = Duration(seconds: 10);
const _pairWithin = Duration(seconds: 10);

/// What one parent phone gets of the picture: [scale] divides the width and
/// height of [_video], and [maxBitrate] is in bits per second.
///
/// The limit matters most in the dark. Grain fills whatever it is given and
/// shows nothing of the baby, so more data doesn't make a better picture. How
/// these were chosen is in docs/video.md.
typedef _Quality = ({double scale, int maxBitrate});

const _Quality _alone = (scale: 4 / 3, maxBitrate: 300000);
const _Quality _shared = (scale: 2, maxBitrate: 150000);

/// A brightened picture leaves the camera at half of [_video] already.
_Quality _asBrightened(_Quality quality) =>
    (scale: 1, maxBitrate: quality.maxBitrate);

/// Each one costs the nursery phone a connection of its own.
const mostListeners = 4;

/// Without contact for this long, a phone no longer holds a place.
const _goneAfter = Duration(seconds: 30);

/// Callers that have not proven who they are yet. More are turned away.
const _mostStrangers = 16;
const _reportEvery = 24; // heartbeats, so 2 minutes
const _flatMicrophoneAfter = 6; // heartbeats, so 30 seconds

/// At home there are no [servers], and nothing depends on the internet. A call
/// through the family's server needs them to get out of both networks.
Map<String, dynamic> _rtcConfig(List<Map<String, dynamic>> servers) => {
  'iceServers': servers,
  if (_relayOnly && servers.isNotEmpty) 'iceTransportPolicy': 'relay',
};

/// A test build that never connects directly, to see that the relay works.
const _relayOnly = bool.fromEnvironment('RELAY_ONLY');

/// Asks for sound that takes the same number of bytes, quiet or loud. Otherwise
/// a relay could tell from the size of the packets when the baby cries.
String steadySound(String sdp) {
  final opus = RegExp(
    r'^a=rtpmap:(\d+) opus/',
    multiLine: true,
    caseSensitive: false,
  ).firstMatch(sdp)?[1];
  return sdp.replaceFirstMapped(
    RegExp('^(a=fmtp:$opus [^\r\n]*)', multiLine: true),
    (line) => '${line[1]};cbr=1',
  );
}

/// How the sound and picture travel, for the log and the server's bill.
/// [bytes] is everything so far on this connection. Null while there is none.
({bool relayed, int bytes})? _routeOf(List<StatsReport> reports) {
  Map<dynamic, dynamic>? byId(Object? id) => reports
      .where((report) => report.id == id && id != null)
      .firstOrNull
      ?.values;
  final pair = byId(_stat(reports, 'transport')?['selectedCandidatePairId']);
  if (pair == null) return null;
  bool relays(String side) => byId(pair[side])?['candidateType'] == 'relay';
  return (
    relayed: relays('localCandidateId') || relays('remoteCandidateId'),
    bytes:
        ((pair['bytesReceived'] as num?) ?? 0).toInt() +
        ((pair['bytesSent'] as num?) ?? 0).toInt(),
  );
}

Future<void> _initializeWebRtc() => WebRTC.initialize(
  options: {
    // Noise suppression is built to keep speech and drop other sounds, which
    // is the wrong instinct for a crying baby.
    'bypassVoiceProcessing': true,
    'androidAudioConfiguration': AndroidAudioConfiguration.media.toMap(),
  },
);

/// Average level between two readings of WebRTC's running energy total.
///
/// Returns null when no samples arrived, and -120 for pure digital silence,
/// which a working microphone never produces.
class LevelMeter {
  double? _energy;
  double? _seconds;

  double? read(Map<dynamic, dynamic>? stats) {
    final energy = (stats?['totalAudioEnergy'] as num?)?.toDouble();
    final seconds = (stats?['totalSamplesDuration'] as num?)?.toDouble();
    final lastEnergy = _energy, lastSeconds = _seconds;
    _energy = energy;
    _seconds = seconds;
    if (energy == null || seconds == null) return null;
    if (lastEnergy == null || lastSeconds == null) return null;
    final elapsed = seconds - lastSeconds;
    if (elapsed <= 0) return null;
    final power = (energy - lastEnergy) / elapsed;
    if (power <= 0) return -120;
    return max(-120, 10 * log(power) / ln10);
  }
}

/// Decides whether a heartbeat proves the baby is being heard.
class HeartbeatJudge {
  int _flat = 0;
  int? _packets;

  /// Null when all is well, otherwise the reason it is not.
  String? problem({required double? microphoneDb, required int? packets}) {
    final working = microphoneDb != null && microphoneDb > -120;
    _flat = working ? 0 : _flat + 1;
    final before = _packets;
    _packets = packets;
    if (_flat >= _flatMicrophoneAfter) return 'microphone_silent';
    if (packets == null) return 'no_audio_stream';
    if (before != null && packets <= before) return 'audio_stalled';
    return null;
  }
}

Map<dynamic, dynamic>? _stat(
  List<StatsReport> reports,
  String type, {
  String? kind,
}) {
  for (final report in reports) {
    if (report.type != type) continue;
    if (kind == null || report.values['kind'] == kind) return report.values;
  }
  return null;
}

/// A code that lets in one new phone.
class Invitation {
  Invitation._(this.code, this.until);

  final String code;
  final DateTime until;
  final _scanned = Completer<KnownPhone?>();

  /// The phone that used the code. It may listen from then on, but only for as
  /// long as this invitation stands. Letting it in for good is up to a person.
  KnownPhone? newcomer;

  /// Completes with that phone, or with null when the code was withdrawn.
  Future<KnownPhone?> get scanned => _scanned.future;
}

/// One parent phone, and everything that is its own: a bad connection, or a
/// parent who stops, must never touch another one.
class _Listener {
  _Listener(this.phone, this.link, this.iceServers);

  /// Its key.
  final String phone;
  final SecureLink link;
  final List<Map<String, dynamic>> iceServers;
  final meter = LevelMeter();
  RTCPeerConnection? peer;
  RTCDataChannel? channel;
  RTCRtpSender? video;
  bool connected = false;

  /// When [connected] last changed.
  DateTime since = clock.now();
  bool wantsVideo = false;
  bool wantsCries = false;

  /// What its video was last set to.
  ({bool active, _Quality quality})? shown;

  bool get gone => !connected && clock.now().difference(since) > _goneAfter;

  Future<void> send(Map<String, dynamic> message) async {
    final channel = this.channel;
    if (channel?.state != RTCDataChannelState.RTCDataChannelOpen) return;
    await channel!.send(RTCDataChannelMessage(jsonEncode(message)));
  }

  Future<void> close() async {
    connected = false;
    channel = null;
    await link.close();
    await peer?.close();
  }
}

/// The phone in the baby's room: captures, answers the parents, sends beats.
class NurseryLink extends ChangeNotifier {
  NurseryLink({
    required this.host,
    required this.key,
    required this.knows,
    required this._camera,
    this._boost = false,
    this.onCameraSwitched,
    this.onNightBoost,
    this.onHeardBy,
    this.onManage,
    this.ticketFor,
    this.network,
    this.port = linkPort,
  });

  final Host host;

  /// This phone's own key.
  final NoiseKey key;

  /// Whether the phone with this key may listen.
  final bool Function(String key) knows;

  /// Told when a phone that may listen has connected.
  /// [at] is this phone's address that it called, or null when it came through
  /// the family's server.
  final void Function(String key, String? at)? onHeardBy;

  /// The network this phone would make where there is no Wi-Fi. Paired phones
  /// are told, so that they can go there without a scan.
  final Future<OwnNetwork> Function()? network;

  /// Talks to a paired phone that asked to see or change who may listen, until
  /// that phone hangs up.
  final Future<void> Function(SecureLink link)? onManage;

  /// How the paired phone with this key can call from outside home. Null when
  /// it can't.
  final OutsideTicket? Function(String key)? ticketFor;

  /// Told after a switch, from this phone or the parent's, that worked.
  final void Function(CameraChoice)? onCameraSwitched;

  /// Told when somebody turned the brightening on or off.
  final void Function(bool on)? onNightBoost;
  final int port;

  ServerSocket? _server;
  MediaStream? _media;

  /// By key. The last one stays after it is gone, because the microphone can
  /// only be measured on its way to somebody.
  final _listeners = <String, _Listener>{};

  /// Every open line with a phone that has proven its key.
  final _lines = <SecureLink>{};
  Invitation? _invitation;
  DateTime? _strangerLoggedAt;
  String _name = '';
  int _strangers = 0;
  Timer? _timer;
  int _beats = 0;
  bool _beating = false;
  bool _changing = false;
  bool _stopped = false;
  bool _spotCrying = false;
  bool _directing = false;
  bool _directAgain = false;
  Light _light = const Light();
  int _flashLevels = 0;
  LightProblem? _lightProblem;
  bool _cameraStuck = false;
  CameraChoice _camera;

  /// Whether the picture should be brightened when somebody looks.
  bool _boost;
  bool _boostTooWarm = false;

  /// Whether it is being brightened now, or was asked to be.
  bool _night = false;
  bool _brightened = false;

  /// How the camera is set up. Null when that isn't certain.
  ({double? flash, bool night})? _filmed = _untouched;
  static const ({double? flash, bool night}) _untouched = (
    flash: null,
    night: false,
  );

  NurseryState get state => NurseryState(
    camera: _camera,
    light: _light,
    flashLevels: _flashLevels,
    lightProblem: _lightProblem,
    cameraStuck: _cameraStuck,
    canBoost: _canBoost,
    nightBoost: _canBoost && _boost,
    boostTooWarm: _boostTooWarm,
  );

  bool get _canBoost => host.canBrighten && _camera != CameraChoice.off;

  MediaStream? get media => _media;
  double? microphoneDb;

  /// The keys of the phones that are connected now.
  Set<String> get connected => {
    for (final listener in _listeners.values)
      if (listener.connected) listener.phone,
  };

  /// Heartbeats so far, and what the battery said at the last one.
  int get beats => _beats;
  Map<String, dynamic> battery = const {};

  /// When each parent phone last confirmed that sound reaches it.
  final heardAt = <String, DateTime>{};

  /// False once the system takes the camera away.
  bool cameraRunning = true;

  /// Whether this phone lets the app run all night. The parent phone is told.
  bool? allowedAllNight;

  /// The phone that used the code. See [Invitation.newcomer].
  KnownPhone? get newcomer => _invitation?.newcomer;

  /// Lets in one new phone that knows [code], for as long as [life]. [name] is
  /// what that phone will call this one. An earlier code stops working.
  Invitation invite(
    String code, {
    required String name,
    required Duration life,
  }) {
    if (_invitation case final earlier?) unawaited(withdraw(earlier));
    _name = name;
    return _invitation = Invitation._(code, clock.now().add(life));
  }

  /// The code stops working, and a phone that used it is cut off, unless it
  /// was let in for good.
  Future<void> withdraw(Invitation invitation) async {
    if (_invitation == invitation) _invitation = null;
    if (!invitation._scanned.isCompleted) invitation._scanned.complete(null);
    final newcomer = invitation.newcomer;
    if (newcomer != null && !knows(newcomer.key)) await cutOff(newcomer.key);
  }

  /// Checked here as well, because the screen may be asleep when time is up.
  String? get _code => switch (_invitation) {
    final invitation? when clock.now().isBefore(invitation.until) =>
      invitation.code,
    _ => null,
  };

  Future<void> start() async {
    await _initializeWebRtc();
    if (Platform.isIOS) {
      await Helper.setAppleAudioIOMode(AppleAudioIOMode.localAndRemote);
    }
    final media = await _capture({
      'audio': {
        'echoCancellation': false,
        'noiseSuppression': false,
        'autoGainControl': false,
      },
      'video': switch (_camera) {
        CameraChoice.off => false,
        CameraChoice.rear => {..._video, 'facingMode': 'environment'},
        CameraChoice.front => {..._video, 'facingMode': 'user'},
      },
    });
    _media = media;
    for (final track in media.getTracks()) {
      void on(String event, {required bool running}) {
        host.log(event, {'kind': track.kind});
        if (track.kind != 'video') return;
        cameraRunning = running;
        notifyListeners();
      }

      track.onEnded = () => on('track_ended', running: false);
      track.onMute = () => on('track_muted', running: false);
      track.onUnMute = () => on('track_unmuted', running: true);
    }
    await _countFlashLevels();
    await answerCalls();
    _timer = Timer.periodic(beatEvery, (_) => _beat());
  }

  Future<MediaStream> _capture(Map<String, dynamic> wanted) async {
    try {
      return await navigator.mediaDevices.getUserMedia(wanted);
    } catch (error) {
      throw TroubleException(Trouble.capture, error);
    }
  }

  /// Lets phones connect. Part of [start], and apart from it only so that who
  /// gets in can be tested without a microphone.
  @visibleForTesting
  Future<int> answerCalls() async {
    final server = _server = await ServerSocket.bind(
      InternetAddress.anyIPv4,
      port,
    );
    unawaited(_serve(server));
    return server.port;
  }

  /// Swaps cameras inside the running video track, so the sound, which has
  /// its own track, carries on.
  Future<void> switchCamera() async {
    final tracks = _media?.getVideoTracks() ?? const <MediaStreamTrack>[];
    if (_changing || tracks.isEmpty) return;
    _changing = true;
    try {
      _lightProblem = null;
      _cameraStuck = false;
      // The screen lights only for the front camera. The flash stays the same
      // light, but has to be let go of while the cameras change.
      final flash = _light.on && state.usesFlash
          ? _light.copyWith(flash: true)
          : null;
      if (_light.on) await _applyLight(_light.copyWith(on: false));
      final isFront = await Helper.switchCamera(tracks.first);
      _camera = isFront ? CameraChoice.front : CameraChoice.rear;
      _filmed = _untouched;
      await host.log('camera_switched', {'camera': _camera.name});
      onCameraSwitched?.call(_camera);
      await _countFlashLevels();
      if (_night) await _filmAtNight(true);
      if (flash != null) await _relight(flash);
    } catch (error) {
      _cameraStuck = true;
      await host.log('camera_switch_error', {'error': '$error'});
    } finally {
      _changing = false;
      _stateChanged();
    }
  }

  Future<void> _countFlashLevels() async {
    try {
      _flashLevels = await host.flashLevels(
        rearFilms: _camera == CameraChoice.rear,
      );
    } catch (error) {
      // No reason to go without the sound.
      _flashLevels = 0;
      await host.log('light_error', {'error': '$error'});
    }
  }

  /// The camera that was just closed can hold on to the flash for a moment.
  Future<void> _relight(Light light) async {
    for (var tries = 3; ; tries--) {
      try {
        return await _applyLight(light);
      } catch (error) {
        if (tries > 1) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          continue;
        }
        _lightProblem = LightProblem.failed;
        await host.log('light_error', {'error': '$error'});
        return;
      }
    }
  }

  /// Off by default, and changed only by a person or by [lightDanger].
  Future<void> setLight(Light light) async {
    if (_changing || !state.hasLight) return;
    _changing = true;
    try {
      _lightProblem = light.on ? lightDanger(await host.battery()) : null;
      if (_lightProblem != null) light = light.copyWith(on: false);
      await _applyLight(light);
    } catch (error) {
      _lightProblem = LightProblem.failed;
      await host.log('light_error', {'error': '$error'});
    } finally {
      _changing = false;
      _stateChanged();
    }
  }

  Future<void> _applyLight(Light light) async {
    final flash = state.withLight(light).usesFlash;
    if (_light.on && (!light.on || flash != state.usesFlash)) {
      await _shine(null, flash: state.usesFlash);
      _light = _light.copyWith(on: false);
    }
    if (light.on) await _shine(light.level, flash: flash);
    _light = light;
    await host.log('light', {
      ...light.toJson(),
      'camera': _camera.name,
      'reason': ?_lightProblem?.name,
    });
  }

  Future<void> _shine(double? level, {required bool flash}) async {
    if (!flash) return host.screenLight(level);
    if (_camera != CameraChoice.rear) return host.torch(level);
    try {
      await _film(flash: level, night: _night);
    } catch (error) {
      // An unusual camera. The plugin's own way can't dim the flash.
      await host.log('film_error', {'error': '$error'});
      await _media!.getVideoTracks().first.setTorch(level != null);
    }
  }

  Future<void> _film({required double? flash, required bool night}) async {
    final wanted = (flash: flash, night: night);
    if (wanted == _filmed) return;
    final track = _media!.getVideoTracks().first;
    // It may still happen after the time is up.
    _filmed = null;
    await host
        .film(track.id!, flash: flash, night: night)
        .timeout(_cameraWithin);
    _filmed = wanted;
  }

  /// Brightens the picture for everyone who looks, until somebody turns it off
  /// or the phone gets too warm.
  Future<void> setNightBoost(bool on) async {
    if (!_canBoost) return;
    _boostTooWarm =
        on && lightDanger(await host.battery()) == LightProblem.tooWarm;
    await _setBoost(on && !_boostTooWarm);
    if (!_boostTooWarm) onNightBoost?.call(on);
  }

  Future<void> _setBoost(bool on) async {
    _boost = on;
    await host.log('night_boost', {'on': on, 'tooWarm': _boostTooWarm});
    await _directVideo();
    _stateChanged();
  }

  /// Two separate ways to see more, and either is of use without the other.
  Future<void> _seeAtNight(bool on) async {
    _night = on;
    try {
      await host
          .brighten(on ? _media!.getVideoTracks().first.id : null)
          .timeout(_cameraWithin);
      _brightened = on;
    } catch (error) {
      _brightened = false;
      await host.log('brighten_error', {'error': '$error'});
    }
    await _filmAtNight(on);
  }

  Future<void> _filmAtNight(bool on) async {
    try {
      final flash =
          _light.on && state.usesFlash && _camera == CameraChoice.rear;
      await _film(flash: flash ? _light.level : null, night: on);
    } catch (error) {
      await host.log('film_error', {'error': '$error'});
    }
  }

  /// Asked for by each parent phone with every heartbeat it answers.
  Future<void> _spotCryingIfWanted() => _setSpotCrying(
    _listeners.values.any((it) => it.connected && it.wantsCries),
  );

  Future<void> _setSpotCrying(bool on) async {
    if (on == _spotCrying) return;
    _spotCrying = on;
    try {
      final track = _media!.getAudioTracks().first;
      await host.spotCrying(on ? track.id : null);
    } catch (error) {
      await host.log('cry_error', {'error': '$error'});
    }
  }

  /// Null when it is off or cannot tell. It must never cost a heartbeat.
  Future<double?> _cryScore() async {
    if (!_spotCrying) return null;
    try {
      return await host.cryScore().timeout(const Duration(seconds: 1));
    } catch (_) {
      return null;
    }
  }

  void _stateChanged() {
    _sendState();
    notifyListeners();
  }

  void _sendState() {
    for (final listener in _listeners.values) {
      _sendStateTo(listener);
    }
  }

  void _sendStateTo(_Listener listener) => unawaited(
    listener.send({'state': state}).catchError((Object error) {
      host.log('nursery_send_error', {'error': '$error'});
    }),
  );

  /// Sends the picture to those who are looking, and to nobody else.
  ///
  /// Every phone that looks needs an encoder of its own. From two on, each
  /// gets a smaller picture, so that several of them don't overheat an old
  /// phone.
  Future<void> _directVideo() async {
    _directAgain = true;
    if (_directing) return;
    _directing = true;
    try {
      while (_directAgain) {
        _directAgain = false;
        bool looking(_Listener it) => it.connected && it.wantsVideo;
        final count = _listeners.values.where(looking).length;
        for (final track in _media?.getVideoTracks() ?? const []) {
          track.enabled = count > 0;
        }
        final night = _canBoost && _boost && count > 0;
        if (night != _night && !_stopped) await _seeAtNight(night);
        final quality = count > 1 ? _shared : _alone;
        for (final listener in _listeners.values.toList()) {
          await _show(
            listener,
            active: looking(listener),
            quality: _brightened ? _asBrightened(quality) : quality,
          );
        }
      }
    } finally {
      _directing = false;
    }
  }

  Future<void> _show(
    _Listener listener, {
    required bool active,
    required _Quality quality,
  }) async {
    final video = listener.video, wanted = (active: active, quality: quality);
    if (video == null || listener.shown == wanted) return;
    // Names only what changes. The rest of what the sender reported is from
    // before the call was set up, and WebRTC refuses it by now.
    final parameters = RTCRtpParameters(
      encodings: [
        RTCRtpEncoding(
          active: active,
          scaleResolutionDownBy: quality.scale,
          maxBitrate: quality.maxBitrate,
        ),
      ],
      // Otherwise one parent's bad connection makes the camera itself film
      // coarser, for all of them.
      degradationPreference: quality.maxBitrate == _shared.maxBitrate
          ? RTCDegradationPreference.MAINTAIN_FRAMERATE_AND_RESOLUTION
          : RTCDegradationPreference.MAINTAIN_RESOLUTION,
    );
    try {
      if (!await video.setParameters(parameters)) throw StateError('Refused');
      listener.shown = wanted;
    } catch (error) {
      // Tried again with the next heartbeat.
      await host.log('nursery_video_error', {'error': '$error'});
    }
  }

  Future<void> stop() async {
    _stopped = true;
    _timer?.cancel();
    try {
      if (_light.on) await _applyLight(_light.copyWith(on: false));
      if (_night) await host.brighten(null);
    } catch (error) {
      // Nothing may keep the phone listening after this.
      await host.log('light_error', {'error': '$error'});
    }
    await _setSpotCrying(false);
    await _server?.close();
    for (final line in _lines.toList()) {
      await line.close();
    }
    for (final listener in _listeners.values.toList()) {
      await listener.close();
    }
    _listeners.clear();
    for (final track in _media?.getTracks() ?? const <MediaStreamTrack>[]) {
      await track.stop();
    }
    await _media?.dispose();
  }

  Future<void> _serve(ServerSocket server) async {
    await for (final socket in server) {
      if (_strangers >= _mostStrangers) {
        socket.destroy();
        continue;
      }
      final code = _code, at = socket.address.address;
      _receive(
        SecureLink.answer(socket, key: key, code: code),
        code,
        const [],
        at: at,
      );
    }
  }

  /// A call that came through the family's server. It has to prove its key like
  /// any other, but a new phone can only be paired at home.
  void answerOutside(Line line, List<Map<String, dynamic>> iceServers) {
    if (_stopped || _strangers >= _mostStrangers) return line.close();
    _receive(SecureLink.answerOver(line, key: key), null, iceServers);
  }

  void _receive(
    Future<SecureLink> answering,
    String? code,
    List<Map<String, dynamic>> iceServers, {
    String? at,
  }) {
    _strangers++;
    unawaited(
      answering
          .whenComplete(() => _strangers--)
          .then((link) => _answer(link, code, iceServers, at))
          .catchError(
            (Object error) =>
                _logStranger('nursery_link_error', {'error': '$error'}),
          ),
    );
  }

  /// Anyone on the Wi-Fi can cause these, so they must not fill the log.
  Future<void> _logStranger(String event, Map<String, dynamic> data) async {
    final now = clock.now(), last = _strangerLoggedAt;
    if (last != null && now.difference(last) < const Duration(seconds: 10)) {
      return;
    }
    _strangerLoggedAt = now;
    await host.log(event, data);
  }

  Future<void> _answer(
    SecureLink link,
    String? code,
    List<Map<String, dynamic>> iceServers,
    String? at,
  ) async {
    _lines.add(link);
    try {
      switch (link.purpose) {
        case LinkPurpose.pairing:
          await _meet(link, code!).timeout(_pairWithin);
        case LinkPurpose.session:
          await _host(link, iceServers, at);
      }
    } finally {
      _lines.remove(link);
      await link.close();
    }
  }

  /// A phone that proved that it knows the code. The first one uses it up, but
  /// may come back with it, in case it never got the answer.
  Future<void> _meet(SecureLink link, String code) async {
    final request = await link.messages.first;
    final invitation = _invitation;
    if (code != _code || request['type'] != 'pair') return;
    if (invitation!.newcomer case final first? when first.key != link.peer) {
      await _logStranger('code_already_used', const {});
      return;
    }
    final phone = invitation.newcomer = KnownPhone.introduced(
      key: link.peer,
      name: request['name'],
    );
    await link.send({'type': 'paired', 'name': _name});
    await host.log('phone_paired');
    if (!invitation._scanned.isCompleted) invitation._scanned.complete(phone);
    notifyListeners();
  }

  bool _mayListen(String phone) => phone == newcomer?.key || knows(phone);

  /// Why the phone with this key may not listen now. Null when it may.
  String? _refusal(String phone) {
    if (!_mayListen(phone)) return 'not_paired';
    final others = _listeners.values.where(
      (it) => it.phone != phone && !it.gone,
    );
    // Pushing one out would leave it to raise an alarm.
    return others.length >= mostListeners ? 'busy' : null;
  }

  Future<void> _host(
    SecureLink link,
    List<Map<String, dynamic>> iceServers,
    String? at,
  ) async {
    _Listener? listener;
    // Any phone with a key gets this far, so it may not just stay on the line.
    final waiting = Timer(_joinWithin, link.close);
    await for (final message in link.messages) {
      waiting.cancel();
      switch (message['type']) {
        case 'manage' when knows(link.peer) && onManage != null:
          return onManage!(link);
        case 'manage':
          await link.send({'type': 'refused', 'reason': 'not_paired'});
          return;
        case 'join':
          final refusal = _refusal(link.peer);
          if (refusal != null) {
            await _logStranger('listener_refused', {'reason': refusal});
            await link.send({'type': 'refused', 'reason': refusal});
            return;
          }
          final before = _listeners[link.peer];
          listener = _listeners[link.peer] = _Listener(
            link.peer,
            link,
            iceServers,
          );
          await before?.close();
          _sendTicketTo(listener);
          unawaited(_sendNetworkTo(listener));
          await _offer(listener);
          if (_listeners[link.peer] == listener) onHeardBy?.call(link.peer, at);
        case 'answer':
          await listener?.peer?.setRemoteDescription(
            RTCSessionDescription(message['sdp'] as String, 'answer'),
          );
        case 'ice':
          await listener?.peer?.addCandidate(_candidate(message));
      }
    }
  }

  void _sendTicketTo(_Listener listener) {
    // Somebody who only just used a code is not let in for good yet.
    if (ticketFor == null || !knows(listener.phone)) return;
    unawaited(
      listener.link
          .send({'type': 'outside', 'ticket': ticketFor!(listener.phone)})
          .catchError((_) {}),
    );
  }

  Future<void> _sendNetworkTo(_Listener listener) async {
    if (network == null || !knows(listener.phone)) return;
    try {
      final own = await network!();
      await listener.link.send({'type': 'network', 'network': own.text});
    } catch (error) {
      // They can still scan the code there.
      await host.log('own_network_error', {'error': '$error'});
    }
  }

  /// Tells every phone that is listening how to call from outside now. The
  /// others are told when they next connect at home.
  void sendTickets() => _listeners.values.forEach(_sendTicketTo);

  /// Hangs up on the phone with this key, whatever it was doing. It is the
  /// caller's part to see that [knows] says no when the phone calls again.
  Future<void> cutOff(String phone) async {
    if (newcomer?.key == phone) _invitation!.newcomer = null;
    heardAt.remove(phone);
    final listener = _listeners.remove(phone);
    // The sound first, then the rest.
    await Future.wait([
      ?listener?.close(),
      for (final line in _lines.where((it) => it.peer == phone).toList())
        line.close(),
    ]);
    await _wishesChanged();
    notifyListeners();
  }

  Future<void> _wishesChanged() async {
    await _directVideo();
    await _spotCryingIfWanted();
  }

  Future<void> _offer(_Listener listener) async {
    bool current() => _listeners[listener.phone] == listener;
    final link = listener.link;
    final peer = await createPeerConnection(_rtcConfig(listener.iceServers));
    listener.peer = peer;
    // Removed, or calling again, while the connection was being made.
    if (!current()) return peer.close();
    peer.onIceCandidate = (candidate) =>
        link.send(_candidateMessage(candidate));
    peer.onConnectionState = (state) {
      if (!current()) return;
      host.log('nursery_connection', {
        'state': state.name,
        'phone': listener.phone.substring(0, 6),
      });
      final connected =
          state == RTCPeerConnectionState.RTCPeerConnectionStateConnected;
      if (connected != listener.connected) {
        listener
          ..connected = connected
          ..since = clock.now();
      }
      unawaited(_wishesChanged());
      notifyListeners();
    };
    final channel = await peer.createDataChannel('beat', RTCDataChannelInit());
    listener.channel = channel;
    channel.onDataChannelState = (_) => _sendStateTo(listener);
    channel.onMessage = (message) {
      if (!current()) return;
      final request = jsonDecode(message.text) as Map<String, dynamic>;
      if (request['switchCamera'] == true) {
        unawaited(switchCamera());
        return;
      }
      if (request['light'] case final Map<String, dynamic> light) {
        unawaited(setLight(Light.fromJson(light, before: _light)));
        return;
      }
      if (request['nightBoost'] case final bool on) {
        unawaited(setNightBoost(on));
        return;
      }
      if (request['spotCrying'] case final bool on) listener.wantsCries = on;
      listener.wantsVideo = request['video'] == true;
      if (request['heard'] == true) {
        heardAt[listener.phone] = clock.now();
        notifyListeners();
      }
      unawaited(_wishesChanged());
    };
    for (final track in _media!.getTracks()) {
      final sender = await peer.addTrack(track, _media!);
      if (track.kind == 'video') listener.video = sender;
    }
    await _preferCodec(peer);
    await _directVideo();
    final offer = await peer.createOffer();
    // Sent first, because setting it starts producing network candidates and
    // the parent cannot use one before it has the offer.
    unawaited(link.send({'type': 'offer', 'sdp': offer.sdp}));
    await peer.setLocalDescription(offer);
  }

  /// Puts [_codec] first. The others stay behind it, for a parent phone that
  /// can't show it.
  Future<void> _preferCodec(RTCPeerConnection peer) async {
    try {
      final all = (await getRtpSenderCapabilities('video')).codecs ?? [];
      bool preferred(RTCRtpCodecCapability it) =>
          it.mimeType.toLowerCase() == _codec;
      if (!all.any(preferred)) return;
      for (final transceiver in await peer.getTransceivers()) {
        if (transceiver.sender.track?.kind != 'video') continue;
        await transceiver.setCodecPreferences([
          ...all.where(preferred),
          ...all.where((it) => !preferred(it)),
        ]);
      }
    } catch (error) {
      // WebRTC's own order works too.
      await host.log('nursery_codec_error', {'error': '$error'});
    }
  }

  /// What [listener]'s connection knows about the microphone. A connection in
  /// trouble must not hold up the heartbeat of the others.
  Future<double?> _measure(_Listener listener) async {
    try {
      final stats = await listener.peer?.getStats().timeout(
        const Duration(seconds: 2),
      );
      return listener.meter.read(
        _stat(stats ?? const [], 'media-source', kind: 'audio'),
      );
    } catch (_) {
      return null;
    }
  }

  /// Lets go of phones that left, but for the last.
  Future<void> _sweep() async {
    for (final listener in _listeners.values.toList()) {
      if (_listeners.length > 1 && listener.gone) {
        _listeners.remove(listener.phone);
        await listener.close();
      }
    }
  }

  Future<void> _beat() async {
    if (_beating) return;
    _beating = true;
    try {
      battery = await host.battery();
      // Before anything else, because listening matters more than light.
      if (_light.on && lightDanger(battery) != null) await setLight(_light);
      if (_boost && lightDanger(battery) == LightProblem.tooWarm) {
        _boostTooWarm = true;
        // Not waited for: it must never cost a heartbeat.
        unawaited(_setBoost(false).catchError((_) {}));
      }
      // They all measure the same microphone, but one that is only just
      // connecting has nothing to say yet.
      final levels = await Future.wait(_listeners.values.map(_measure));
      microphoneDb = levels.nonNulls.fold<double?>(
        null,
        (most, level) => most == null ? level : max(most, level),
      );
      final cryScore = await _cryScore();
      final beat = {
        'i': _beats++,
        't': DateTime.now().millisecondsSinceEpoch,
        'db': microphoneDb?.roundToDouble(),
        'camera': _camera.name,
        'light': _light.on,
        'cameraRunning': _camera != CameraChoice.off && cameraRunning,
        'allNight': ?allowedAllNight,
        'listening': connected.length,
        ...battery,
      };
      final crying = {
        if (cryScore != null) ...{
          'crying': cryScore >= cryScoreNeeded,
          'cryScore': (cryScore * 100).round() / 100,
        },
      };
      for (final listener in _listeners.values) {
        unawaited(
          listener
              .send({...beat, if (listener.wantsCries) ...crying})
              .catchError((Object error) {
                host.log('nursery_send_error', {'error': '$error'});
              }),
        );
      }
      await host.log('nursery_beat', {...beat, ...crying});
      notifyListeners();
      await _sweep();
    } catch (error) {
      await host.log('nursery_beat_error', {'error': '$error'});
    } finally {
      _beating = false;
    }
  }
}

/// The phone beside the parent: listens, judges beats, reconnects forever.
class ParentLink extends ChangeNotifier {
  ParentLink({
    required this.host,
    required this.key,
    required this.nurseryKey,
    required this.places,
    this.onReached,
    this.outside,
    this.onTicket,
    this.onNetwork,
    this.port = linkPort,
  });

  final Host host;

  /// This phone's own key.
  final NoiseKey key;

  /// Only the phone with this key is the nursery phone, wherever it is found.
  final String nurseryKey;

  /// Where to look for it, asked again for every connection.
  final Stream<String> Function() places;

  /// Told where the nursery phone was found, which may be [outsidePlace].
  final void Function(String place)? onReached;

  /// Calls through the family's server, when [places] says [outsidePlace].
  final Future<ServerLine> Function()? outside;

  /// Told how to call from outside home, or null when that has ended.
  final void Function(OutsideTicket? ticket)? onTicket;

  /// Told which network the nursery phone makes where there is no Wi-Fi.
  final void Function(OwnNetwork network)? onNetwork;
  final int port;

  final _meter = LevelMeter();
  HeartbeatJudge _judge = HeartbeatJudge();
  bool _running = false;
  bool _wantVideo = false;
  bool _spotCrying = false;
  bool _muted = false;
  RTCPeerConnection? _peer;
  int? _packets;
  int? _lostPackets;
  _Relaying? _relaying;
  RTCDataChannel? _channel;
  void Function()? _endSession;
  String? _refused;

  MediaStream? remote;
  DateTime? lastGood;
  Map<String, dynamic> nursery = const {};

  /// Null until the nursery phone has described itself.
  NurseryState? nurseryState;

  /// Null when all is well. The nursery phone itself says 'not_paired' when it
  /// does not know this phone any more, and 'busy' when it has no place left.
  String? problem = 'connecting';

  /// Share of the sound lost on the way since the heartbeat before, 0 to 1.
  double loss = 0;

  bool get wantVideo => _wantVideo;

  /// Silences the speaker and nothing else. Two phones side by side would howl.
  bool get muted => _muted;
  set muted(bool muted) {
    _muted = muted;
    for (final track
        in remote?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      track.enabled = !muted;
    }
  }

  Future<void> start() async {
    _running = true;
    await _initializeWebRtc();
    if (Platform.isIOS) {
      await Helper.setAppleAudioIOMode(AppleAudioIOMode.remoteOnly);
    }
    unawaited(_keepConnected());
  }

  Future<void> stop() async {
    _running = false;
    _endSession?.call();
  }

  /// Drops this connection, if any, and dials again.
  void reconnect() => _endSession?.call();

  /// Pictures shown so far on this connection. Null without one.
  Future<int?> framesDecoded() async {
    final stats = await _peer?.getStats() ?? const <StatsReport>[];
    final video = _stat(stats, 'inbound-rtp', kind: 'video');
    return (video?['framesDecoded'] as num?)?.toInt();
  }

  void setWantVideo(bool wanted) {
    _wantVideo = wanted;
    _sendWishes();
    notifyListeners();
  }

  /// Whether the nursery phone should say when it sounds like crying.
  bool get spotCrying => _spotCrying;
  set spotCrying(bool on) {
    _spotCrying = on;
    _sendWishes();
  }

  /// Asks the nursery phone for its other camera.
  void switchCamera() => _send({'switchCamera': true});

  void setLight(Light light) => _send({'light': light.toJson()});

  void setNightBoost(bool on) => _send({'nightBoost': on});

  void _sendWishes() => _send(_wishes);

  Map<String, dynamic> get _wishes => {
    'video': _wantVideo,
    'spotCrying': _spotCrying,
  };

  void _send(Map<String, dynamic> request) {
    final channel = _channel;
    if (channel?.state == RTCDataChannelState.RTCDataChannelOpen) {
      channel!.send(RTCDataChannelMessage(jsonEncode(request)));
    }
  }

  Future<void> _keepConnected() async {
    while (_running) {
      try {
        await _session();
      } catch (error) {
        await host.log('parent_link_error', {'error': '$error'});
      }
      if (!_running) return;
      problem = _refused ?? 'no_contact';
      remote = null;
      notifyListeners();
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  /// One connection, from dialling until heartbeats stop.
  Future<void> _session() async {
    final ended = Completer<void>();
    void end() {
      if (!ended.isCompleted) ended.complete();
    }

    _endSession = end;
    _judge = HeartbeatJudge();
    ServerLine? server;
    final (place, link) = await callNursery(places(), (place) async {
      if (place != outsidePlace) {
        return SecureLink.call(
          place,
          key: key,
          nurseryKey: nurseryKey,
          port: port,
        );
      }
      final line = server = await outside!();
      return SecureLink.callOver(line, key: key, nurseryKey: nurseryKey);
    });
    if (place != outsidePlace) server = null;
    onReached?.call(place);
    _refused = null;
    final peer = await createPeerConnection(
      _rtcConfig(server?.iceServers ?? const []),
    );
    _peer = peer;
    final relaying = _relaying = _Relaying(host, server);
    _packets = _lostPackets = null;
    var staleness = Timer(_connectWithin, end);
    try {
      peer.onConnectionState = (state) =>
          host.log('parent_connection', {'state': state.name});
      peer.onTrack = (event) {
        if (event.streams.isNotEmpty) remote = event.streams.first;
        if (event.track.kind == 'audio') event.track.enabled = !_muted;
        notifyListeners();
      };
      peer.onDataChannel = (channel) {
        _channel = channel;
        channel.onDataChannelState = (_) => _sendWishes();
        _sendWishes();
        channel.onMessage = (message) {
          final received = jsonDecode(message.text) as Map<String, dynamic>;
          if (received['state'] case final Map<String, dynamic> state) {
            nurseryState = NurseryState.fromJson(state);
            notifyListeners();
            return;
          }
          staleness.cancel();
          staleness = Timer(_staleAfter, end);
          unawaited(
            _onBeat(peer, received).catchError((Object error) {
              host.log('parent_beat_error', {'error': '$error'});
            }),
          );
        };
      };
      unawaited(
        _setUp(link, peer, end, steady: server != null).catchError((
          Object error,
        ) {
          host.log('parent_setup_error', {'error': '$error'});
          end();
        }),
      );
      await ended.future;
    } finally {
      staleness.cancel();
      relaying.report();
      _relaying = null;
      _channel = null;
      _peer = null;
      await link.close();
      await peer.close();
    }
  }

  Future<void> _setUp(
    SecureLink link,
    RTCPeerConnection peer,
    void Function() end, {
    required bool steady,
  }) async {
    peer.onIceCandidate = (candidate) =>
        link.send(_candidateMessage(candidate));
    unawaited(link.send({'type': 'join'}));
    await for (final message in link.messages) {
      switch (message['type']) {
        case 'refused':
          _refused = '${message['reason']}';
          return end();
        case 'outside':
          onTicket?.call(OutsideTicket.fromJson(message['ticket']));
        case 'network':
          final network = OwnNetwork.parse(message['network']);
          if (network != null) onNetwork?.call(network);
        case 'offer':
          await peer.setRemoteDescription(
            RTCSessionDescription(message['sdp'] as String, 'offer'),
          );
          final answer = await peer.createAnswer();
          final sdp = steady ? steadySound(answer.sdp!) : answer.sdp;
          unawaited(link.send({'type': 'answer', 'sdp': sdp}));
          await peer.setLocalDescription(answer);
        case 'ice':
          await peer.addCandidate(_candidate(message));
      }
    }
    // The media path does not need this link once it is up, so losing it is
    // not a reason to stop listening. Heartbeats decide that.
  }

  void _measureLoss(Map<dynamic, dynamic>? audio) {
    final packets = (audio?['packetsReceived'] as num?)?.toInt();
    final lost = (audio?['packetsLost'] as num?)?.toInt();
    final packetsBefore = _packets, lostBefore = _lostPackets;
    _packets = packets;
    _lostPackets = lost;
    if (packets == null || lost == null) return;
    if (packetsBefore == null || lostBefore == null) return;
    final newlyLost = max(0, lost - lostBefore);
    final all = newlyLost + packets - packetsBefore;
    loss = all <= 0 ? 1 : newlyLost / all;
  }

  Future<void> _onBeat(
    RTCPeerConnection peer,
    Map<String, dynamic> beat,
  ) async {
    final stats = await peer.getStats();
    final audio = _stat(stats, 'inbound-rtp', kind: 'audio');
    final heardDb = _meter.read(audio);
    problem = _judge.problem(
      microphoneDb: (beat['db'] as num?)?.toDouble(),
      packets: (audio?['packetsReceived'] as num?)?.toInt(),
    );
    nursery = beat;
    _measureLoss(audio);
    _relaying?.measure(_routeOf(stats));
    // The nursery phone may only say it is heard while that is true. An older
    // one takes any message as an answer about video, so that goes along.
    _send({'heard': problem == null, ..._wishes});
    // An unhealthy beat is not a beat: the alarm clocks keep running.
    if (problem == null) {
      lastGood = DateTime.now();
      await host.beat();
    }
    await host.log('beat', {
      'i': beat['i'],
      'ok': problem == null,
      'problem': ?problem,
      'sent': beat['t'],
      'nurseryDb': beat['db'],
      'crying': ?beat['crying'],
      'heardDb': heardDb?.roundToDouble(),
      'lost': audio?['packetsLost'],
    });
    notifyListeners();
  }
}

/// Tells the server how much its relay carried for one connection, so that it
/// can stop at the family's limit. The relay itself can't be asked.
class _Relaying {
  _Relaying(this._host, this._server);

  final Host _host;

  /// Null on a connection that was made at home.
  final ServerLine? _server;
  bool? _relayed;
  int _bytes = 0;
  int _reported = 0;
  int _measured = 0;

  void measure(({bool relayed, int bytes})? route) {
    if (route == null) return;
    if (route.relayed != _relayed) {
      _relayed = route.relayed;
      _host.log('parent_route', {
        'server': _server != null,
        'relayed': route.relayed,
      });
    }
    if (route.relayed) _bytes = max(_bytes, route.bytes);
    if (_measured++ % _reportEvery == _reportEvery - 1) report();
  }

  void report() {
    if (_bytes == _reported) return;
    _server?.reportRelayed(_bytes - _reported);
    _reported = _bytes;
  }
}

Map<String, dynamic> _candidateMessage(RTCIceCandidate candidate) => {
  'type': 'ice',
  'candidate': candidate.candidate,
  'mid': candidate.sdpMid,
  'line': candidate.sdpMLineIndex,
};

RTCIceCandidate _candidate(Map<String, dynamic> message) => RTCIceCandidate(
  message['candidate'] as String?,
  message['mid'] as String?,
  message['line'] as int?,
);
