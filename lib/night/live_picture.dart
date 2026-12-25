import 'package:flutter/widgets.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../link.dart';

/// The nursery camera, filling the space it is given.
class LivePicture extends StatefulWidget {
  const LivePicture(this.link, {super.key});

  final ParentLink link;

  @override
  State<LivePicture> createState() => _LivePictureState();
}

class _LivePictureState extends State<LivePicture> {
  final _renderer = RTCVideoRenderer();
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    await _renderer.initialize();
    if (!mounted) return;
    _ready = true;
    widget.link.addListener(_show);
    _show();
  }

  void _show() {
    if (_renderer.srcObject == widget.link.remote) return;
    setState(() => _renderer.srcObject = widget.link.remote);
  }

  @override
  void dispose() {
    widget.link.removeListener(_show);
    if (_ready) _renderer.srcObject = null;
    _renderer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ready
      ? RTCVideoView(
          _renderer,
          objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
        )
      : const SizedBox.expand();
}
