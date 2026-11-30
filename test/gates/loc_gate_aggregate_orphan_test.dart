import 'dart:io';

import 'package:crap4dart/src/gates/quality/loc_gate.dart';
import 'package:test/test.dart';

import 'gate_test_utils.dart';
import 'loc_aggregate_fixture.dart';

void main() {
  const gate = LocGate();

  late Directory project;

  setUp(() {
    project = createTempProject();
  });

  tearDown(() {
    project.deleteSync(recursive: true);
  });

  test('orphan part (parent missing) stays standalone', () async {
    writeFile(
      project,
      'lib/orphan.dart',
      "part of 'missing.dart';\n${fillerLines(150)}",
    );
    final result = await gate.run(
      makeContext(project, ['lib/orphan.dart'], configYaml: aggregateYaml),
    );
    expect(result.passed, isFalse);
    expect(result.violations.single.file, 'lib/orphan.dart');
    expect(result.violations.single.message, contains('151 lines > max 100'));
  });

  test('dangling part of to a file in the set: both stay standalone', () async {
    writeFile(
      project,
      'lib/orphan.dart',
      "part of 'notalib.dart';\n${fillerLines(150)}",
    );
    writeFile(project, 'lib/notalib.dart', 'class NotALibrary {}\n');
    final result = await gate.run(
      makeContext(
        project,
        ['lib/orphan.dart', 'lib/notalib.dart'],
        configYaml: aggregateYaml,
      ),
    );
    expect(result.passed, isFalse);
    expect(result.violations.single.file, 'lib/orphan.dart');
    expect(result.violations.single.message, contains('151 lines > max 100'));
  });
}
