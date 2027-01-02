import 'dart:io';

import 'package:crap4dart/src/gates/quality/duplication_gate.dart';
import 'package:test/test.dart';

import 'duplication_gap_fixtures.dart';
import 'gate_test_utils.dart';

/// Type-3 (edit-tolerant) clones: an inserted statement splits a copy in
/// two, and `ignore_gaps` lets the halves rejoin.
void main() {
  const gate = DuplicationGate();

  late Directory project;

  setUp(() => project = createTempProject());

  tearDown(() => project.deleteSync(recursive: true));

  const gapsConfig = 'gates:\n'
      '  duplication:\n'
      '    report: clones\n'
      '    min_tokens: 40\n'
      '    min_lines: 5\n'
      '    ignore_gaps: 8\n';

  const strictConfig = 'gates:\n'
      '  duplication:\n'
      '    report: clones\n'
      '    min_tokens: 40\n'
      '    min_lines: 5\n';

  test('an inserted line truncates the copy without ignore_gaps', () async {
    writeFile(project, 'lib/a.dart', gapMethod('processA'));
    writeFile(project, 'lib/b.dart', gapMethod('processB', insertedAt: 6));
    final result = await gate.run(
      makeContext(project, ['lib/a.dart', 'lib/b.dart'],
          configYaml: strictConfig),
    );
    expect(result.passed, isFalse);
    final violation = result.violations.single;
    // Only the half before the insert lines up: 57 tokens, 7 lines.
    expect(gapTokens(violation.message), 57);
    expect(violation.message, contains('/ 7 lines'));
  });

  test('ignore_gaps rejoins the halves into one whole clone', () async {
    writeFile(project, 'lib/a.dart', gapMethod('processA'));
    writeFile(project, 'lib/b.dart', gapMethod('processB', insertedAt: 6));
    final result = await gate.run(
      makeContext(project, ['lib/a.dart', 'lib/b.dart'],
          configYaml: gapsConfig),
    );
    expect(result.passed, isFalse);
    final violation = result.violations.single;
    expect(violation.message, contains('2 occurrences'));
    // Both halves plus the insert: 104 tokens over the whole body.
    expect(gapTokens(violation.message), 104);
    expect(violation.message, contains('/ 12 lines'));
  });
}
