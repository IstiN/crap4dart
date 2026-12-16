import 'package:analyzer/dart/ast/ast.dart';

import '../analysis/dart_parser.dart';

/// Project-wide declaration index used by the FSM extractors: enum
/// constants and the `extends` relation (for resolving bloc state
/// subtypes across files).
class ProjectIndex {
  /// Enum name → constant names.
  final Map<String, List<String>> enumConstants;

  /// Class name → direct superclass name.
  final Map<String, String> superOf;

  ProjectIndex._(this.enumConstants, this.superOf);

  /// Builds the index from parsed units.
  factory ProjectIndex.build(Iterable<ParsedUnit> units) {
    final enums = <String, List<String>>{};
    final supers = <String, String>{};
    for (final parsed in units) {
      for (final declaration in parsed.unit.declarations) {
        if (declaration is EnumDeclaration) {
          enums[declaration.namePart.typeName.lexeme] =
              declaration.body.constants.map((c) => c.name.lexeme).toList();
        } else if (declaration is ClassDeclaration) {
          final superclass = declaration.extendsClause?.superclass;
          if (superclass != null) {
            supers[declaration.namePart.typeName.lexeme] =
                superclass.name.lexeme;
          }
        }
      }
    }
    return ProjectIndex._(enums, supers);
  }

  /// All transitive descendants of [typeName] (excluding itself).
  Set<String> descendantsOf(String typeName) {
    final result = <String>{};
    var changed = true;
    while (changed) {
      changed = false;
      for (final entry in superOf.entries) {
        final parent = entry.value;
        final isDescendant = parent == typeName || result.contains(parent);
        if (isDescendant && result.add(entry.key)) changed = true;
      }
    }
    return result;
  }
}
