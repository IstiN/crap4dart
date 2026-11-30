import 'dart:io';

import 'gate_test_utils.dart';

/// Parent library of the shared part-group fixture.
const parentContent = 'library family;\n'
    "part 'parts/leaf.dart';\n"
    'class Family {}\n';

/// The leaf part of the shared part-group fixture.
const leafContent = "part of '../family.dart';\n"
    'class Leaf {}\n';

/// loc config with the per-file limit and aggregation on.
const aggregateYaml =
    'gates:\n  loc:\n    max_lines: 100\n    is_aggregate_parts: true\n';

/// loc config with the per-file limit and aggregation off (default).
const perFileYaml = 'gates:\n  loc:\n    max_lines: 100\n';

/// Writes the two-file fixture: `lib/family.dart` + `lib/parts/leaf.dart`.
/// Returns the source-relative paths of both files.
List<String> writePartFixture(Directory root) {
  writeFile(root, 'lib/family.dart', parentContent);
  writeFile(root, 'lib/parts/leaf.dart', leafContent);
  return ['lib/family.dart', 'lib/parts/leaf.dart'];
}

/// [count] filler comment lines.
String fillerLines(int count) => List.filled(count, '// filler\n').join();
