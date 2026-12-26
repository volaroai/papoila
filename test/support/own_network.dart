import 'dart:ui';

import 'package:papoila/host.dart';
import 'package:papoila/setup/services.dart';
import 'package:papoila/trouble.dart';

/// The nursery phone's own network, as the screens see it.
class FakeOwnNetwork implements OwnNetworkDesk {
  FakeOwnNetwork({this.canJoin = false, this.onMade});

  final VoidCallback? onMade;
  Trouble? trouble;
  int made = 0;
  int joined = 0;

  @override
  final bool canJoin;
  @override
  bool inUse = false;
  @override
  String? get name => 'DIRECT-ab-Papoila';
  @override
  Future<NetworkQuestion?> question() async => NetworkQuestion.location;

  @override
  Future<void> make() async {
    made++;
    if (trouble case final trouble?) throw TroubleException(trouble);
    inUse = true;
    onMade?.call();
  }

  @override
  Future<void> join() async {
    joined++;
    if (trouble case final trouble?) throw TroubleException(trouble);
    inUse = true;
  }
}
