import 'package:crap4dart/src/analysis/dart_parser.dart';
import 'package:crap4dart/src/fsm/structure_extractor.dart';
import 'package:crap4dart/src/fsm/structure_renderer.dart';
import 'package:test/test.dart';

List<ParsedUnit> units() => [
      DartParser().parse(content: '''
import 'package:app/src/b.dart';
import 'src/c.dart';
import 'dart:io';
void main() {}
''', path: 'lib/a.dart'),
      DartParser().parse(content: 'class B {}', path: 'lib/src/b.dart'),
      DartParser().parse(content: '''
export 'b.dart';
class C {}
''', path: 'lib/src/c.dart'),
      DartParser().parse(content: '''
import 'package:app/src/b.dart';
''', path: 'repo/lib/d.dart'),
    ];

void main() {
  test('builds import graph with entries and leaves', () {
    final graph = StructureExtractor().build(units());
    expect(graph.nodes, hasLength(4));
    final a = graph.nodes['lib/a.dart']!;
    expect(a.hasMain, isTrue);
    expect(a.dependencies, {'lib/src/b.dart', 'lib/src/c.dart'});
    expect(graph.nodes['lib/src/b.dart']!.dependents, contains('lib/a.dart'));
    expect(graph.nodes['lib/src/c.dart']!.dependencies, {'lib/src/b.dart'});
    expect(graph.entries.map((n) => n.file), contains('lib/a.dart'));
    expect(graph.leaves.map((n) => n.file), contains('lib/src/b.dart'));
    expect(graph.edgeCount, 4);
    expect(a.group, 'lib');
    expect(a.label, 'a.dart');
  });

  test('package imports resolve across repo prefixes', () {
    final graph = StructureExtractor().build(units());
    final d = graph.nodes['repo/lib/d.dart']!;
    // package:app/src/b.dart resolves to lib/src/b.dart via fallback.
    expect(d.dependencies, {'lib/src/b.dart'});
  });

  test('positions layer files by import depth without browser layout', () {
    final graph = StructureExtractor().build(units());
    final positions = StructureRenderer().positions(graph);
    final a = positions['lib/a.dart']!;
    final b = positions['lib/src/b.dart']!;
    final c = positions['lib/src/c.dart']!;
    // a imports b and c; c exports b => depth(a) < depth(c) < depth(b).
    expect(a['y']! < c['y']!, isTrue);
    expect(c['y']! < b['y']!, isTrue);
    expect(positions, hasLength(graph.nodes.length));
    // Deterministic across runs.
    final again = StructureRenderer().positions(graph);
    expect(again['lib/a.dart'], equals(a));
  });

  test('import cycles terminate in a trailing layer', () {
    final cyclic = [
      DartParser().parse(content: "import 'b.dart';", path: 'lib/a.dart'),
      DartParser().parse(content: "import 'a.dart';", path: 'lib/b.dart'),
      DartParser().parse(content: "import 'a.dart';", path: 'lib/root.dart'),
    ];
    final graph = StructureExtractor().build(cyclic);
    final positions = StructureRenderer().positions(graph);
    expect(positions, hasLength(3));
    final rootY = positions['lib/root.dart']!['y']!;
    expect(positions['lib/a.dart']!['y']! > rootY, isTrue);
    expect(positions['lib/b.dart']!['y']! > rootY, isTrue);
  });

  test('machines attach to files', () {
    final graph = StructureExtractor().build(
      units(),
      machinesByFile: const {
        'lib/src/b.dart': ['B.status']
      },
    );
    expect(graph.nodes['lib/src/b.dart']!.machines, ['B.status']);
  });
}
