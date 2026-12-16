import 'package:crap4dart/src/fsm/combined_renderer.dart';
import 'package:crap4dart/src/fsm/coverage_overlay.dart';
import 'package:crap4dart/src/fsm/fsm_model.dart';
import 'package:test/test.dart';

FsmMap fixture() {
  final machine = FsmMachine(
    id: 'LspClient.status',
    kind: kFsmKindEnum,
    file: 'lib/lsp.dart',
    line: 10,
    states: {'connecting', 'ready', 'closed'},
  );
  machine.initialState = 'connecting';
  machine.transitions.add(const FsmTransition(
    from: null,
    to: 'ready',
    event: 'initialize',
    anchor: FsmAnchor('lib/lsp.dart', 20),
  ));
  machine.transitions.add(const FsmTransition(
    from: 'ready',
    to: 'closed',
    event: 'shutdown',
    anchor: FsmAnchor('lib/lsp.dart', 30),
  ));
  return FsmMap([machine], 1);
}

const lcov = '''
SF:lib/lsp.dart
DA:20,3
DA:30,0
end_of_record
''';

void main() {
  test('renders namespaced aliases with entry and dynamic nodes', () {
    final out = FsmCombinedRenderer().render(
      fixture(),
      FsmCoverageOverlay(),
    );
    expect(out, contains('state "LspClient.status.ready" as m0_ready'));
    expect(out, contains('state "LspClient.status.any" as m0_any'));
    expect(out, contains('[*] --> m0_connecting'));
    expect(out, contains('m0_any --> m0_ready: initialize'));
    expect(out, contains('m0_ready --> m0_closed: shutdown'));
    expect(out, isNot(contains('class m0_')));
  });

  test('lcov overlay marks uncovered states red and transitions ❌', () {
    final overlay = FsmCoverageOverlay()..addLcov('', lcov);
    final renderer = FsmCombinedRenderer();
    final out = renderer.render(fixture(), overlay);
    // ready has a covered incoming transition -> not marked.
    expect(out, isNot(contains('class m0_ready ')));
    // closed: only incoming transition is at DA:30,0 -> red + ❌.
    expect(out, contains('m0_ready --> m0_closed: shutdown ❌'));
    expect(out, contains('class m0_closed uncovered'));
    // connecting (initial): machine has a covered transition -> covered.
    expect(out, isNot(contains('class m0_connecting ')));
    final counts = renderer.counts(fixture(), overlay);
    expect(counts.covered, 2);
    expect(counts.uncovered, 1);
    expect(counts.unknown, 0);
  });

  test('cytoscape elements carry compound parents and coverage classes', () {
    final overlay = FsmCoverageOverlay()..addLcov('', lcov);
    final elements =
        FsmCombinedRenderer().cytoscapeElements(fixture(), overlay);
    final machine = elements.firstWhere(
        (e) => e['data'] != null && (e['data']! as Map)['machine'] == true);
    expect((machine['data']! as Map)['id'], 'LspClient.status');
    final closed =
        elements.firstWhere((e) => (e['data']! as Map)['id'] == 'm0_closed');
    expect(closed['classes'], 'uncovered');
    expect((closed['data']! as Map)['parent'], 'LspClient.status');
    final ready =
        elements.firstWhere((e) => (e['data']! as Map)['id'] == 'm0_ready');
    expect(ready['classes'], isNot(contains('uncovered')));
    final edges = elements.where((e) => e['group'] == 'edges').toList();
    expect(edges, isNotEmpty);
    final shutdown = edges.firstWhere(
        (e) => ((e['data']! as Map)['label'] as String).contains('shutdown'));
    expect((shutdown['data']! as Map)['label'], contains('❌'));
    final entry =
        elements.firstWhere((e) => (e['data']! as Map)['id'] == 'm0_entry');
    expect(entry['classes'], 'pseudo');
  });
}
