import 'dart:io';

import 'package:crap4dart/src/gates/quality/import_cycles_gate.dart';
import 'package:test/test.dart';

import '../gate_test_utils.dart';

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('crap4dart_cycles_gate_');
    addTearDown(() => dir.deleteSync(recursive: true));
  });

  void writeFiles(Map<String, String> sources) {
    for (final entry in sources.entries) {
      File('${dir.path}/${entry.key}')
        ..createSync(recursive: true)
        ..writeAsStringSync(entry.value);
    }
  }

  test('cycles above max_cycle_size produce violations', () async {
    writeFiles({
      for (var i = 0; i < 6; i++)
        'lib/c$i.dart': "import 'c${(i + 1) % 6}.dart';",
    });
    final context = makeContext(
      dir,
      [for (var i = 0; i < 6; i++) 'lib/c$i.dart'],
      configYaml: 'gates:\n  import_cycles:\n    max_cycle_size: 5',
    );
    final result = await const ImportCyclesGate().run(context);
    expect(result.passed, isFalse);
    expect(result.violations, hasLength(1));
    expect(result.violations.single.message, contains('6 files'));
    expect(result.violations.single.file, 'lib/c0.dart');
  });

  test('small cycles below the threshold pass', () async {
    writeFiles({
      'lib/a.dart': "import 'b.dart';",
      'lib/b.dart': "import 'a.dart';",
    });
    final context = makeContext(dir, ['lib/a.dart', 'lib/b.dart']);
    final result = await const ImportCyclesGate().run(context);
    expect(result.passed, isTrue);
    expect(result.summary, contains('no import cycles'));
  });

  test('two large groups produce two violations', () async {
    writeFiles({
      for (var i = 0; i < 6; i++)
        'lib/a$i.dart': "import 'a${(i + 1) % 6}.dart';",
      for (var i = 0; i < 7; i++)
        'lib/b$i.dart': "import 'b${(i + 1) % 7}.dart';",
    });
    final context = makeContext(dir, [
      for (var i = 0; i < 6; i++) 'lib/a$i.dart',
      for (var i = 0; i < 7; i++) 'lib/b$i.dart',
    ]);
    final result = await const ImportCyclesGate().run(context);
    expect(result.violations, hasLength(2));
    expect(result.summary, contains('2 import cycle groups'));
  });
}
