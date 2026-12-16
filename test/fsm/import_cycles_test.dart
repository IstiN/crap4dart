import 'package:crap4dart/src/analysis/dart_parser.dart';
import 'package:crap4dart/src/fsm/cycles.dart';
import 'package:crap4dart/src/fsm/structure_extractor.dart';
import 'package:test/test.dart';

StructureGraph graphOf(Map<String, String> sources) {
  final units = [
    for (final entry in sources.entries)
      DartParser().parse(content: entry.value, path: entry.key),
  ];
  return StructureExtractor().build(units);
}

void main() {
  test('finds a cycle group with a root outside it', () {
    final graph = graphOf({
      'lib/a.dart': "import 'b.dart';",
      'lib/b.dart': "import 'a.dart';",
      'lib/root.dart': "import 'a.dart';",
    });
    final cycles = ImportCycles().compute(graph);
    expect(cycles, hasLength(1));
    expect(cycles.single.size, 2);
    expect(cycles.single.files, ['lib/a.dart', 'lib/b.dart']);
  });

  test('multiple groups are sorted by descending size', () {
    final graph = graphOf({
      'lib/a.dart': "import 'b.dart';",
      'lib/b.dart': "import 'c.dart';",
      'lib/c.dart': "import 'a.dart';",
      'lib/x.dart': "import 'y.dart';",
      'lib/y.dart': "import 'x.dart';",
    });
    final cycles = ImportCycles().compute(graph);
    expect(cycles.map((c) => c.size), [3, 2]);
  });

  test('acyclic graph reports no cycles', () {
    final graph = graphOf({
      'lib/a.dart': "import 'b.dart';",
      'lib/b.dart': '',
    });
    expect(ImportCycles().compute(graph), isEmpty);
  });
}
