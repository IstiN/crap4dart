import 'dart:io';

import 'package:crap4dart/src/gates/quality/duplication_gate.dart';
import 'package:test/test.dart';

import 'duplication_gap_fixtures.dart';
import 'gate_test_utils.dart';

/// Guards for the `ignore_gaps` budget: a budget below the insert must
/// not rejoin, and unrelated code must stay clean with the knob on.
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

  test('a gap budget below the insert keeps the halves apart', () async {
    writeFile(project, 'lib/a.dart', gapMethod('processA'));
    writeFile(project, 'lib/b.dart', gapMethod('processB', insertedAt: 6));
    const tinyBudget = 'gates:\n'
        '  duplication:\n'
        '    report: clones\n'
        '    min_tokens: 40\n'
        '    min_lines: 5\n'
        '    ignore_gaps: 2\n';
    final result = await gate.run(
      makeContext(project, ['lib/a.dart', 'lib/b.dart'],
          configYaml: tinyBudget),
    );
    expect(gapTokens(result.violations.single.message), 57);
  });

  test('unrelated code stays clean under ignore_gaps', () async {
    writeFile(project, 'lib/a.dart', gapMethod('processA'));
    writeFile(
      project,
      'lib/b.dart',
      'String render(Map<String, int> scores, String label) {\n'
          '  final entries = scores.entries.toList();\n'
          '  entries.sort((a, b) => b.value.compareTo(a.value));\n'
          "  final head = entries.take(3).map((e) => '\${e.key}').join(', ');\n"
          "  final tail = entries.skip(3).map((e) => '\${e.key}').join(', ');\n"
          '  return label.isEmpty ? head : "\$label: \$head / \$tail";\n'
          '}\n',
    );
    final result = await gate.run(
      makeContext(project, ['lib/a.dart', 'lib/b.dart'],
          configYaml: gapsConfig),
    );
    expect(result.passed, isTrue, reason: result.violations.toString());
  });
}
