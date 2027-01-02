import 'dart:io';

import 'package:crap4dart/src/gates/quality/duplication_gate.dart';
import 'package:test/test.dart';

import 'gate_test_utils.dart';

/// Recall contracts of the duplication gate: what a planted copy looks
/// like, which opt-in knob catches it, and that the default mode stays
/// exact (fastscan's `eval/clones.py` idea, scaled to our fixtures).
/// A 12-statement body; [rename] renames its locals, [inserted] adds a
/// statement in the middle, [literal] swaps one string literal.
String _method(
  String name, {
  bool rename = false,
  bool inserted = false,
  bool literal = false,
}) {
  final first = rename ? 'head' : 'first';
  final last = rename ? 'tail' : 'last';
  final out = rename ? 'sink' : 'out';
  final marker = literal ? 'one' : 'zero';
  final lines = [
    'final $first = items.first;',
    'final $last = items.last;',
    'final count = items.length;',
    'final upper = $first.toUpperCase();',
    'final lower = $last.toLowerCase();',
    "$out.add('$marker');",
    if (inserted) 'print(count);',
    '$out.add(upper);',
    '$out.add(lower);',
    '$out.add(count.toString());',
    "$out.add(items.join(','));",
    '$out.add(items.isEmpty.toString());',
    "return '$first:$last';",
  ];
  return 'String $name(List<String> items, List<String> $out) {\n'
      '  ${lines.join('\n  ')}\n'
      '}\n';
}

void main() {
  const gate = DuplicationGate();

  late Directory project;

  setUp(() => project = createTempProject());

  tearDown(() => project.deleteSync(recursive: true));

  Future<bool> detected(String pathA, String pathB, String? knobs) async {
    writeFile(project, 'lib/a.dart', pathA);
    writeFile(project, 'lib/b.dart', pathB);
    final result = await gate.run(
      makeContext(project, ['lib/a.dart', 'lib/b.dart'],
          configYaml: knobs == null
              ? null
              : 'gates:\n  duplication:\n    report: clones\n$knobs'),
    );
    return !result.passed;
  }

  test('exact copy is reported by default', () async {
    expect(await detected(_method('alpha'), _method('beta'), null), isTrue);
  });

  test('renamed locals need ignore_locals', () async {
    final a = _method('alpha');
    final b = _method('beta', rename: true);
    expect(await detected(a, b, null), isFalse, reason: 'default is exact');
    expect(await detected(a, b, '    ignore_locals: true\n'), isTrue);
  });

  test('a changed literal needs ignore_literals', () async {
    final a = _method('alpha');
    final b = _method('beta', literal: true);
    // min_tokens above either half: the changed literal splits the body
    // into two runs too short to count on their own.
    const exact = '    min_tokens: 70\n';
    expect(await detected(a, b, exact), isFalse);
    expect(
      await detected(a, b, '    min_tokens: 70\n    ignore_literals: true\n'),
      isTrue,
    );
  });

  test('an inserted statement needs ignore_gaps', () async {
    final a = _method('alpha');
    final b = _method('beta', inserted: true);
    final withKnob = await detected(
        a,
        b,
        '    min_tokens: 30\n'
        '    ignore_gaps: 10\n');
    expect(withKnob, isTrue);
  });

  test('renamed everywhere needs ignore_identifiers', () async {
    final a = _method('alpha');
    final b = _method('beta', rename: true).replaceAll('items', 'rows');
    expect(await detected(a, b, null), isFalse);
    expect(await detected(a, b, '    ignore_identifiers: true\n'), isTrue);
  });
}
