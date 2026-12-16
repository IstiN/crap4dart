import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'cli_test_utils.dart';

const _fixture = '''
sealed class S {}
class A extends S {}
class B extends S {}
class E {}
class Go extends E {}
class MyBloc extends Bloc<E, S> {
  MyBloc() : super(A()) {
    on<Go>((event, emit) {
      emit(B());
    });
  }
}
''';

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('crap4dart_map_cov_');
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory('${dir.path}/lib').createSync();
    File('${dir.path}/lib/my_bloc.dart').writeAsStringSync(_fixture);
  });

  test('combined map renders red states from lcov', () async {
    Directory('${dir.path}/coverage').createSync();
    // emit(B()) sits on line 9 of the fixture; mark it uncovered.
    File('${dir.path}/coverage/lcov.info').writeAsStringSync('''
SF:lib/my_bloc.dart
DA:9,0
end_of_record
''');
    final result = await runCliInProcess(dir, ['map']);
    expect(result.exitCode, 0);
    expect(result.stdout, contains('Combined coverage:'));
    expect(result.stdout, contains('uncovered (red)'));
    final md = File('${dir.path}/build/fsm_map/map.md').readAsStringSync();
    expect(md, contains('# Combined FSM map'));
    expect(md, contains('classDef uncovered'));
    expect(md, contains('class m0_B uncovered'));
    expect(md, contains('any --> m0_B: Go ❌'));
  });

  test('combined map without lcov reports no coverage data', () async {
    final result = await runCliInProcess(dir, ['map']);
    expect(result.exitCode, 0);
    expect(result.stdout, contains('no coverage/lcov.info found'));
    final md = File('${dir.path}/build/fsm_map/map.md').readAsStringSync();
    expect(md, contains('# Combined FSM map'));
    expect(md, isNot(contains('uncovered;')));
    final html = File('${dir.path}/build/fsm_map/map.html').readAsStringSync();
    expect(html, contains('cytoscape'));
    expect(html, contains('window.viewerData'));
    expect(html, contains('Code map'));
    expect(html, contains('fsmUncovered'));
    expect(html, contains('viewerData'));
    expect(html, contains('fsmTooltip'));
  });
  test('console reports import cycles', () async {
    File('${dir.path}/lib/cycle_a.dart')
        .writeAsStringSync("import 'cycle_b.dart';");
    File('${dir.path}/lib/cycle_b.dart')
        .writeAsStringSync("import 'cycle_a.dart';");
    final result = await runCliInProcess(dir, ['map']);
    expect(result.exitCode, 0);
    expect(
        result.stdout, contains('Import cycles: 1 groups (largest: 2 files)'));
    final json = File('${dir.path}/build/fsm_map/map.json').readAsStringSync();
    // Machine consumption contract: the whole map.json is valid JSON.
    final decoded = jsonDecode(json) as Map<String, Object?>;
    final structure = decoded['structure']! as Map<String, Object?>;
    final cycles = structure['cycles']! as List<Object?>;
    final first = cycles.first! as Map<String, Object?>;
    expect(first['size'], 2);
    expect(first['files'], isA<List<Object?>>());
    expect((first['files']! as List<Object?>).first, isA<String>());
  });
}
