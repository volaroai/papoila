import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ui/buttons.dart';
import '../ui/theme.dart';
import 'code_screen.dart';
import 'model.dart';
import 'services.dart';
import 'strings.dart';
import 'trouble_view.dart';
import 'type_screen.dart';
import 'widgets.dart';

/// Builds the live camera picture behind the scan screen. It reports the text
/// of any code it sees, or that this app may not use the camera.
typedef ViewfinderBuilder = Widget Function(
  BuildContext context, {
  required ValueChanged<String> onCode,
  required VoidCallback onRefused,
});

class ScanScreen extends StatefulWidget {
  const ScanScreen({
    super.key,
    required this.services,
    required this.viewfinder,
    required this.onDone,
    this.sampleCode,
  });

  final SetupServices services;
  final ViewfinderBuilder viewfinder;
  final VoidCallback onDone;

  /// Before the system puts its question over this screen.
  static const readingTime = Duration(seconds: 2);

  /// Offers a button that pretends the camera read this.
  final String? sampleCode;

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  late final AppLifecycleListener _lifecycle;
  bool _checking = false;
  bool _typing = false;
  bool _refused = false;
  int _cameraTries = 0;
  ScanOutcome? _outcome;
  String? _lastText;
  bool _noWifi = false;

  /// The network that the system is about to ask about.
  String? _joining;
  Timer? _wifiWatch;
  final _sinceLast = Stopwatch();

