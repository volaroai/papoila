import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../trouble.dart';
import '../ui/buttons.dart';
import '../ui/theme.dart';
import 'model.dart';
import 'services.dart';
import 'strings.dart';
import 'trouble_view.dart';
import 'widgets.dart';

/// Shows a pairing code and waits for another phone to scan it.
class CodeScreen extends StatefulWidget {
  const CodeScreen({
    super.key,
    required this.services,
    required this.forNursery,
    required this.onDone,
  });

  final CodeDesk services;

  /// False when a parent phone lets in another one.
  final bool forNursery;
  final VoidCallback onDone;

  @override
  State<CodeScreen> createState() => _CodeScreenState();
}

class _CodeScreenState extends State<CodeScreen> {
  PairingCode? _code;
  PairedPhone? _paired;
  Trouble? _trouble;
  bool _done = false;
  bool _making = false;
  Timer? _expiry;
  Timer? _wifiWatch;

  /// Where the code on screen says this phone is.
  String? _madeAt;
  StreamSubscription<PairedPhone>? _waiting;

  @override
  void initState() {
    super.initState();
    _newCode();
    // The code names this phone's place on the Wi-Fi. A code that a parent
    // phone shows names the nursery phone's, which that one looks after.
    if (widget.forNursery) {
      _wifiWatch = Timer.periodic(
        const Duration(seconds: 2),
        (_) => unawaited(_checkWifi()),
      );
    }
  }

  /// Makes a new code when this phone joins a Wi-Fi or changes to another one,
  /// and takes the old one away when it leaves.
  Future<void> _checkWifi() async {
    final String? now;
    try {
      now = await widget.services.wifiAddress();
    } catch (_) {
      return;
    }
    if (!mounted || _making || _paired != null || now == _madeAt) return;
    if (now == null) {
      _madeAt = null;
      _onFailed(Trouble.noWifi);
    } else {
      await _newCode();
    }
  }

  /// Goes on without a Wi-Fi. The code that follows takes the other phone along.
  Future<void> _useOwnNetwork() async {
    if (_making) return;
    _making = true;
    _expiry?.cancel();
    unawaited(_waiting?.cancel());
    setState(() {
      _code = null;
      _trouble = null;
    });
    Object? failure;
    try {
      await widget.services.ownNetwork!.make();
    } catch (error) {
      failure = error;
    } finally {
      _making = false;
    }
    if (!mounted) {
      // Left while the system was asking, so nobody else would end it.
      unawaited(widget.services.cancelPairing().catchError((_) {}));
    } else if (failure == null) {
      await _newCode();
    } else {
      _onFailed(troubleOf(failure));
    }
  }

  /// Offered on the nursery phone only, because that is the one with a charger.
  OwnNetworkDesk? get _ownNetwork =>
      widget.forNursery ? widget.services.ownNetwork : null;

  @override
  void dispose() {
    _wifiWatch?.cancel();
    _expiry?.cancel();
    _waiting?.cancel();
    if (!_done) {
      unawaited(widget.services.cancelPairing().catchError((_) {}));
    }
    super.dispose();
  }

  Future<void> _newCode() async {
    if (_making) return;
    _making = true;
    _expiry?.cancel();
    unawaited(_waiting?.cancel());
    setState(() {
      _code = null;
      _trouble = null;
    });
    try {
      _madeAt = await widget.services.wifiAddress();
      if (!mounted) return;
      final code = await widget.services.createPairingCode();
      if (!mounted) {
        // Left before it was ready, so the cancelling in dispose came too early.
        unawaited(widget.services.cancelPairing().catchError((_) {}));
        return;
      }
      setState(() => _code = code);
      if (code.expiresAt case final expiresAt?) {
        _expiry = Timer(expiresAt.difference(DateTime.now()), _newCode);
      }
      _waiting = widget.services
          .watchPairing(code)
          .listen(
            _onPaired,
            onError: (Object error) => _onFailed(troubleOf(error)),
          );
    } catch (error) {
      _onFailed(troubleOf(error));
    } finally {
      _making = false;
    }
  }

  void _onPaired(PairedPhone phone) {
    // One scan uses the code up.
    _expiry?.cancel();
    _waiting?.cancel();
    if (mounted) setState(() => _paired = phone);
  }

