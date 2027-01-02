import 'dart:convert';

import '../gates/gate.dart';
import '../gates/gate_runner.dart';

/// Renders `check` results as SARIF 2.1.0, so GitHub code scanning (and
/// any SARIF viewer) shows gate violations inline on the changed lines.
///
/// One SARIF `rule` per gate that reported a violation; one `result` per
/// violation. Violations carrying [GateViolation.related] locations emit
/// them as `relatedLocations`, so a clone group or a similar-file
/// cluster points at every place it concerns.
class SarifReporter {
  static const JsonEncoder _encoder = JsonEncoder.withIndent('  ');

  /// The SARIF schema version this output conforms to.
  static const String schemaVersion = '2.1.0';

  /// The public tool URI carried by the SARIF driver block.
  static const String informationUri = 'https://github.com/IstiN/crap4dart';

  /// Creates a [SarifReporter].
  const SarifReporter();

  /// Renders the SARIF log for [result].
  String renderCheck(GateRunResult result) {
    final failed = [
      for (final gate in result.results)
        if (!gate.passed && !gate.skipped) gate,
    ];
    return _encoder.convert({
      '\$schema': 'https://json.schemastore.org/sarif-$schemaVersion.json',
      'version': schemaVersion,
      'runs': [
        {
          'tool': {
            'driver': {
              'name': 'crap4dart',
              'informationUri': informationUri,
              'rules': [for (final gate in failed) _rule(gate)],
            },
          },
          'results': [
            for (final gate in failed)
              for (final violation in gate.violations) _result(gate, violation),
          ],
        },
      ],
    });
  }

  /// The rule describing one gate: its id and summary.
  Map<String, Object?> _rule(GateResult gate) => {
        'id': gate.gateId,
        'shortDescription': {'text': 'crap4dart gate `${gate.gateId}`'},
        if (gate.summary != null) 'fullDescription': {'text': gate.summary},
      };

  /// One violation as a SARIF result, with its secondary locations.
  Map<String, Object?> _result(GateResult gate, GateViolation violation) => {
        'ruleId': gate.gateId,
        'level': gate.warning ? 'warning' : 'error',
        'message': {'text': violation.message},
        'locations': [
          _location(violation.file, violation.line),
        ],
        if (violation.related.isNotEmpty)
          'relatedLocations': [
            for (var i = 0; i < violation.related.length; i++)
              {
                'id': i + 1,
                ..._location(
                  violation.related[i].file,
                  violation.related[i].line,
                ),
              },
          ],
      };

  /// A SARIF location for one file/line pointer (no region for a
  /// file-level finding).
  Map<String, Object?> _location(String file, int? line) => {
        'physicalLocation': {
          'artifactLocation': {'uri': file},
          if (line != null) 'region': {'startLine': line},
        },
      };
}
