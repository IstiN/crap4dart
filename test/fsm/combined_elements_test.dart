import 'package:crap4dart/src/fsm/combined_renderer.dart';
import 'package:crap4dart/src/fsm/coverage_overlay.dart';
import 'package:crap4dart/src/fsm/fsm_model.dart';
import 'package:test/test.dart';

FsmMap _fixture() {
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
  return FsmMap([machine], 1);
}

const _lcov = '''
SF:lib/lsp.dart
DA:20,3
DA:30,0
end_of_record
''';

void main() {
  test('absolute SF paths are stripped via projectRoot', () {
    final overlay = FsmCoverageOverlay()
      ..addLcov(
          'repo',
          '''
SF:/abs/repo/lib/lsp.dart
DA:20,3
end_of_record
''',
          projectRoot: '/abs/repo');
    expect(
      overlay.lineCovered(const FsmAnchor('repo/lib/lsp.dart', 20)),
      isTrue,
    );
    expect(overlay.fileStats('repo/lib/lsp.dart')!.covered, 1);
  });

  test('prefix routing and unknown files are grey', () {
    final overlay = FsmCoverageOverlay()..addLcov('repo', _lcov);
    final map = _fixture();
    map.machines.single.transitions.clear();
    map.machines.single.transitions.add(const FsmTransition(
      from: null,
      to: 'ready',
      event: 'initialize',
      anchor: FsmAnchor('repo/lib/lsp.dart', 20),
    ));
    expect(
        overlay.lineCovered(
          const FsmAnchor('repo/lib/lsp.dart', 20),
        ),
        isTrue);
    expect(
        overlay.lineCovered(
          const FsmAnchor('other/lib/lsp.dart', 20),
        ),
        isNull);
    final out = FsmCombinedRenderer().render(map, overlay);
    // closed has no incoming transition with data -> unknown (grey).
    expect(out, contains('class m0_closed unknown'));
  });
}
