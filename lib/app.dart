import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'host.dart';
import 'l10n/app_text.dart';
import 'language.dart';
import 'night/live_picture.dart';
import 'night/real_setup.dart';
import 'night/room_card.dart';
import 'night/settings.dart';
import 'night/until_lost.dart';
import 'night/viewfinder.dart';
import 'new_version.dart';
import 'nursery/nursery_screen.dart';
import 'parent/morning_screen.dart';
import 'parent/night_summary.dart';
import 'parent/parent_screen.dart';
import 'pairing/paired_phones.dart';
import 'report.dart';
import 'setup/flow.dart';
import 'setup/model.dart';
import 'setup/permissions_screen.dart';
import 'setup/services.dart';
import 'setup/trouble_view.dart';
import 'tools/test_plan.dart';
import 'tools/test_tools.dart';
import 'tour/tour_screen.dart';
import 'trouble.dart';
import 'ui/theme.dart';

class NightApp extends StatefulWidget {
  const NightApp({
    super.key,
    required this.host,
    required this.language,
    this.askNewest = isDirectDownload ? askGitHub : null,
  });

  final Host host;
  final Language language;

  /// Null in a copy that a store updates, which then never asks.
  final AskNewest? askNewest;

  @override
  State<NightApp> createState() => _NightAppState();
}

