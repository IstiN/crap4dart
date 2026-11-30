import 'dart:io';

import 'package:crap4dart/src/files/part_families.dart';
import 'package:crap4dart/src/gates/quality/loc_gate.dart';
import 'package:path/path.dart' as p;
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

  test('nested parts attach to the top parent', () async {
    final files = writePartFixture(project);
    writeFile(
      project,
      'lib/parts/leaf.dart',
      "part of '../family.dart';\npart 'deep.dart';\nclass Leaf {}\n"
          '${fillerLines(89)}',
    );
    writeFile(
      project,
      'lib/parts/deep.dart',
      "part of 'leaf.dart';\n${fillerLines(95)}",
    );
    final result = await gate.run(
      makeContext(
        project,
        [...files, 'lib/parts/deep.dart'],
        configYaml: aggregateYaml,
      ),
    );
    expect(result.passed, isFalse);
    expect(result.violations.single.file, 'lib/family.dart');
    expect(result.violations.single.message, contains('across 3 files'));
  });

  test('entries per-path limit applies to the parent path', () async {
    final files = writePartFixture(project);
    writeFile(
      project,
      'lib/family.dart',
      '$parentContent${fillerLines(90)}',
    );
    writeFile(project, 'lib/parts/leaf.dart', '$leafContent${fillerLines(89)}');
    final result = await gate.run(
      makeContext(
        project,
        files,
        configYaml: 'gates:\n'
            '  loc:\n'
            '    max_lines: 5000\n'
            '    is_aggregate_parts: true\n'
            '    entries:\n'
            '      - max_lines: 50\n'
            "        paths: ['lib/**']\n",
      ),
    );
    expect(result.passed, isFalse);
    expect(result.violations.single.message, contains('> max 50'));
  });

  test('family lookup survives non-normalized paths', () {
    writeFile(project, 'lib/family.dart', parentContent);
    writeFile(project, 'lib/parts/leaf.dart', leafContent);
    final families = PartFamilies.of([
      p.join(project.path, 'lib', '.', 'family.dart'),
      p.join(project.path, 'lib/parts/../parts/leaf.dart'),
    ]);
    expect(families, hasLength(1));
    expect(p.basename(families.keys.single), 'family.dart');
    expect(families.values.single.parts, hasLength(1));
  });
}
