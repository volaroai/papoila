import 'package:shared_preferences/shared_preferences.dart';

import '../light.dart';

/// Choices and small facts. What must stay secret is in `PairedPhones`.
class Settings {
  final _store = SharedPreferencesAsync();

  /// True once. What an earlier version kept is of no use any more.
  Future<bool> isNewInstallation() async {
    if (await _store.getBool('installed') ?? false) return false;
    for (final old in const ['role', 'code', 'address']) {
      await _store.remove(old);
    }
    await _store.setBool('installed', true);
    return true;
  }

  /// Whether the tour was finished or skipped on this phone.
  Future<bool> tourSeen() async => await _store.getBool('tourSeen') ?? false;

  Future<void> saveTourSeen() => _store.setBool('tourSeen', true);

  /// Where the nursery phone was the last time.
  Future<String?> nurseryAddress() => _store.getString('nurseryAddress');

  Future<void> saveNurseryAddress(String address) =>
      _store.setString('nurseryAddress', address);

  /// Whether the phones last did without a Wi-Fi, on the nursery phone's own
  /// network.
  Future<bool> withoutWifi() async =>
      await _store.getBool('withoutWifi') ?? false;

  Future<void> saveWithoutWifi(bool on) => _store.setBool('withoutWifi', on);

  /// When the phone with this key last connected to this one.
  Future<DateTime?> seenAt(String key) async {
    final at = await _store.getInt('seen.$key');
    return at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
  }

  Future<void> saveSeenAt(String key, DateTime at) =>
      _store.setInt('seen.$key', at.millisecondsSinceEpoch);

  Future<void> forgetSeen(String key) => _store.remove('seen.$key');

  /// The rear camera has the better sensor for a dark room.
  Future<CameraChoice> camera() async =>
      await _store.getString('camera') == CameraChoice.front.name
      ? CameraChoice.front
      : CameraChoice.rear;

  Future<void> saveCamera(CameraChoice camera) =>
      _store.setString('camera', camera.name);

  /// Whether a dark picture is brightened. Off until a parent asks for it.
  Future<bool> nightBoost() async =>
      await _store.getBool('nightBoost') ?? false;

  Future<void> saveNightBoost(bool on) => _store.setBool('nightBoost', on);

  /// Whether the parent wants to know when it sounds like crying.
  Future<bool> spotCrying() async => await _store.getBool('spotCrying') ?? true;

  Future<void> saveSpotCrying(bool on) => _store.setBool('spotCrying', on);

  /// When the parent last heard the test alarm and called it loud enough.
  Future<DateTime?> alarmHeardAt() async {
    final at = await _store.getInt('alarmHeardAt');
    return at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
  }

  Future<void> saveAlarmHeardAt(DateTime at) =>
      _store.setInt('alarmHeardAt', at.millisecondsSinceEpoch);

  /// Whether to look for new versions. Null until someone answers.
  Future<bool?> wantsNewVersions() => _store.getBool('wantsNewVersions');

  Future<void> saveWantsNewVersions(bool wanted) =>
      _store.setBool('wantsNewVersions', wanted);

  Future<DateTime?> lookedForVersionAt() async {
    final at = await _store.getInt('lookedForVersionAt');
    return at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
  }

  Future<void> saveLookedForVersionAt(DateTime at) =>
      _store.setInt('lookedForVersionAt', at.millisecondsSinceEpoch);

  /// The newest version seen, which may be the one installed by now.
  Future<String?> newestVersion() => _store.getString('newestVersion');

  Future<void> saveNewestVersion(String version) =>
      _store.setString('newestVersion', version);
}
