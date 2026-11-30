import 'dart:io';

import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;

/// One parent library and the part files it pulls in.
///
/// Dart's unit of compilation and privacy is the library, not the file: a
/// `part` group shares one private scope, so a parent library split into
/// parts stays one logical unit regardless of how many files it spans.
class PartFamily {
  /// Path of the parent library (as given to [PartFamilies.of]).
  final String parent;

  /// Part files in input order, all depths.
  final List<String> parts;

  /// 1-based line of the parent's first `part` directive; violations of
  /// the aggregate point here so diff mode attributes them to the parent.
  final int firstPartLine;

  /// Creates a family for [parent] with its [parts].
  const PartFamily({
    required this.parent,
    required this.parts,
    required this.firstPartLine,
  });
}

/// Groups scanned files into part families.
///
/// Edges come from both directions so enhanced-parts chains group even when
/// a part file's own `part` directives make it fail classic parsing:
/// - the parent's `part 'x.dart'` directives claim their files;
/// - every file's `part of 'y.dart'` points back at its owner.
///
/// Groups are built with union-find over those edges, restricted to files
/// in the scanned set. A cluster without any member declaring `part`
/// directives (an orphan `part of` whose parent is outside the set) is not
/// a family — those files stay standalone units. Files that fail to read
/// or parse still contribute the directives the recovered unit carries.
abstract final class PartFamilies {
  /// Builds the families for [paths]. Returns family per parent, keyed by
  /// the normalized absolute parent path (`_key`), restricted to clusters
  /// with at least two members.
  static Map<String, PartFamily> of(Iterable<String> paths) {
    final originals = <String, String>{
      for (final path in paths) _key(path): path,
    };
    final scanned = <String, _Directives>{
      for (final key in originals.keys) key: _scan(originals[key]!),
    };
    final parentOf = _unionEdges(scanned);
    final members = <String, List<String>>{};
    for (final key in originals.keys) {
      (members[_rootOf(parentOf, key)] ??= []).add(originals[key]!);
    }
    final families = <String, PartFamily>{};
    for (final group in members.values) {
      final family = _familyFor(group, scanned);
      if (family != null) families[_key(family.parent)] = family;
    }
    return families;
  }

  /// Union-find over both edge kinds; returns child -> parent links.
  static Map<String, String> _unionEdges(Map<String, _Directives> scanned) {
    final parentOf = <String, String>{};
    for (final entry in scanned.entries) {
      for (final target in entry.value.partTargets) {
        _union(parentOf, entry.key, target);
      }
      final owner = entry.value.partOfTarget;
      if (owner != null) _union(parentOf, entry.key, owner);
    }
    return parentOf;
  }

  static String _rootOf(Map<String, String> parentOf, String key) {
    var root = key;
    while (parentOf[root] != null) {
      root = parentOf[root]!;
    }
    return root;
  }

  static void _union(Map<String, String> parentOf, String a, String b) {
    final ra = _rootOf(parentOf, a);
    final rb = _rootOf(parentOf, b);
    if (ra != rb) parentOf[rb] = ra;
  }

  /// Builds the family for a cluster, or `null` when the cluster has no
  /// member declaring `part` directives (standalone units only).
  static PartFamily? _familyFor(
    List<String> pathsInGroup,
    Map<String, _Directives> scanned,
  ) {
    if (pathsInGroup.length < 2) return null;
    String? parent;
    for (final path in pathsInGroup) {
      if (scanned[_key(path)]!.partTargets.isNotEmpty) {
        parent = path;
        break;
      }
    }
    if (parent == null) return null;
    final firstPartLine = scanned[_key(parent)]!.firstPartLine;
    return PartFamily(
      parent: parent,
      parts: [
        for (final path in pathsInGroup)
          if (path != parent) path,
      ],
      firstPartLine: firstPartLine > 0 ? firstPartLine : 1,
    );
  }

  static String _key(String path) => p.normalize(p.absolute(path));

  /// Extracts resolved `part` targets and the resolved `part of` owner.
  /// Returns an empty scan for unreadable files.
  static _Directives _scan(String path) {
    String content;
    try {
      content = File(path).readAsStringSync();
    } on IOException {
      return const _Directives();
    }
    ParseStringResult result;
    try {
      result = parseString(
        content: content,
        path: path,
        throwIfDiagnostics: false,
      );
    } on ArgumentError {
      return const _Directives();
    }
    return _directivesOf(result, p.dirname(p.absolute(path)));
  }

  /// Walks the parsed directives, resolving string URIs against [dir].
  static _Directives _directivesOf(ParseStringResult result, String dir) {
    final partTargets = <String>[];
    var firstPartLine = 0;
    String? partOfTarget;
    for (final directive in result.unit.directives) {
      if (directive is PartDirective) {
        final target = _resolveUri(dir, directive.uri);
        if (target == null) continue;
        partTargets.add(target);
        if (firstPartLine == 0) {
          firstPartLine =
              result.lineInfo.getLocation(directive.uri.offset).lineNumber;
        }
      } else if (directive is PartOfDirective) {
        final uri = directive.uri;
        if (uri != null) partOfTarget = _resolveUri(dir, uri);
      }
    }
    return _Directives(
      partTargets: partTargets,
      partOfTarget: partOfTarget,
      firstPartLine: firstPartLine,
    );
  }

  /// Resolves a directive URI string against [dir]; `null` when the
  /// literal is not a plain string.
  static String? _resolveUri(String dir, StringLiteral literal) {
    final raw = _stringLiteral(literal);
    if (raw == null) return null;
    return _key(p.join(dir, raw));
  }
}

class _Directives {
  final List<String> partTargets;
  final String? partOfTarget;
  final int firstPartLine;

  const _Directives({
    this.partTargets = const [],
    this.partOfTarget,
    this.firstPartLine = 0,
  });
}

String? _stringLiteral(StringLiteral literal) {
  if (literal is SimpleStringLiteral) return literal.stringValue;
  if (literal is AdjacentStrings) {
    final buffer = StringBuffer();
    for (final string in literal.strings) {
      final value = _stringLiteral(string);
      if (value == null) return null;
      buffer.write(value);
    }
    return buffer.toString();
  }
  return null;
}
