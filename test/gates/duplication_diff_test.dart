import 'dart:io';

import 'package:crap4dart/src/files/diff_parser.dart';
import 'package:crap4dart/src/gates/gate_runner.dart';
import 'package:test/test.dart';

import 'duplication_gate_fixtures.dart';
import 'gate_test_utils.dart';

/// Duplication in diff mode: a finding made of several locations must
/// survive when *any* of them is a changed line.
void main() {
  late Directory project;

  setUp(() => project = createTempProject());

  tearDown(() => project.deleteSync(recursive: true));

  DiffLineMap diff(Map<String, Set<int>> added) =>
      DiffLineMap(projectRoot: project.path, addedLines: added);

  const clonesConfig = 'gates:\n'
      '  duplication:\n'
      '    report: clones\n'
      '    min_lines: 5\n';

  test('clone group survives when a later occurrence changed', () async {
    writeSingleMethod(project, 'lib/a.dart', 'processA');
    writeSingleMethod(project, 'lib/b.dart', 'processB');
    final result = await GateRunner().run(
      makeContext(
        project,
        ['lib/a.dart', 'lib/b.dart'],
        configYaml: clonesConfig,
      ),
      only: {'duplication'},
      diff: diff({
        'lib/b.dart': {1},
      }),
    );
    expect(result.passed, isFalse);
    final violation = result.results.single.violations.single;
    expect(violation.file, 'lib/a.dart');
    expect(violation.message, contains('2 occurrences'));
  });

  test('clone group is dropped when no occurrence changed', () async {
    writeSingleMethod(project, 'lib/a.dart', 'processA');
    writeSingleMethod(project, 'lib/b.dart', 'processB');
    final result = await GateRunner().run(
      makeContext(
        project,
        ['lib/a.dart', 'lib/b.dart'],
        configYaml: clonesConfig,
      ),
      only: {'duplication'},
      diff: diff({
        'lib/other.dart': {1},
      }),
    );
    expect(result.passed, isTrue);
  });

  test('percentage mode reports the new copy, not the untouched source',
      () async {
    writeSingleMethod(project, 'lib/a.dart', 'processA');
    writeSingleMethod(project, 'lib/b.dart', 'processB');
    final result = await GateRunner().run(
      makeContext(project, ['lib/a.dart', 'lib/b.dart']),
      only: {'duplication'},
      diff: diff({
        'lib/b.dart': {1, 2, 3, 25},
      }),
    );
    final violations = result.results.single.violations;
    expect(violations.map((v) => v.file), ['lib/b.dart']);
  });
}
