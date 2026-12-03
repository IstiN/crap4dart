import 'package:crap4dart/src/config/config.dart';
import 'package:crap4dart/src/config/config_loader.dart';
import 'package:crap4dart/src/config/config_template.dart';
import 'package:test/test.dart';

void main() {
  test('redundant_else accepts enabled, severity and ignorable', () {
    const yaml = '''
gates:
  redundant_else:
    enabled: true
    severity: error
    ignorable: true
''';
    final config = const ConfigLoader().loadString(yaml);
    expect(config.gates.quality.redundantElse.enabled, isTrue);
    expect(config.gates.quality.redundantElse.severity, GateSeverity.error);
    expect(config.gates.quality.redundantElse.ignorable, isTrue);
  });

  test('redundant_else rejects unknown keys (strict loading)', () {
    const yaml = '''
gates:
  redundant_else:
    enabled: true
    unknown_key: 1
''';
    expect(
      () => const ConfigLoader().loadString(yaml),
      throwsA(
        predicate<Exception>(
          (e) => e.toString().contains('unknown_key'),
        ),
      ),
    );
  });

  test('redundant_else defaults: enabled, warning, not ignorable', () {
    final config = Crap4DartConfig.defaults();
    expect(config.gates.quality.redundantElse.enabled, isTrue);
    expect(config.gates.quality.redundantElse.severity, GateSeverity.warning);
    expect(config.gates.quality.redundantElse.ignorable, isFalse);
  });

  test('legacy collapsible_flow configs still load unchanged', () {
    const yaml = '''
gates:
  collapsible_flow:
    severity: error
    ignorable: true
''';
    final config = const ConfigLoader().loadString(yaml);
    expect(config.gates.quality.collapsibleFlow.severity, GateSeverity.error);
    expect(config.gates.quality.redundantElse.severity, GateSeverity.warning);
  });

  test('the config template parses and carries both gates', () {
    const template = defaultConfigTemplate;
    final config = const ConfigLoader().loadString(template);
    expect(config.gates.quality.collapsibleFlow.enabled, isTrue);
    expect(config.gates.quality.redundantElse.enabled, isTrue);
  });
}
