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
    dir = Directory.systemTemp.createTempSync('crap4dart_map_');
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory('${dir.path}/lib').createSync();
    File('${dir.path}/lib/my_bloc.dart').writeAsStringSync(_fixture);
  });

  test('map extracts machines and writes md/json/html', () async {
    final result = await runCliInProcess(dir, ['map']);
    expect(result.exitCode, 0);
    expect(result.stdout, contains('MyBloc (bloc)'));
    expect(result.stdout, contains('1 machines'));
    expect(result.stdout, contains('initial: A'));
    final md = File('${dir.path}/build/fsm_map/map.md').readAsStringSync();
    expect(md, contains('```mermaid'));
    expect(md, contains('any --> B: Go'));
    final json = File('${dir.path}/build/fsm_map/map.json').readAsStringSync();
    expect(json, contains('"id": "MyBloc"'));
    final html = File('${dir.path}/build/fsm_map/map.html').readAsStringSync();
    expect(html, contains('<pre class="mermaid">'));
  });

  test('map on empty project reports zero machines', () async {
    File('${dir.path}/lib/my_bloc.dart').deleteSync();
    final result = await runCliInProcess(dir, ['map']);
    expect(result.exitCode, 0);
    expect(result.stdout, contains('0 machines'));
  });

  test('map accepts explicit paths and custom output', () async {
    final result = await runCliInProcess(
      dir,
      ['map', '--output', 'out/map', 'lib/my_bloc.dart'],
    );
    expect(result.exitCode, 0);
    expect(File('${dir.path}/out/map/map.json').existsSync(), isTrue);
  });

  test('map prints entry and exit points for guarded enum FSMs', () async {
    File('${dir.path}/lib/switcher.dart').writeAsStringSync('''
enum Mode { off, on, broken }
class Switcher {
  Mode _mode = Mode.off;
  void enable() {
    switch (_mode) {
      case Mode.off:
        _mode = Mode.on;
      case Mode.on:
        break;
      case Mode.broken:
        break;
    }
  }
}
''');
    final result = await runCliInProcess(dir, ['map']);
    expect(result.exitCode, 0);
    expect(result.stdout, contains('entry: enable'));
    expect(result.stdout, contains('exit: broken, on'));
    final md = File('${dir.path}/build/fsm_map/map.md').readAsStringSync();
    expect(md, contains('on --> [*]'));
  });

  test('map fails with usage error for missing paths', () async {
    final result = await runCliInProcess(dir, ['map', 'nope.dart']);
    expect(result.exitCode, 1);
    expect(result.stderr, contains('map:'));
  });
}
