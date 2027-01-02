import 'dart:convert';

import 'package:crap4dart/src/gates/gate.dart';
import 'package:crap4dart/src/gates/gate_runner.dart';
import 'package:crap4dart/src/report/sarif_reporter.dart';
import 'package:test/test.dart';

/// The single run of a SARIF log.
Map<String, dynamic> _run(String sarif) {
  final log = jsonDecode(sarif) as Map<String, dynamic>;
  return (log['runs'] as List<dynamic>).single as Map<String, dynamic>;
}

void main() {
  const reporter = SarifReporter();

  group('renderCheck', () {
    test('serializes failed gates as rules and violations as results', () {
      final result = GateRunResult([
        const GateResult(gateId: 'loc', passed: true, summary: '10 files'),
        const GateResult(
          gateId: 'golden',
          passed: true,
          skipped: true,
          skipReason: 'not a Flutter project',
        ),
        GateResult.fail(
          'complexity',
          const [
            GateViolation(
              file: 'lib/x.dart',
              line: 10,
              message: 'A.f CC=14 > max 10',
            ),
          ],
          summary: '1 violation',
        ),
      ]);
      final sarif = reporter.renderCheck(result);
      final log = jsonDecode(sarif) as Map<String, dynamic>;
      expect(log['version'], '2.1.0');
      expect(log['\$schema'], contains('sarif-2.1.0.json'));
      final runs = _run(sarif);
      final driver = (runs['tool'] as Map<String, dynamic>)['driver'];
      expect(driver['name'], 'crap4dart');
      expect(
        (driver['rules'] as List<dynamic>).map((r) => r['id']),
        ['complexity'],
      );
      final violation = (runs['results'] as List<dynamic>).single;
      expect(violation['ruleId'], 'complexity');
      expect(violation['level'], 'error');
      expect(violation['message']['text'], 'A.f CC=14 > max 10');
      final region = violation['locations'].single['physicalLocation']['region']
          as Map<String, dynamic>;
      expect(region['startLine'], 10);
    });

    test('warning gates are warnings and file findings carry no region', () {
      const result = GateRunResult([
        GateResult(
          gateId: 'similarity',
          passed: false,
          warning: true,
          violations: [
            GateViolation(file: 'docs/a.md', message: 'similar to docs/b.md'),
          ],
        ),
      ]);
      final violation =
          (_run(reporter.renderCheck(result))['results'] as List<dynamic>)
              .single;
      expect(violation['level'], 'warning');
      final location = violation['locations'].single['physicalLocation'];
      expect(location['artifactLocation']['uri'], 'docs/a.md');
      expect(location.containsKey('region'), isFalse);
    });
  });
}
