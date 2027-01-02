
/// The ten statements of the fixture body, in order.
const List<String> gapStatements = [
  'final first = items.first',
  'final last = items.last',
  'final count = items.length',
  'final upper = first.toUpperCase()',
  'final lower = last.toLowerCase()',
  'out.add(upper)',
  'out.add(lower)',
  'out.add(count.toString())',
  "out.add(items.join(','))",
  'out.add(items.isEmpty.toString())',
];

/// A method whose body is [gapStatements] with an optional extra statement
/// [insertedAt] (1-based statement position, 0 for none).
String gapMethod(String name, {int insertedAt = 0}) {
  final lines = <String>[];
  for (var i = 0; i < gapStatements.length; i++) {
    if (insertedAt == i + 1) lines.add("  out.add('extra');");
    lines.add('  ${gapStatements[i]};');
  }
  return 'void $name(List<String> items, List<String> out) {\n'
      '${lines.join('\n')}\n'
      '}\n';
}

/// The token count reported in a clone violation message.
int gapTokens(String message) =>
    int.parse(RegExp(r'clone: (\d+) tokens').firstMatch(message)!.group(1)!);