/// Joins the screens to the real night: which one comes next, and what starts
/// and stops on the way.
class _NightAppState extends State<NightApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _settings = Settings();
  final _plan = ValueNotifier(const TestPlan());
  final _phones = PairedPhones();
  late final _setup = RealSetupServices(
    host: widget.host,
    settings: _settings,
    phones: _phones,
  );
  late final _newVersions = switch (widget.askNewest) {
    final askNewest? => NewVersions(
      host: widget.host,
      settings: _settings,
      askNewest: askNewest,
    ),
    null => null,
  };
  DateTime? _alarmHeardAt;
  bool _tourSeen = true;
  bool _loaded = false;
  bool _busy = false;

  Host get _host => widget.host;
  NavigatorState get _go => _navigator.currentState!;

  @override
  void initState() {
    super.initState();
    _phones.addListener(_phonesChanged);
    unawaited(_load());
  }

  @override
  void dispose() {
    _phones.removeListener(_phonesChanged);
    _newVersions?.dispose();
    super.dispose();
  }

  /// The first screen depends on whether this phone is paired.
  void _phonesChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    try {
      final isNew = await _settings.isNewInstallation();
      _alarmHeardAt = await _settings.alarmHeardAt();
      _tourSeen = await _settings.tourSeen();
      await _phones.load(newInstallation: isNew);
      await _newVersions?.load();
    } catch (error) {
      await _host.log('settings_error', {'error': '$error'});
    }
    if (mounted) setState(() => _loaded = true);
  }

  Route<void> _page(Widget screen) =>
      MaterialPageRoute<void>(builder: (_) => screen);

  /// Runs one step at a time towards a night as [role], and says what is wrong
  /// when it fails.
  Future<void> _attempt(PhoneRole role, Future<void> Function() step) async {
    if (_busy) return;
    _busy = true;
    try {
      await step();
    } catch (error, stack) {
      await _host.log('step_error', {'error': '$error', 'stack': '$stack'});
      final context = _navigator.currentContext;
      if (context == null || !context.mounted) return;
      if (!_setup.started) return _showTrouble(role, troubleOf(error), step);
      // Only ending it can fail during a night. A page of its own could cover
      // the yellow screen.
      _messenger.currentState?.showSnackBar(
        SnackBar(content: Text(AppText.of(context).setupStopFailed)),
      );
    } finally {
      _busy = false;
    }
  }

  void _showTrouble(
    PhoneRole role,
    Trouble trouble,
    Future<void> Function() step,
  ) => unawaited(
    _go.push(
      _page(
        TroubleView(
          desk: _setup,
          trouble: trouble,
          role: role,
          onRetry: () {
            _go.pop();
            unawaited(_attempt(role, step));
          },
          onOwnNetwork: role == PhoneRole.nursery && _setup.ownNetwork != null
              ? () {
                  _go.pop();
                  unawaited(
                    _attempt(role, () async {
                      await _setup.keeper.make();
                      await step();
                    }),
                  );
                }
              : null,
        ),
      ),
    ),
  );

  Widget _first() => switch (_phones.role) {
    null when !_tourSeen => TourScreen(
      firstTime: true,
      onDone: () {
        setState(() => _tourSeen = true);
        unawaited(_settings.saveTourSeen());
      },
    ),
    null => _flow(),
    final role => HomeScreen(
      role: role,
      plan: _plan,
      language: widget.language,
      onStart: () => _attempt(role, () => _tonight(role)),
      onPhones: () => _openPhones(role),
      onChangeRole: _openSetup,
      onTour: _openTour,
      onTools: _openTools,
      newVersions: _newVersions,
      mayLook: () => !_setup.started,
    ),
  };

  void _goHome() => _go.pushAndRemoveUntil(_page(_first()), (_) => false);

  /// Going back out of setup, or of tonight's check, ends the connection.
  void _open(Widget screen) =>
      unawaited(_go.push(_page(screen)).then((_) => _setup.cancelPairing()));

  FamilyDesk _family(PhoneRole role) => _setup.family(
    role,
    onLeft: () async {
      await _setup.release();
      _goHome();
    },
  );

  void _openPhones(PhoneRole role) => _go.push(
    _page(
      FamilyAccess(
        desk: _family(role),
        // A nursery phone that is not listening has to start before a code
        // can work, so there adding a phone leads into the night.
        onAdd: role == PhoneRole.nursery ? () => _openSetup(role: role) : null,
        onPairAgain: role == PhoneRole.parent
            ? () => _openSetup(role: role)
            : null,
      ),
    ),
  );

  /// The same during a night, which goes on behind it.
  void _openNightPhones(PhoneRole role) {
    final phones = FamilyAccess(desk: _family(role));
    _go.push(
      _page(switch (_setup.parent) {
        final session? => UntilLost(status: session, child: phones),
        null => phones,
      }),
    );
  }

  void _openSetup({PhoneRole? role}) => _open(_flow(role: role));

  Widget _flow({PhoneRole? role}) => SetupFlow(
    services: _setup,
    viewfinder: cameraViewfinder,
    startAt: role,
    alarmHeardAt: _alarmHeardAt,
    onAlarmHeard: _alarmHeard,
    onTour: _openTour,
    roleFooter: AppFooter(
      language: widget.language,
      plan: _plan,
      onTools: _openTools,
    ),
    onStart: (_, role) => _attempt(role, () async {
      switch (role) {
        case PhoneRole.nursery:
          await _setup.acceptPhone();
          await _planFault();
          _showNursery();
        case PhoneRole.parent:
          await _beginParent();
      }
    }),
  );

  /// Never while a night is starting or running: what the tour shows could be
  /// taken for the real thing.
  void _openTour() {
    if (_busy || _setup.started) return;
    unawaited(
      _go.push(_page(TourScreen(firstTime: false, onDone: () => _go.pop()))),
    );
  }

  void _openTools() => _go.push(
    _page(
      TestTools(
        host: _host,
        plan: _plan,
        // The drill needs the alarms to itself.
        beforeDrill: _setup.release,
      ),
    ),
  );

  void _alarmHeard(DateTime at) {
    _alarmHeardAt = at;
    unawaited(_settings.saveAlarmHeardAt(at));
  }

  /// Every evening after the first.
  Future<void> _tonight(PhoneRole role) async {
    final needs = await _setup.permissions(role);
    if (needs.any((need) => need.required && !need.granted)) {
      unawaited(
        _go.push(
          _page(
            PermissionsScreen(
              services: _setup,
              role: role,
              onDone: () => _attempt(role, () => _startTonight(role)),
            ),
          ),
        ),
      );
      return;
    }
    await _startTonight(role);
  }

  Future<void> _startTonight(PhoneRole role) async {
    switch (role) {
      case PhoneRole.nursery:
        await _setup.startNursery();
        await _planFault();
        _showNursery();
      case PhoneRole.parent:
        await _setup.connectParent();
        _open(
          TonightsCheck(
            services: _setup,
            alarmHeardAt: _alarmHeardAt,
            onAlarmHeard: _alarmHeard,
            onStart: () => _attempt(role, _beginParent),
            onPairAgain: () {
              _goHome();
              _openSetup(role: role);
            },
          ),
        );
    }
  }

  Future<void> _planFault() async {
    final plan = _plan.value;
    // Once only. A forgotten fault must not spoil the night after.
    _plan.value = const TestPlan();
    if (plan.fault != Fault.none) {
      await _host.scheduleFault(plan.fault, plan.after);
    }
  }

  void _showNursery() {
    final session = _setup.nursery!;
    _setup.started = true;
    _go.pushAndRemoveUntil(
      _page(
        _NightPage(
          host: _host,
          news: session,
          card: (context) => RoomCard.nursery(context, session.value),
          child: NurseryScreen(
            status: session,
            onStop: () => _attempt(PhoneRole.nursery, () async {
              await _setup.release();
              _goHome();
            }),
            onLight: session.setLight,
            onCameraOn: null,
            onCameraSide: session.setCameraSide,
            onPhones: () => _openNightPhones(PhoneRole.nursery),
            onWifi: _setup.openWifi,
            onOwnNetwork: _setup.ownNetwork == null ? null : _makeNetwork,
          ),
        ),
      ),
      (_) => false,
    );
  }

  /// During a night, which goes on whether this works or not.
  Future<void> _makeNetwork() async {
    if (_busy) return;
    _busy = true;
    try {
      await _setup.keeper.make();
    } catch (error) {
      await _host.log('own_network_error', {'error': '$error'});
      final context = _navigator.currentContext;
      if (context != null && context.mounted) {
        _messenger.currentState?.showTrouble(context, error);
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _beginParent() async {
    final session = _setup.parent!;
    final plan = _plan.value;
    session
      ..alarmTestedAt = _alarmHeardAt
      ..onStop = () => _attempt(PhoneRole.parent, _endParent);
    await session.begin(
      plan.quick ? AlarmTimings.quickCheck : AlarmTimings.night,
      backupNotification: plan.backupNotification,
    );
    _setup.started = true;
    await _planFault();
    unawaited(
      _go.pushAndRemoveUntil(
        _page(
          _NightPage(
            host: _host,
            news: session,
            card: (context) => RoomCard.parent(context, session.value),
            child: ParentScreen(
              status: session,
              controls: session,
              picture: LivePicture(session.link),
              onPhones: () => _openNightPhones(PhoneRole.parent),
            ),
          ),
        ),
        (_) => false,
      ),
    );
  }

  Future<void> _endParent() async {
    await _setup.release();
    _goHome();
    final night = lastNight(
      LogEntry.parse(await File(await _host.logPath()).readAsString()),
    );
    // A few minutes of trying it out is not a night.
    if (night == null || night.length < const Duration(minutes: 30)) return;
    unawaited(
      _go.push(_page(MorningScreen(night: night, onDone: () => _go.pop()))),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.language,
    builder: (context, locale, _) => MaterialApp(
      onGenerateTitle: (context) => AppText.of(context).appName,
      theme: nightTheme,
      navigatorKey: _navigator,
      scaffoldMessengerKey: _messenger,
      locale: locale,
      supportedLocales: AppText.supportedLocales,
      localeListResolutionCallback: Language.resolve,
      localizationsDelegates: const [
        AppText.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: _loaded ? _first() : const ColoredBox(color: AppColors.day),
    ),
  );
}

/// A night that is running. Going back would hide it while it goes on, so the
/// back gesture leaves the app instead, and only "Hold to stop" ends it.
///
/// It also keeps the lock screen up to date, from the same status as [child].
class _NightPage extends StatefulWidget {
  const _NightPage({
    required this.host,
    required this.news,
    required this.card,
    required this.child,
  });

  final Host host;
  final Listenable news;
  final RoomCard Function(BuildContext context) card;
  final Widget child;

  @override
  State<_NightPage> createState() => _NightPageState();
}

class _NightPageState extends State<_NightPage> {
  RoomCard? _shown;

  @override
  void initState() {
    super.initState();
    widget.news.addListener(_show);
  }

  /// Also runs when the language changes.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _show();
  }

  @override
  void dispose() {
    widget.news.removeListener(_show);
    super.dispose();
  }

  void _show() {
    final card = widget.card(context);
    if (_shown?.saysTheSameAs(card) ?? false) return;
    _shown = card;
    unawaited(
      widget.host
          .showCard(card.toMap())
          .catchError(
            (Object error) =>
                widget.host.log('card_error', {'error': '$error'}),
          ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(SystemNavigator.pop());
    },
    child: widget.child,
  );
}
