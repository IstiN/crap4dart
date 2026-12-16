import 'package:crap4dart/src/config/config_loader.dart';
import 'package:test/test.dart';

void main() {
  test('parses import_cycles settings', () {
    final config = const ConfigLoader().loadString('''
gates:
  import_cycles:
    enabled: true
    severity: error
    max_cycle_size: 3
''');
    expect(config.gates.quality.importCycles.enabled, isTrue);
    expect(config.gates.quality.importCycles.maxCycleSize, 3);
    expect(config.gates.quality.importCycles.severity.name, 'error');
  });

  test('defaults are warning and 5', () {
    final config = const ConfigLoader().loadString('gates: {}');
    expect(config.gates.quality.importCycles.maxCycleSize, 5);
    expect(config.gates.quality.importCycles.severity.name, 'warning');
  });

  test('unknown keys are config errors', () {
    expect(
      () => const ConfigLoader().loadString('''
gates:
  import_cycles:
    max_cycles: 3
'''),
      throwsA(isA<ConfigException>()),
    );
  });

  test('non-integer max_cycle_size is a config error', () {
    expect(
      () => const ConfigLoader().loadString('''
gates:
  import_cycles:
    max_cycle_size: big
'''),
      throwsA(isA<ConfigException>()),
    );
  });
}
