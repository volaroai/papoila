import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../host.dart';
import '../l10n/app_text.dart';
import '../link.dart';
import '../report.dart';
import '../ui/format.dart';
import '../ui/theme.dart';
import 'test_plan.dart';

/// Everything the overnight tests need and a normal night does not.
class TestTools extends StatefulWidget {
  const TestTools({
    super.key,
    required this.host,
    required this.plan,
    required this.beforeDrill,
  });

  final Host host;
  final ValueNotifier<TestPlan> plan;
  final Future<void> Function() beforeDrill;

  @override
  State<TestTools> createState() => _TestToolsState();
}

class _TestToolsState extends State<TestTools> {
  Map<String, bool> _checks = const {};
  late final AppLifecycleListener _lifecycle;

  Host get _host => widget.host;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshChecks);
    _refreshChecks();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refreshChecks() async {
    final checks = await _host.checks();
    if (mounted) setState(() => _checks = checks);
  }

  Future<void> _fix(HostCheck check) async {
    final failing = _checks.failing(check).firstOrNull;
    if (failing != null) await _host.fixCheck(failing);
    await _refreshChecks();
  }

  Future<void> _drill() async {
    final plan = widget.plan.value;
    widget.plan.value = const TestPlan();
    await widget.beforeDrill();
    if (plan.fault != Fault.none) {
      await _host.scheduleFault(plan.fault, plan.after);
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AlarmDrill(
          host: _host,
          timings: plan.quick ? AlarmTimings.quickCheck : AlarmTimings.night,
          backupNotification: plan.backupNotification,
        ),
      ),
    );
  }

  Future<void> _showReport() async {
    final log = await File(await _host.logPath()).readAsString();
    final reports = analyze(LogEntry.parse(log));
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppText.of(context).toolsReport),
        content: SingleChildScrollView(
          child: Text(
            reports.isEmpty
                ? AppText.of(context).toolsNoReport
                : reports.reversed.map(describeReport).join('\n\n'),
          ),
        ),
      ),
    );
  }

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(await _host.logPath())],
        sharePositionOrigin: const Rect.fromLTWH(0, 0, 100, 100),
      ),
    );
  }

  Future<void> _clear() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(AppText.of(context).toolsClearAsk),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(AppText.of(context).setupCancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppText.of(context).toolsClear),
          ),
        ],
      ),
    );
    if (sure ?? false) await _host.clearLog();
  }

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    String length(Duration time) => formatDuration(text, time);
    final headings = nightTheme.textTheme.titleLarge;
    return Scaffold(
      appBar: AppBar(title: Text(text.homeTestTools)),
      body: ValueListenableBuilder(
        valueListenable: widget.plan,
        builder: (context, plan, _) {
          final timings = plan.quick
              ? AlarmTimings.quickCheck
              : AlarmTimings.night;
          void change(TestPlan plan) => widget.plan.value = plan;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              Text(text.toolsWarning),
              const SizedBox(height: 24),
              Text(text.toolsNext, style: headings),
              const SizedBox(height: 12),
              Text(text.toolsBreak),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final (fault, label) in [
                    (Fault.none, text.toolsNothing),
                    (Fault.kill, text.toolsKill),
                    (Fault.freeze, text.toolsFreeze),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: plan.fault == fault,
                      onSelected: (_) => change(plan.copyWith(fault: fault)),
                    ),
                ],
              ),
              if (plan.fault != Fault.none)
                DropdownButton<int>(
                  value: plan.after.inMinutes,
                  isExpanded: true,
                  items: [
                    for (final minutes in const [2, 10, 60, 180, 300, 420])
                      DropdownMenuItem(
                        value: minutes,
                        child: Text(
                          text.toolsIn(length(Duration(minutes: minutes))),
                        ),
                      ),
                  ],
                  onChanged: (minutes) =>
                      change(plan.copyWith(after: Duration(minutes: minutes!))),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(text.toolsQuick),
                subtitle: Text(
                  text.toolsQuickDetail(
                    length(timings.appAlarm),
                    length(timings.deadMan),
                  ),
                ),
                value: plan.quick,
                onChanged: (quick) => change(plan.copyWith(quick: quick)),
              ),
              if (Platform.isIOS)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(text.toolsBackup),
                  subtitle: Text(text.toolsBackupDetail),
                  value: plan.backupNotification,
                  onChanged: (on) =>
                      change(plan.copyWith(backupNotification: on)),
                ),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _drill, child: Text(text.toolsDrill)),
              const SizedBox(height: 24),
              Text(text.toolsLog, style: headings),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: _showReport,
                    child: Text(text.toolsReport),
                  ),
                  OutlinedButton(
                    onPressed: _share,
                    child: Text(text.toolsShare),
                  ),
                  OutlinedButton(
                    onPressed: _clear,
                    child: Text(text.toolsClear),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text(text.toolsChecks, style: headings),
              for (final (check, label) in [
                (HostCheck.notifications, text.toolsCheckNotifications),
                (HostCheck.alarms, text.toolsCheckAlarms),
                (HostCheck.background, text.toolsCheckBackground),
                (HostCheck.volume, text.toolsCheckVolume),
                (HostCheck.disturb, text.toolsCheckDisturb),
              ])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    _checks.inOrder(check)
                        ? Icons.check_circle_outline
                        : Icons.warning_amber_rounded,
                  ),
                  title: Text(label),
                  trailing: _checks.inOrder(check)
                      ? null
                      : Text(text.setupFixIt),
                  onTap: _checks.inOrder(check) ? null : () => _fix(check),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Runs the alarms on heartbeats this phone makes up, so a planned fault can
/// be tried with one phone. It never says that anyone is listening.
class AlarmDrill extends StatefulWidget {
  const AlarmDrill({
    super.key,
    required this.host,
    required this.timings,
    required this.backupNotification,
  });

  final Host host;
  final AlarmTimings timings;
  final bool backupNotification;

  @override
  State<AlarmDrill> createState() => _AlarmDrillState();
}

class _AlarmDrillState extends State<AlarmDrill> {
  Timer? _beats;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      await widget.host.startParent(
        widget.timings,
        backupNotification: widget.backupNotification,
      );
      if (!mounted) return await widget.host.stop();
      await _beat();
      _beats = Timer.periodic(beatEvery, (_) => _beat());
    } catch (error) {
      await widget.host.log('parent_start_error', {'error': '$error'});
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _beat() async {
    await widget.host.beat();
    await widget.host.log('beat', {'ok': true, 'drill': true});
  }

  @override
  void dispose() {
    _beats?.cancel();
    widget.host.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = AppText.of(context);
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  text.toolsDrill,
                  style: nightTheme.textTheme.headlineMedium,
                ),
                const SizedBox(height: 16),
                Text(
                  _failed ? text.setupTestFailedExplain : text.toolsDrillText,
                  style: nightTheme.textTheme.bodyLarge,
                ),
                const Spacer(),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(text.toolsDrillStop),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
