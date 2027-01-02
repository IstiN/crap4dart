import 'dart:convert';

import 'package:crap4dart/src/gates/gate.dart';
import 'package:crap4dart/src/gates/gate_runner.dart';
import 'package:crap4dart/src/report/sarif_reporter.dart';
import 'package:test/test.dart';

/// SARIF secondary locations: a violation's other places and the clean
/// run shape.
Map<String, dynamic> _run(String sarif) {
  final log = jsonDecode(sarif) as Map<String, dynamic>;
  return (log['runs'] as List<dynamic>).single as Map<String, dynamic>;
}

void main() {
  const reporter = SarifReporter();

  group('renderCheck', () {
    test('secondary locations become relatedLocations', () {
      final result = GateRunResult([
        GateResult.fail(
          'duplication',
          const [
            GateViolation(
              file: 'lib/a.dart',
              line: 3,
              message: 'clone: 60 tokens / 8 lines',
              related: [
                GateLocation('lib/a.dart', 3),
                GateLocation('lib/b.dart', 1),
              ],
            ),
          ],
          summary: '1 clone group',
        ),
      ]);
      final violation =
          (_run(reporter.renderCheck(result))['results'] as List<dynamic>)
              .single;
      final related = violation['relatedLocations'] as List<dynamic>;
      expect(related.map((r) => r['id']), [1, 2]);
      expect(
        related.last['physicalLocation']['artifactLocation']['uri'],
        'lib/b.dart',
      );
    });

    test('a clean run has no rules and no results', () {
      final runs = _run(reporter.renderCheck(
        const GateRunResult([
          GateResult(gateId: 'loc', passed: true, summary: 'ok'),
        ]),
      ));
      expect(runs['results'], isEmpty);
      expect(runs['tool']['driver']['rules'], isEmpty);
    });
  });
}
