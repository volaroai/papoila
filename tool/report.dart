import 'dart:io';

import 'package:night_test/report.dart';

/// dart run tool/report.dart parent.jsonl [nursery.jsonl]
void main(List<String> paths) {
  if (paths.isEmpty || paths.length > 2) {
    stderr.writeln('Usage: report.dart parent.jsonl [nursery.jsonl]');
    exit(64);
  }
  final logs = [
    for (final path in paths) LogEntry.parse(File(path).readAsStringSync()),
  ];
  final reports = analyze(
    logs.first,
    nursery: logs.length == 2 ? logs[1] : const [],
  );
  if (reports.isEmpty) {
    stderr.writeln('No monitoring session in ${paths.first}');
    exit(65);
  }
  reports.map(describeReport).forEach(stdout.writeln);
  exitCode = reports.every((report) => report.passed) ? 0 : 1;
}
