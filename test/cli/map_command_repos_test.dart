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
    dir = Directory.systemTemp.createTempSync('crap4dart_map_repos_');
    addTearDown(() => dir.deleteSync(recursive: true));
    Directory('${dir.path}/lib').createSync();
    File('${dir.path}/lib/my_bloc.dart').writeAsStringSync(_fixture);
  });

  test('multi-repo anchors are repo-root relative with pubspec alias',
      () async {
    final repoA = Directory('${dir.path}/repoA')..createSync();
    File('${repoA.path}/pubspec.yaml').writeAsStringSync('name: repo_a\n');
    Directory('${repoA.path}/lib').createSync();
    File('${repoA.path}/lib/my_bloc.dart').writeAsStringSync(
        File('${dir.path}/lib/my_bloc.dart').readAsStringSync());
    final result = await runCliInProcess(
      dir,
      ['map', '--output', 'out/map', 'repoA/lib', 'lib'],
    );
    expect(result.exitCode, 0);
    final json = File('${dir.path}/out/map/map.json').readAsStringSync();
    expect(json, contains('repo_a:lib/my_bloc.dart'));
    expect(json, contains('lib/my_bloc.dart'));
  });

  test('colliding pubspec names fall back to directory basename', () async {
    final repoA = Directory('${dir.path}/repoA')..createSync();
    File('${repoA.path}/pubspec.yaml').writeAsStringSync('name: repo_a\n');
    Directory('${repoA.path}/lib').createSync();
    File('${repoA.path}/lib/my_bloc.dart').writeAsStringSync(
        File('${dir.path}/lib/my_bloc.dart').readAsStringSync());
    final repoB = Directory('${dir.path}/repoB')..createSync();
    File('${repoB.path}/pubspec.yaml').writeAsStringSync('name: repo_a\n');
    Directory('${repoB.path}/lib').createSync();
    File('${repoB.path}/lib/other.dart').writeAsStringSync(
        File('${dir.path}/lib/my_bloc.dart')
            .readAsStringSync()
            .replaceAll('MyBloc', 'OtherBloc'));
    final result = await runCliInProcess(
      dir,
      ['map', '--output', 'out/map', 'repoA/lib', 'repoB/lib'],
    );
    expect(result.exitCode, 0);
    final json = File('${dir.path}/out/map/map.json').readAsStringSync();
    expect(json, contains('repo_a:lib/my_bloc.dart'));
    expect(json, contains('repoB:lib/other.dart'));
    expect(json, contains('OtherBloc'));
  });
}
