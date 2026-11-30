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

  test('is off by default: parts do not count toward the parent', () async {
    final files = writePartFixture(project);
    writeFile(
      project,
      'lib/family.dart',
      '$parentContent${fillerLines(90)}',
    );
    writeFile(project, 'lib/parts/leaf.dart', '$leafContent${fillerLines(90)}');
    final result = await gate.run(
      makeContext(project, files, configYaml: perFileYaml),
    );
    expect(result.passed, isTrue);
    expect(result.violations, isEmpty);
  });

  test('sums parent + parts and reports at the part directive', () async {
    final files = writePartFixture(project);
    writeFile(
      project,
      'lib/family.dart',
      '$parentContent${fillerLines(90)}',
    );
    writeFile(project, 'lib/parts/leaf.dart', '$leafContent${fillerLines(89)}');
    final result = await gate.run(
      makeContext(project, files, configYaml: aggregateYaml),
    );
    expect(result.passed, isFalse);
    expect(result.violations, hasLength(1));
    expect(result.violations.single.file, 'lib/family.dart');
    expect(result.violations.single.line, 2);
    expect(
      result.violations.single.message,
      contains('184 lines across 2 files > max 100'),
    );
  });

  test('passes when the aggregate is within the limit', () async {
    final files = writePartFixture(project);
    final result = await gate.run(
      makeContext(project, files, configYaml: aggregateYaml),
    );
    expect(result.passed, isTrue);
    expect(result.violations, isEmpty);
  });
}
