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

  test('adjacent string parts concatenate into one URI', () async {
    writeFile(
      project,
      'lib/family.dart',
      "library family;\npart 'parts/' 'leaf.dart';\nclass Family {}\n"
          '${fillerLines(90)}',
    );
    writeFile(project, 'lib/parts/leaf.dart', '$leafContent${fillerLines(89)}');
    final result = await gate.run(
      makeContext(
        project,
        ['lib/family.dart', 'lib/parts/leaf.dart'],
        configYaml: aggregateYaml,
      ),
    );
    expect(result.passed, isFalse);
    expect(
      result.violations.single.message,
      contains('across 2 files'),
    );
  });

  test('interpolated part URIs never form a family', () async {
    writeFile(
      project,
      'lib/family.dart',
      '''
library family;
part '\${'parts'}/leaf.dart';
class Family {}
${fillerLines(90)}''',
    );
    writeFile(project, 'lib/parts/leaf.dart', '$leafContent${fillerLines(89)}');
    final result = await gate.run(
      makeContext(
        project,
        ['lib/family.dart', 'lib/parts/leaf.dart'],
        configYaml: aggregateYaml,
      ),
    );
    // Neither unit reaches the limit alone; a family would sum to 184.
    expect(result.passed, isTrue);
    expect(result.violations, isEmpty);
  });
}
