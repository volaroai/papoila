import 'package:flutter/widgets.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:night_test/host.dart';

/// Starts the crying label on a live sound link inside this one phone, so that
/// a release build loads and runs the model. Run by tool/android_cry_drill.sh.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final host = NativeHost();
  final sound = await navigator.mediaDevices.getUserMedia({'audio': true});
  final track = sound.getAudioTracks().single;
  // Sound only reaches the model while a link carries it.
  final from = await createPeerConnection({});
  final to = await createPeerConnection({});
  from.onIceCandidate = to.addCandidate;
  to.onIceCandidate = from.addCandidate;
  await from.addTrack(track, sound);
  final offer = await from.createOffer();
  await from.setLocalDescription(offer);
  await to.setRemoteDescription(offer);
  final answer = await to.createAnswer();
  await to.setLocalDescription(answer);
  await from.setRemoteDescription(answer);

  await host.spotCrying(track.id);
  while (true) {
    await Future<void>.delayed(const Duration(seconds: 5));
    await host.log('cry_beat', {'score': await host.cryScore()});
  }
}
