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

  test('excluded parts stay out of the aggregate', () async {
    final files = writePartFixture(project);
    writeFile(project, 'lib/family.g.dart', fillerLines(500));
    final result = await gate.run(
      makeContext(
        project,
        [...files, 'lib/family.g.dart'],
        configYaml: aggregateYaml,
      ),
    );
    expect(result.passed, isTrue);
    expect(result.violations, isEmpty);
  });

  test('excluded parent skips the whole family', () async {
    writeFile(project, 'lib/gen.family.g.dart', parentContent);
    writeFile(project, 'lib/parts/leaf.dart', leafContent);
    final result = await gate.run(
      makeContext(
        project,
        ['lib/gen.family.g.dart', 'lib/parts/leaf.dart'],
        configYaml: aggregateYaml,
      ),
    );
    expect(result.passed, isTrue);
    expect(result.violations, isEmpty);
  });
}