  @override
  void initState() {
    super.initState();
    // Said before anybody has pointed a camera at anything.
    unawaited(_checkWifi());
    _wifiWatch = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_checkWifi()),
    );
    // Back from the settings, where the camera may have been allowed.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_refused) {
          setState(() {
            _refused = false;
            _cameraTries++;
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _wifiWatch?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _checkWifi() async {
    final bool gone;
    try {
      gone = await widget.services.wifiAddress() == null;
    } catch (_) {
      return;
    }
    if (!mounted || gone == _noWifi) return;
    setState(() {
      _noWifi = gone;
      // What was wrong before may be right on another Wi-Fi. Joining the
      // nursery phone's own network is part of an answer that is on its way.
      if (_checking) return;
      if (_outcome is ScanRejected) _outcome = null;
      _lastText = null;
    });
  }

  Future<void> _onCode(String text) async {
    if (_typing || _checking || _outcome is ScanPaired) return;
    // The camera sees the same code many times a second.
    if (text == _lastText && _sinceLast.elapsed < const Duration(seconds: 3)) {
      return;
    }
    _lastText = text;
    final network = widget.services.networkIn(text);
    // Without a Wi-Fi, only a code that brings one along can work.
    if (_noWifi && network == null) return;
    setState(() => _joining = network);
    await _redeem(() async {
      if (network != null) await Future<void>.delayed(ScanScreen.readingTime);
      return widget.services.redeemCode(text);
    });
    if (mounted) setState(() => _joining = null);
  }

  Future<void> _type() async {
    _typing = true;
    final typed = await Navigator.of(context).push(
      MaterialPageRoute<(String, String)>(builder: (_) => const TypeScreen()),
    );
    _typing = false;
    if (!mounted || typed == null || _checking) return;
    await _redeem(() => widget.services.redeemTyped!(typed.$1, typed.$2));
  }

  Future<void> _redeem(Future<ScanOutcome> Function() ask) async {
    setState(() {
      _checking = true;
      _outcome = null;
    });
    ScanOutcome outcome;
    try {
      outcome = await ask();
    } catch (_) {
      outcome = const ScanRejected(ScanRejection.unreachable);
    }
    _sinceLast
      ..reset()
      ..start();
    if (!mounted) return;
    setState(() {
      _checking = false;
      _outcome = outcome;
    });
  }

  @override
  Widget build(BuildContext context) => SetupPage(
    sample: widget.services.isSample,
    theme: nightTheme,
    behind: KeyedSubtree(
      key: ValueKey(_cameraTries),
      child: widget.viewfinder(
        context,
        onCode: _onCode,
        onRefused: () => setState(() => _refused = true),
      ),
    ),
    children: [
      SetupTitle(context.strings.setupScanTitle),
      const Expanded(child: Center(child: _Corners())),
      Semantics(liveRegion: true, child: _result()),
      if (widget.services.redeemTyped != null &&
          !_checking &&
          !_noWifi &&
          _outcome is! ScanPaired)
        AppButton(
          label: context.strings.setupScanType,
          look: ButtonLook.bright,
          onPressed: _type,
        ),
    ],
  );

  Widget _result() {
    if (_joining case final name? when _checking) {
      return _ResultCard(
        icon: Icons.wifi_tethering_rounded,
        title: context.strings.withoutWifiSayYes,
        detail: context.strings.withoutWifiSayYesHelp(name),
      );
    }
    // What came of a scan matters more than what was said before it.
    if (_noWifi && _outcome == null) {
      final without = widget.services.ownNetwork != null;
      return _withButton(
        _ResultCard(
          icon: Icons.wifi_off_rounded,
          title: context.strings.troubleNoWifiTitle,
          detail:
              '${context.strings.setupScanNoWifiHelp}\n\n'
              '${context.strings.troubleHotspotTitle} '
              '${without ? context.strings.withoutWifiScan : context.strings.troubleHotspotParent}',
        ),
        WifiButton(desk: widget.services, look: ButtonLook.bright),
      );
    }
    if (_refused) {
      return _withButton(
        _ResultCard(
          icon: Icons.no_photography_rounded,
          title: context.strings.setupScanCameraNeeded,
          detail: context.strings.setupScanCameraHelp,
        ),
        AppButton(
          label: context.strings.setupPermissionAllowCamera,
          look: ButtonLook.bright,
          height: 72,
          onPressed: () => orSaySo(
            context,
            () => widget.services.requestPermission(
              PhonePermission.camera,
              refused: true,
            ),
          ),
        ),
      );
    }
    if (_checking) return _ResultCard(title: context.strings.setupScanChecking);
    final sampleCode = widget.sampleCode;
    return switch (_outcome) {
      ScanPaired(:final phone) => _ResultCard(
        icon: phone.trust == PairingTrust.verified
            ? Icons.check_rounded
            : Icons.arrow_forward_rounded,
        title: context.strings.scanPairedTitle(phone),
        detail: context.strings.scanPairedDetail(phone.trust),
        onTap: widget.onDone,
      ),
      ScanRejected(:final reason) => _withButton(
        _ResultCard(
          icon: Icons.priority_high_rounded,
          title: context.strings.scanRejected(reason),
          detail: context.strings.scanRejectedHelp(reason),
        ),
        reason == ScanRejection.otherNetwork ||
                reason == ScanRejection.noWifi ||
                reason == ScanRejection.wifiOff
            ? WifiButton(desk: widget.services, look: ButtonLook.bright)
            : null,
      ),
      null when sampleCode != null => AppButton(
        label: context.strings.setupScanSample,
        onPressed: () => _onCode(sampleCode),
        look: ButtonLook.bright,
        height: 72,
      ),
      null => const SizedBox.shrink(),
    };
  }

  Widget _withButton(Widget card, Widget? button) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [card, ?button],
  );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.title, this.detail, this.icon, this.onTap});

  final String title;
  final String? detail;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    child: Material(
      color: Colors.black,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            spacing: 16,
            children: [
              if (icon != null)
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.listening,
                  foregroundColor: AppColors.dayInk,
                  child: Icon(icon, size: 28),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: nightTheme.textTheme.titleLarge!.copyWith(
                        color: AppColors.nightText,
                      ),
                    ),
                    if (detail case final detail?)
                      Text(
                        detail,
                        style: nightTheme.textTheme.bodyMedium!.copyWith(
                          color: AppColors.nightMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Four white corners that say where the code should go.
class _Corners extends StatelessWidget {
  const _Corners();

  @override
  Widget build(BuildContext context) => const SizedBox.square(
    dimension: 260,
    child: CustomPaint(painter: _CornersPainter()),
  );
}

class _CornersPainter extends CustomPainter {
  const _CornersPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const arm = 46.0, radius = Radius.circular(20);
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(0, arm)
      ..lineTo(0, 20)
      ..arcToPoint(const Offset(20, 0), radius: radius)
      ..lineTo(arm, 0)
      ..moveTo(w - arm, 0)
      ..lineTo(w - 20, 0)
      ..arcToPoint(Offset(w, 20), radius: radius)
      ..lineTo(w, arm)
      ..moveTo(w, h - arm)
      ..lineTo(w, h - 20)
      ..arcToPoint(Offset(w - 20, h), radius: radius)
      ..lineTo(w - arm, h)
      ..moveTo(arm, h)
      ..lineTo(20, h)
      ..arcToPoint(Offset(0, h - 20), radius: radius)
      ..lineTo(0, h - arm);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_CornersPainter oldDelegate) => false;
}

/// A drawing of the nursery phone, where the camera picture will go.
Widget sampleViewfinder(
  BuildContext context, {
  required ValueChanged<String> onCode,
  required VoidCallback onRefused,
}) => ColoredBox(
  color: const Color(0xFF5B2F33),
  child: Align(
    alignment: const Alignment(0, .3),
    child: Transform.rotate(
      angle: -.07,
      child: Container(
        width: 240,
        height: 400,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.day,
          borderRadius: BorderRadius.circular(34),
          border: Border.all(color: const Color(0xFF12070A), width: 10),
        ),
        child: const SizedBox.square(
          dimension: 180,
          child: ExcludeSemantics(child: PairingQr('SAMPLE')),
        ),
      ),
    ),
  ),
);
