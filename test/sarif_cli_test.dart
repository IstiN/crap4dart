import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

import 'cli/cli_test_utils.dart';

void main() {
  group('check --format sarif', () {
    late Directory project;

    setUp(() => project = createCliTestProject());
    tearDown(() => project.deleteSync(recursive: true));

    test('prints a SARIF log for the run', () async {
      writeMiniProject(project, lcov: fullCoverageLcov);
      final result = await runCliInProcess(
        project,
        ['check', '--format', 'sarif', '--only', 'public_docs'],
      );
      final log = jsonDecode(result.stdout) as Map<String, dynamic>;
      expect(log['version'], '2.1.0');
      expect(log['runs'], hasLength(1));
    });

    test('reports violations as SARIF results', () async {
      writeMiniProject(project, lcov: fullCoverageLcov);
      File('${project.path}/lib/undocumented.dart')
          .writeAsStringSync('void undocumented() {}\n');
      final result = await runCliInProcess(
        project,
        ['check', '--format', 'sarif', '--only', 'public_docs'],
      );
      expect(result.exitCode, 2);
      final log = jsonDecode(result.stdout) as Map<String, dynamic>;
      final runs =
          (log['runs'] as List<dynamic>).single as Map<String, dynamic>;
      final violations = runs['results'] as List<dynamic>;
      expect(violations, isNotEmpty);
      expect(violations.first['ruleId'], 'public_docs');
      expect(violations.first['level'], 'error');
    });
  });
}
