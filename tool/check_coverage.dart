// Fails when test coverage drops below the agreed thresholds.
//
//   flutter test --coverage
//   dart run tool/check_coverage.dart
//
// Reads coverage/lcov.info. Generated files are ignored.
import 'dart:io';

/// Minimum line coverage for all hand-written code, in percent.
const double overallThreshold = 80;

/// Stricter minimum for the code where a bug costs users money.
const double criticalThreshold = 95;

/// Path fragments that fall under [criticalThreshold].
const List<String> criticalPaths = [
  'lib/core/money/',
  'lib/core/time/',
  '/domain/',
];

bool _ignored(String path) =>
    path.endsWith('.g.dart') || path.contains('generated_migrations');

void main(List<String> args) {
  final file = File(args.isEmpty ? 'coverage/lcov.info' : args.first);
  if (!file.existsSync()) {
    stderr.writeln('${file.path} not found. Run: flutter test --coverage');
    exit(2);
  }

  final found = <String, int>{};
  final hit = <String, int>{};
  String? current;
  for (final line in file.readAsLinesSync()) {
    if (line.startsWith('SF:')) {
      current = line.substring(3).replaceAll(r'\', '/');
      if (_ignored(current)) current = null;
    } else if (current != null && line.startsWith('LF:')) {
      found[current] = int.parse(line.substring(3));
    } else if (current != null && line.startsWith('LH:')) {
      hit[current] = int.parse(line.substring(3));
    }
  }

  double percent(Iterable<String> files) {
    var lines = 0;
    var covered = 0;
    for (final f in files) {
      lines += found[f] ?? 0;
      covered += hit[f] ?? 0;
    }
    return lines == 0 ? 100 : covered * 100 / lines;
  }

  final all = found.keys.toList()..sort();
  final critical = all.where((f) => criticalPaths.any(f.contains)).toList();
  final overall = percent(all);
  final criticalValue = percent(critical);

  stdout
    ..writeln(
      'Overall coverage:  ${overall.toStringAsFixed(1)}% '
      '(minimum $overallThreshold%) over ${all.length} files',
    )
    ..writeln(
      'Critical coverage: ${criticalValue.toStringAsFixed(1)}% '
      '(minimum $criticalThreshold%) over ${critical.length} files',
    );

  final weakest = [...all]
    ..sort((a, b) => percent([a]).compareTo(percent([b])));
  stdout.writeln('Least covered files:');
  for (final f in weakest.take(8)) {
    stdout.writeln('  ${percent([f]).toStringAsFixed(0).padLeft(3)}%  $f');
  }

  if (overall < overallThreshold || criticalValue < criticalThreshold) {
    stderr.writeln('FAILED: coverage is below the threshold.');
    exit(1);
  }
  stdout.writeln('OK');
}
