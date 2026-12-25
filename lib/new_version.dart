import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import 'host.dart';
import 'l10n/app_text.dart';
import 'night/settings.dart';
import 'setup/widgets.dart';
import 'ui/buttons.dart';

/// Whether this is the copy that people download from the website. Nothing
/// updates that one by itself. Every other copy, such as the one for Google
/// Play, is built without this and never looks for new versions.
const isDirectDownload = String.fromEnvironment('CHANNEL') == 'direct';

/// Asks for the newest published version, such as `v1.2.0`.
typedef AskNewest = Future<String> Function();

/// Asks GitHub, which learns this phone's internet address, the time, and that
/// it has Papoila. The request carries nothing else: not the version, and
/// nothing about the family.
Future<String> askGitHub() async {
  final client = HttpClient()
    ..userAgent = 'Papoila'
    ..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(
      Uri.https('api.github.com', '/repos/volaroai/papoila/releases/latest'),
    );
    final response = await request.close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('GitHub answered ${response.statusCode}');
    }
    final release = jsonDecode(await utf8.decodeStream(response));
    return (release as Map<String, dynamic>)['tag_name'] as String;
  } finally {
    client.close(force: true);
  }
}

/// Knows whether a newer version is out, once the family wants to know.
class NewVersions extends ChangeNotifier {
  NewVersions({
    required this.host,
    required this.settings,
    this.askNewest = askGitHub,
  });

  /// At most this often, however often the app is opened.
  static const pause = Duration(days: 1);

  final Host host;
  final Settings settings;
  final AskNewest askNewest;

  bool? _wanted;
  bool _asking = false;
  String? _newer;

  /// Nobody has said yes or no. Until then nothing is sent.
  bool get undecided => _wanted == null;

  /// The version that is out and not on this phone, such as `1.2.0`.
  String? get newer => _wanted == true ? _newer : null;

  Future<void> load() async {
    _wanted = await settings.wantsNewVersions();
    await _compare();
  }

  Future<void> choose(bool wanted) async {
    _wanted = wanted;
    notifyListeners();
    await settings.saveWantsNewVersions(wanted);
    if (wanted) await look();
  }

  /// Shows the question again, to change the answer.
  void reconsider() {
    _wanted = null;
    notifyListeners();
  }

  /// Without internet nothing happens, and it tries again the next day. A
  /// home without internet must not see an error for it.
  Future<void> look() async {
    if (_wanted != true || _asking) return;
    _asking = true;
    try {
      final last = await settings.lookedForVersionAt();
      final now = clock.now();
      if (last != null && now.difference(last).abs() < pause) return;
      await settings.saveLookedForVersionAt(now);
      final tag = await askNewest().timeout(const Duration(seconds: 20));
      if (_numbers(tag) case final numbers?) {
        await settings.saveNewestVersion(numbers.join('.'));
        await _compare();
      }
    } catch (error) {
      await host.log('new_version_unknown', {'error': '$error'});
    } finally {
      _asking = false;
    }
  }

  Future<void> _compare() async {
    final newest = await settings.newestVersion();
    _newer = newest != null && isNewer(newest, than: await host.appVersion())
        ? newest
        : null;
    notifyListeners();
  }

  static bool isNewer(String version, {required String than}) {
    final a = _numbers(version);
    final b = _numbers(than);
    if (a == null || b == null) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  /// Null for anything that isn't three numbers, so that no other text from
  /// outside ever reaches the screen.
  static List<int>? _numbers(String version) {
    final match = RegExp(r'^v?(\d{1,6})\.(\d{1,6})\.(\d{1,6})$')
        .firstMatch(version);
    return match == null
        ? null
        : [for (var i = 1; i <= 3; i++) int.parse(match[i]!)];
  }
}

/// The question whether to look, or the news that a version is out. It takes no
/// room otherwise.
///
/// Belongs only on the page a phone opens on before a night. Looking happens
/// when that page opens or comes back, and [mayLook] is the last word.
class NewVersionCard extends StatefulWidget {
  const NewVersionCard({
    super.key,
    required this.versions,
    required this.mayLook,
  });

  final NewVersions versions;
  final bool Function() mayLook;

  @override
  State<NewVersionCard> createState() => _NewVersionCardState();
}

class _NewVersionCardState extends State<NewVersionCard> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _look);
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _look() {
    if (!mounted || !ModalRoute.isCurrentOf(context)!) return;
    if (widget.mayLook()) unawaited(widget.versions.look());
  }

  /// The page explains how to install, in the language of the app.
  void _openWebsite(BuildContext context) {
    final code = Localizations.localeOf(context).languageCode;
    unawaited(
      widget.versions.host.openWebPage(
        'https://papoila.volaro.ai/${code == 'en' ? '' : '$code/'}#$code-home-get',
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.versions,
    builder: (context, _) {
      final text = AppText.of(context);
      final versions = widget.versions;
      final (title, detail, buttons) = switch (versions) {
        NewVersions(undecided: true) => (
          text.versionAsk,
          text.versionAskDetail,
          [
            AppButton(
              label: text.versionYes,
              look: ButtonLook.outlined,
              height: 52,
              onPressed: () => versions.choose(true),
            ),
            AppButton(
              label: text.versionNo,
              look: ButtonLook.outlined,
              height: 52,
              onPressed: () => versions.choose(false),
            ),
          ],
        ),
        NewVersions(:final newer?) => (
          text.versionOut(newer),
          text.versionOutDetail,
          [
            AppButton(
              label: text.versionOpen,
              look: ButtonLook.outlined,
              height: 52,
              onPressed: () => _openWebsite(context),
            ),
          ],
        ),
        _ => (null, null, const <Widget>[]),
      };
      if (title == null) return const SizedBox.shrink();
      return SoftCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            Text(detail!),
            ...buttons,
          ],
        ),
      );
    },
  );
}
