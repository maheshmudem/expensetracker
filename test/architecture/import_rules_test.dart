// Enforces the layering rules from docs/architecture/overview.md by scanning
// import statements. No extra tooling needed: a wrong import fails CI.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final RegExp _import = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''');

/// Every `lib/` Dart file (generated code excluded) with its imports.
Map<String, List<String>> _imports() {
  final result = <String, List<String>>{};
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('.g.dart'));
  for (final file in files) {
    final path = file.path.replaceAll(r'\', '/');
    result[path] = [
      for (final line in file.readAsLinesSync())
        if (_import.firstMatch(line)?.group(1) case final String target) target,
    ];
  }
  return result;
}

void main() {
  final imports = _imports();

  List<String> violations(
    bool Function(String file) from,
    bool Function(String import) forbidden,
  ) {
    return [
      for (final entry in imports.entries)
        if (from(entry.key))
          for (final target in entry.value)
            if (forbidden(target)) '${entry.key} imports $target',
    ];
  }

  bool isUi(String file) =>
      file.startsWith('lib/presentation/') || file.startsWith('lib/widget/');

  test('the scan finds the source files', () {
    expect(imports.length, greaterThan(40));
    expect(imports.keys, contains('lib/main.dart'));
  });

  test('UI never talks to the database directly', () {
    expect(
      violations(
        isUi,
        (i) =>
            i.startsWith('package:drift') ||
            i.startsWith('package:sqlite3') ||
            i.contains('core/database/') ||
            RegExp(r'features/\w+/data/').hasMatch(i),
      ),
      isEmpty,
      reason: 'UI must go through providers and repository interfaces',
    );
  });

  test('UI never touches secure storage or hashing directly', () {
    expect(
      violations(
        isUi,
        (i) =>
            i.startsWith('package:flutter_secure_storage') ||
            i.startsWith('package:hashlib') ||
            i.startsWith('package:local_auth') ||
            i.contains('core/security/'),
      ),
      isEmpty,
    );
  });

  test('UI uses platform plugins only through core/platform gateways', () {
    expect(
      violations(
        isUi,
        (i) =>
            i.startsWith('package:flutter_local_notifications') ||
            i.startsWith('package:image_picker') ||
            i.startsWith('package:timezone') ||
            i.startsWith('package:flutter_timezone'),
      ),
      isEmpty,
      reason: 'go through NotificationGateway / ImageGateway providers',
    );
  });

  test('domain code does not depend on Flutter widgets, data or UI', () {
    expect(
      violations(
        (f) => RegExp(r'^lib/features/\w+/domain/').hasMatch(f),
        (i) =>
            i.startsWith('package:flutter/') ||
            i.startsWith('package:flutter_riverpod') ||
            i.startsWith('package:drift') ||
            i.contains('/data/') ||
            i.contains('/application/') ||
            i.contains('presentation/') ||
            i.contains('core/database/'),
      ),
      isEmpty,
    );
  });

  test('data and core never depend on UI', () {
    expect(
      violations(
        (f) =>
            f.startsWith('lib/core/') ||
            RegExp(r'^lib/features/\w+/(data|domain|application)/').hasMatch(f),
        (i) =>
            i.contains('presentation/') ||
            i.contains('package:expensetracker/widget/') ||
            i.contains('package:expensetracker/routes/'),
      ),
      isEmpty,
    );
  });

  test('only package: imports are used inside lib/core and lib/features', () {
    expect(
      violations(
        (f) => f.startsWith('lib/core/') || f.startsWith('lib/features/'),
        (i) => i.startsWith('.'),
      ),
      isEmpty,
      reason: 'relative imports hide layer violations from this test',
    );
  });

  test('money is never a double in the domain and data layers', () {
    final offenders = <String>[];
    final pattern = RegExp(
      r'double\s+\w*(amount|balance|limit|spent|minor)\w*',
      caseSensitive: false,
    );
    for (final file in imports.keys.where(
      (f) => RegExp(r'^lib/features/\w+/(domain|data)/').hasMatch(f),
    )) {
      final lines = File(file).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (pattern.hasMatch(lines[i])) offenders.add('$file:${i + 1}');
      }
    }
    expect(offenders, isEmpty, reason: 'store money as int minor units');
  });
}
