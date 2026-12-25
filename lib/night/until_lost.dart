import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../parent/parent_status.dart';
import '../ui/listening_state.dart';

/// A page that covers the night for a moment, and gets out of the way when
/// nobody is listening any more. Nothing may hide that.
class UntilLost extends StatefulWidget {
  const UntilLost({super.key, required this.status, required this.child});

  final ValueListenable<ParentStatus> status;
  final Widget child;

  @override
  State<UntilLost> createState() => _UntilLostState();
}

class _UntilLostState extends State<UntilLost> {
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    // By the clock, so that a status that stopped changing counts as well.
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => _look());
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  void _look() {
    final status = widget.status.value;
    final now = status.olderBy(clock.now().difference(status.at));
    if (now.state != ListeningState.notListening) return;
    _clock.cancel();
    // With everything on top of this page, such as a code or a question.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
