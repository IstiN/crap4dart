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

  test('violations are ranked most-over-limit first', () async {
    // aaa family: 43 + 63 = 106 lines -> 6 over.
    writeFile(
      project,
      'lib/aaa_family.dart',
      "library aaa_family;\npart 'parts/leaf.dart';\nclass Aaa {}\n"
          '${fillerLines(40)}',
    );
    writeFile(
      project,
      'lib/parts/leaf.dart',
      "part of '../aaa_family.dart';\n${fillerLines(62)}",
    );
    // zzz family: 93 + 45 = 138 lines -> 38 over.
    writeFile(
      project,
      'lib/zzz_family.dart',
      "library zzz_family;\npart 'parts/deep_part.dart';\nclass Zzz {}\n"
          '${fillerLines(90)}',
    );
    writeFile(
      project,
      'lib/parts/deep_part.dart',
      "part of '../zzz_family.dart';\n${fillerLines(44)}",
    );
    // standalone: 131 lines -> 31 over.
    writeFile(project, 'lib/standalone.dart', fillerLines(131));
    final result = await gate.run(
      makeContext(
        project,
        [
          'lib/aaa_family.dart',
          'lib/parts/leaf.dart',
          'lib/zzz_family.dart',
          'lib/parts/deep_part.dart',
          'lib/standalone.dart',
        ],
        configYaml: aggregateYaml,
      ),
    );
    expect(result.passed, isFalse);
    expect(result.violations, hasLength(3));
    expect(result.violations[0].file, 'lib/zzz_family.dart');
    expect(result.violations[1].file, 'lib/standalone.dart');
    expect(result.violations[2].file, 'lib/aaa_family.dart');
  });
}