  void _onFailed(Trouble trouble) {
    _expiry?.cancel();
    unawaited(_waiting?.cancel());
    // So that any Wi-Fi counts as a new one.
    if (trouble == Trouble.noWifi) _madeAt = null;
    if (!mounted) return;
    setState(() {
      _code = null;
      _trouble = trouble;
    });
  }

  @override
  Widget build(BuildContext context) => switch (_trouble) {
    final trouble? when _paired == null => TroubleView(
      desk: widget.services,
      trouble: trouble,
      role: widget.forNursery ? PhoneRole.nursery : PhoneRole.parent,
      forCode: true,
      onRetry: _newCode,
      onOwnNetwork: _ownNetwork == null ? null : _useOwnNetwork,
    ),
    _ => _page(),
  };

  Widget _page() => SetupPage(
    sample: widget.services.isSample,
    children: switch ((_paired, _code)) {
      (final phone?, _) => [
        SetupTitle(context.strings.codeScannedTitle(phone)),
        Text(
          context.strings.codeScannedDetail(phone),
          style: dayTheme.textTheme.titleMedium,
        ),
        const Spacer(),
        AppButton(
          label: widget.forNursery
              ? context.strings.setupStartListening
              : context.strings.setupDone,
          onPressed: () {
            _done = true;
            widget.onDone();
          },
          look: ButtonLook.main,
          height: 72,
        ),
      ],
      (null, final code) => [
        SetupTitle(context.strings.codeTitle(forNursery: widget.forNursery)),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 330),
            child: AspectRatio(
              aspectRatio: 1,
              child: code == null ? const _NoCode() : PairingQr(code.payload),
            ),
          ),
        ),
        if (code != null)
          Text(
            widget.forNursery
                ? context.strings.setupCodeHowTo
                : context.strings.setupCodeHowToOtherPhone,
            style: dayTheme.textTheme.titleMedium,
          ),
        if (code != null && code.typed.isNotEmpty) ...[
          Text(context.strings.setupCodeTyped),
          SelectableText(
            code.typed.join('\n'),
            style: dayTheme.textTheme.titleMedium,
          ),
        ],
        if (code != null && (_ownNetwork?.inUse ?? false))
          Text(context.strings.withoutWifiRange),
        const Spacer(),
        // For a Wi-Fi that keeps its guests apart, as in hotels.
        if (_ownNetwork case final desk? when code != null && !desk.inUse) ...[
          NetworkQuestionText(desk: desk),
          AppButton(
            label: context.strings.withoutWifi,
            icon: Icons.wifi_tethering_rounded,
            look: ButtonLook.outlined,
            onPressed: _useOwnNetwork,
          ),
        ],
        if (code != null)
          SoftCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                const Icon(Icons.smartphone_rounded, color: AppColors.dayInk),
                Expanded(child: Text(context.strings.codeNote(code.trust))),
              ],
            ),
          ),
      ],
    },
  );
}

class _NoCode extends StatelessWidget {
  const _NoCode();

  @override
  Widget build(BuildContext context) => Container(
    alignment: Alignment.center,
    padding: const EdgeInsets.all(28),
    decoration: BoxDecoration(
      color: AppColors.dayCard,
      borderRadius: BorderRadius.circular(28),
    ),
    child: Text(
      context.strings.setupCodeLoading,
      textAlign: TextAlign.center,
      style: dayTheme.textTheme.titleMedium,
    ),
  );
}

class PairingQr extends StatelessWidget {
  const PairingQr(this.payload, {super.key});

  final String payload;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: context.strings.setupCodeLabel,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: CustomPaint(painter: _QrPainter(payload), size: Size.infinite),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.payload)
    : _image = QrImage(
        QrCode(
          payload: QrPayload.fromString(payload),
          errorCorrectLevel: QrErrorCorrectLevel.medium,
        ),
      );

  final String payload;
  final QrImage _image;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    // Scanners need four empty squares on every side.
    final square = size.width / (_image.moduleCount + 8);
    final ink = Paint()
      ..color = AppColors.dayInk
      ..isAntiAlias = false;
    for (var row = 0; row < _image.moduleCount; row++) {
      for (var column = 0; column < _image.moduleCount; column++) {
        if (!_image.isDark(row, column)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (column + 4) * square,
            (row + 4) * square,
            square,
            square,
          ),
          ink,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) => oldDelegate.payload != payload;
}
