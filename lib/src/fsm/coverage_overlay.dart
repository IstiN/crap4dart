import '../coverage/lcov_parser.dart';
import 'fsm_model.dart';

/// LCOV-backed coverage overlay for the FSM map. Multiple trace files
/// can be registered under distinct path prefixes (one per scanned repo
/// root); anchors are matched by longest prefix.
class FsmCoverageOverlay {
  final List<({String prefix, Map<String, Map<int, int>> files})> _roots = [];

  /// Whether any trace file was registered.
  bool get hasData => _roots.isNotEmpty;

  /// Registered prefixes (for reporting).
  List<String> get prefixes => _roots.map((r) => r.prefix).toList();

  /// Registers parsed LCOV [content] under [prefix] ('' for a plain
  /// single-project run where anchors are already project-relative).
  /// [projectRoot] (absolute) strips absolute `SF:` paths to
  /// project-relative ones.
  void addLcov(String prefix, String content, {String? projectRoot}) {
    final files = <String, Map<int, int>>{};
    for (final file in LcovParser(projectRoot: projectRoot).parse(content)) {
      files[file.path] = file.lineHits;
    }
    _roots.add((prefix: prefix, files: files));
  }

  /// Hits of [anchor]'s line, or null when no data covers the file/line.
  int? lineHits(FsmAnchor anchor) {
    for (final root in _roots) {
      final rel = _stripPrefix(anchor.file, root.prefix);
      if (rel == null) continue;
      final file = root.files[rel];
      if (file == null) return null;
      return file[anchor.line];
    }
    return null;
  }

  /// Whether the anchor's line was executed (null = unknown).
  bool? lineCovered(FsmAnchor anchor) {
    final hits = lineHits(anchor);
    return hits == null ? null : hits > 0;
  }

  /// State coverage: true = some incoming transition (or any machine
  /// transition for the initial state) is covered; false = data exists
  /// but nothing covering the state was executed; null = unknown.
  bool? stateCovered(FsmMachine machine, String state) {
    final incoming = machine.transitions.where((t) => t.to == state);
    final result = _anyCovered(incoming);
    if (result.$1) return true;
    if (state == machine.initialState) {
      final initialResult = _anyCovered(machine.transitions);
      if (initialResult.$1) return true;
      return (result.$2 || initialResult.$2) ? false : null;
    }
    return result.$2 ? false : null;
  }

  /// (anyCovered, sawAnyData) over [transitions]' anchor lines.
  (bool, bool) _anyCovered(Iterable<FsmTransition> transitions) {
    var sawData = false;
    for (final transition in transitions) {
      final covered = lineCovered(transition.anchor);
      if (covered == true) return (true, true);
      if (covered != null) sawData = true;
    }
    return (false, sawData);
  }

  /// Per-file line stats: (covered, total) DA lines, or null when the
  /// file has no trace data.
  ({int covered, int total})? fileStats(String path) {
    for (final root in _roots) {
      final rel = _stripPrefix(path, root.prefix);
      if (rel == null) continue;
      final file = root.files[rel];
      if (file == null) return null;
      final covered = file.values.where((hits) => hits > 0).length;
      return (covered: covered, total: file.length);
    }
    return null;
  }

  String? _stripPrefix(String path, String prefix) {
    if (prefix.isEmpty) return path;
    final normalized =
        prefix.endsWith('/') || prefix.endsWith(':') ? prefix : '$prefix/';
    if (!path.startsWith(normalized)) return null;
    return path.substring(normalized.length);
  }
}
