import 'dart:io';
import 'dart:math';

import 'package:glob/glob.dart';
import 'package:path/path.dart' as p;

import 'shingles.dart';
import 'similarity_profile.dart';

/// The strongest pair metrics of one file: best Jaccard and
/// containment across all pairs it participates in.
typedef SimilarityMetrics = ({double jaccard, double containment});

/// One analyzed file: its (project-relative) path and shingle set.
class SimilarityFile {
  /// Project-relative path.
  final String path;

  /// The file's shingle hash set (empty when below the shingle floor).
  final Set<int> shingles;

  /// Creates a [SimilarityFile].
  const SimilarityFile({required this.path, required this.shingles});

  @override
  String toString() => path;
}

/// A pair of files whose similarity crosses at least one threshold.
class SimilarityPair {
  /// First file (path), lexicographically before [b].
  final String a;

  /// Second file (path).
  final String b;

  /// Jaccard similarity of the pair's shingle sets.
  final double jaccard;

  /// Containment of the smaller set in the larger one.
  final double containment;

  /// Creates a [SimilarityPair].
  const SimilarityPair({
    required this.a,
    required this.b,
    required this.jaccard,
    required this.containment,
  });

  @override
  String toString() => '$a <-> $b (jaccard ${jaccard.toStringAsFixed(2)}, '
      'containment ${containment.toStringAsFixed(2)})';
}

/// How threshold-crossing pairs are merged into clusters.
enum SimilarityClusterMode {
  /// Transitive merge (union-find): `A~B` and `B~C` put A and C in one
  /// cluster even when A and C are unrelated.
  chain('chain'),

  /// Star merge: a cluster only takes a new member through its
  /// representative, so no two members of a cluster need to resemble
  /// each other. Each member does match the representative.
  star('star');

  /// The persisted `cluster_mode:` spelling of this mode.
  final String value;

  const SimilarityClusterMode(this.value);

  /// Parses a `cluster_mode:` config value, `null` when unrecognized.
  static SimilarityClusterMode? tryParse(String value) {
    for (final mode in values) {
      if (mode.value == value) return mode;
    }
    return null;
  }
}

/// A group of similar files: its members and the representative the
/// star mode attaches them through.
typedef _ClusterGroup = ({String representative, List<String> members});

/// A connected group of similar files.
class SimilarityCluster {
  /// Member paths, sorted.
  final List<String> files;

  /// The member the cluster is built around: the file with the most
  /// threshold-crossing pairs (ties broken by path), and in star mode
  /// the file every member matches.
  final String representative;

  /// The threshold-crossing pairs inside the cluster.
  final List<SimilarityPair> pairs;

  /// Creates a [SimilarityCluster].
  const SimilarityCluster({
    required this.files,
    required this.representative,
    required this.pairs,
  });

  @override
  String toString() => '${files.length} files (${files.first}…)';
}

/// The outcome of a similarity scan.
class SimilarityReport {
  /// Number of files read and analyzed.
  final int scanned;

  /// Files skipped for carrying fewer shingles than the floor.
  final int skipped;

  /// Threshold-crossing pairs, sorted by Jaccard descending.
  final List<SimilarityPair> pairs;

  /// Clusters (groups of ≥ 2 files), largest first.
  final List<SimilarityCluster> clusters;

  /// Creates a [SimilarityReport].
  const SimilarityReport({
    required this.scanned,
    required this.skipped,
    required this.pairs,
    required this.clusters,
  });

  /// The paths inside all clusters.
  Iterable<String> get clusteredPaths => clusters.expand((c) => c.files);

  /// Whether nothing crossed the thresholds.
  bool get clean => pairs.isEmpty;

  /// The strongest pair metrics [path] participates in, or `null`.
  SimilarityMetrics? metricsFor(String path) {
    SimilarityMetrics? best;
    for (final pair in pairs) {
      if (pair.a != path && pair.b != path) continue;
      final candidate = (
        jaccard: pair.jaccard,
        containment: pair.containment,
      );
      if (best == null || candidate.jaccard > best.jaccard) {
        best = candidate;
      }
    }
    return best;
  }
}

/// The scan scope matched more files than [SimilarityAnalyzer
/// .maxScanFiles]; thrown instead of exhausting memory on the shingle
/// index. Narrows the gate's `include`/`dirs` or extends its
/// `exclude`.
class SimilarityScanTooLargeException implements Exception {
  /// Number of files the scope matched.
  final int matched;

  /// The ceiling that was exceeded.
  final int max;

  /// Creates a [SimilarityScanTooLargeException].
  const SimilarityScanTooLargeException(this.matched, this.max);

  @override
  String toString() =>
      'similarity scan scope matches $matched files, above the $max-file '
      'safety cap: narrow `include`/`dirs` or extend `exclude`';
}

/// Union-find over analyzed file indices.
class _UnionFind {
  final Map<String, String> _parent = {};

  void add(String item) => _parent[item] = item;

  void union(String a, String b) {
    final ra = _find(a);
    final rb = _find(b);
    if (ra != rb) _parent[rb] = ra;
  }

  String _find(String item) {
    var root = item;
    while (_parent[root] != root) {
      root = _parent[root]!;
    }
    // Path compression.
    while (_parent[item] != root) {
      final next = _parent[item]!;
      _parent[item] = root;
      item = next;
    }
    return root;
  }
}

/// Scans directories for text files and clusters near-duplicate
/// content by shingle similarity.
class SimilarityAnalyzer {
  /// Hard ceiling on the number of files one scan analyzes. Beyond
  /// this the scan is almost certainly an over-broad `include`/`dirs`
  /// scope (vendored checkouts, generated corpora) that would exhaust
  /// memory on the shingle index; [analyze] throws
  /// [SimilarityScanTooLargeException] instead of crashing the whole
  /// check run.
  static const int maxScanFiles = 20000;

  /// Creates a [SimilarityAnalyzer].
  const SimilarityAnalyzer();

  /// Whether [path] matches any compiled glob.
  static bool _matchesAny(List<Glob> globs, String path) =>
      globs.any((glob) => glob.matches(path));

  /// The path of [absolute] relative to the project root.
  static String _relative(Directory root, String absolute) =>
      p.relative(absolute, from: root.path);

  /// All pairs crossing either threshold, strongest first.
  ///
  /// Candidate generation is exact prefix filtering (the PPJoin idea):
  /// shingles are ordered rarest-first, and a file only indexes the
  /// prefix a matching partner cannot fully miss — its length comes
  /// from the thresholds themselves. Boilerplate shingles sink into the
  /// suffix and never generate candidates, while no pair that could
  /// cross a threshold is lost (the naive all-pairs loop is quadratic in
  /// the file count and made large trees effectively hang,
  /// IstiN/crap4dart#34). Surviving pairs are then verified exactly:
  /// shared shingles are counted with an early exit once fewer than the
  /// required overlap remain reachable.
  static List<SimilarityPair> _pairsOverThresholds(
    List<SimilarityFile> files,
    double jaccardThreshold,
    double containmentThreshold,
  ) {
    final pairs = <SimilarityPair>[];
    for (final (a, b) in _candidates(
      files,
      jaccardThreshold,
      containmentThreshold,
    )) {
      final pair = _verifiedPair(
        files[a],
        files[b],
        jaccardThreshold,
        containmentThreshold,
      );
      if (pair != null) pairs.add(pair);
    }
    pairs.sort((x, y) => y.jaccard.compareTo(x.jaccard));
    return pairs;
  }

  /// The pair of two files when it crosses a threshold, `null` when it
  /// does not. Shared shingles are counted once, with an early exit
  /// against the overlap the looser of the two thresholds needs.
  static SimilarityPair? _verifiedPair(
    SimilarityFile x,
    SimilarityFile y,
    double jaccardThreshold,
    double containmentThreshold,
  ) {
    final a = x.path.compareTo(y.path) <= 0 ? x : y;
    final b = identical(a, x) ? y : x;
    final smaller = min(a.shingles.length, b.shingles.length);
    final shared = sharedCount(
      a.shingles,
      b.shingles,
      need: _minOverlap(smaller, jaccardThreshold, containmentThreshold),
    );
    if (shared < 0) return null;
    final jScore = shared / (a.shingles.length + b.shingles.length - shared);
    final cScore = shared / smaller;
    if (jScore < jaccardThreshold && cScore < containmentThreshold) {
      return null;
    }
    return SimilarityPair(
        a: a.path, b: b.path, jaccard: jScore, containment: cScore);
  }

  /// Candidate pairs of file indices, smaller file first.
  ///
  /// Files are processed in increasing shingle-count order; each probes
  /// its *whole* shingle set against the prefixes indexed so far, then
  /// indexes its own prefix. A pair can only be reported when the
  /// smaller file's prefix meets the larger file's set (the
  /// prefix-filter theorem), so the probe finds every qualifying pair.
  static Iterable<(int, int)> _candidates(
    List<SimilarityFile> files,
    double jaccardThreshold,
    double containmentThreshold,
  ) sync* {
    final frequencies = _frequencies(files);
    final index = <int, List<int>>{};
    final emitted = <int>{};
    final width = files.length;
    for (final file in _sizeOrder(files)) {
      final rarestFirst = _rarestFirst(files[file].shingles, frequencies);
      for (final hash in rarestFirst) {
        for (final other in index[hash] ?? const <int>[]) {
          if (emitted.add(other * width + file)) yield (other, file);
        }
      }
      final prefix = _prefixLength(
        rarestFirst.length,
        jaccardThreshold,
        containmentThreshold,
      );
      for (final hash in rarestFirst.take(prefix)) {
        index.putIfAbsent(hash, () => []).add(file);
      }
    }
  }

  /// Shingle hash → number of files containing it.
  static Map<int, int> _frequencies(List<SimilarityFile> files) {
    final frequencies = <int, int>{};
    for (final file in files) {
      for (final hash in file.shingles) {
        frequencies[hash] = (frequencies[hash] ?? 0) + 1;
      }
    }
    return frequencies;
  }

  /// File indices by increasing shingle count (ties by index): the order
  /// the prefix filter needs, since a prefix only has to be indexed by
  /// the *smaller* side of a pair.
  static List<int> _sizeOrder(List<SimilarityFile> files) {
    final order = [for (var i = 0; i < files.length; i++) i];
    order.sort((a, b) {
      final bySize =
          files[a].shingles.length.compareTo(files[b].shingles.length);
      return bySize != 0 ? bySize : a.compareTo(b);
    });
    return order;
  }

  /// [shingles] sorted rarest-first: the global frequency order the
  /// prefix filter is defined on (ties by hash, so the order is total
  /// and stable across runs).
  static List<int> _rarestFirst(Set<int> shingles, Map<int, int> frequencies) {
    final ordered = shingles.toList();
    ordered.sort((a, b) {
      final byFrequency = frequencies[a]!.compareTo(frequencies[b]!);
      return byFrequency != 0 ? byFrequency : a.compareTo(b);
    });
    return ordered;
  }

  /// The number of shingles two files must share at least for either
  /// threshold to be still reachable, given the smaller set's [size]:
  /// Jaccard counts the union, which is at least twice the smaller set,
  /// so it needs `2·t/(1+t)` of it; containment needs `t` of it.
  static int _minOverlap(int size, double jaccard, double containment) {
    if (size == 0) return 0;
    final byJaccard = 2 * jaccard * size / (1 + jaccard);
    final byContainment = containment * size;
    final needed = min(byJaccard, byContainment).ceil();
    return needed.clamp(1, size);
  }

  /// The prefix of a set of [size] shingles a matching partner cannot
  /// fully miss: one more than the number of shingles it may fail to
  /// share (the prefix-filter theorem).
  static int _prefixLength(int size, double jaccard, double containment) =>
      size - _minOverlap(size, jaccard, containment) + 1;

  /// Clusters of the threshold-crossing pairs, largest first: merged
  /// transitively ([SimilarityClusterMode.chain]) or around each
  /// cluster's representative ([SimilarityClusterMode.star]).
  static List<SimilarityCluster> _clusters(
    List<SimilarityFile> files,
    List<SimilarityPair> pairs,
    SimilarityClusterMode mode,
  ) {
    final groups = mode == SimilarityClusterMode.star
        ? _starGroups(pairs)
        : _chainGroups(files, pairs);
    final clusters = [for (final group in groups) _clusterOf(group, pairs)]
      ..sort((a, b) => b.files.length.compareTo(a.files.length));
    return clusters;
  }

  /// One cluster from a [group]: sorted members, the representative and
  /// the threshold-crossing pairs inside it.
  static SimilarityCluster _clusterOf(
    _ClusterGroup group,
    List<SimilarityPair> pairs,
  ) {
    final members = {...group.members};
    return SimilarityCluster(
      representative: group.representative,
      files: group.members..sort(),
      pairs: [
        for (final pair in pairs)
          if (members.contains(pair.a) && members.contains(pair.b)) pair,
      ],
    );
  }

  /// Transitive groups (union-find) of the pairs; the representative is
  /// the member with the most pairs.
  static List<_ClusterGroup> _chainGroups(
    List<SimilarityFile> files,
    List<SimilarityPair> pairs,
  ) {
    final union = _UnionFind();
    for (final file in files) {
      union.add(file.path);
    }
    for (final pair in pairs) {
      union.union(pair.a, pair.b);
    }
    final groups = <String, List<String>>{};
    for (final file in files) {
      groups.putIfAbsent(union._find(file.path), () => []).add(file.path);
    }
    final degrees = _degrees(pairs);
    return [
      for (final members in groups.values)
        if (members.length > 1)
          (
            representative: _strongest(members, degrees),
            members: members,
          ),
    ];
  }

  /// Greedy star groups: pairs are visited strongest-first, a file joins
  /// a cluster only through that cluster's representative, and two
  /// clusters are never merged — so every member matches the
  /// representative (fastscan's `dedup` default since 0.7.0).
  static List<_ClusterGroup> _starGroups(List<SimilarityPair> pairs) {
    final degrees = _degrees(pairs);
    final centerOf = <String, String>{};
    final members = <String, List<String>>{};
    for (final pair in _strongestFirst(pairs)) {
      _starAttach(pair, degrees, centerOf, members);
    }
    return [
      for (final entry in members.entries)
        if (entry.value.length > 1)
          (representative: entry.key, members: entry.value),
    ];
  }

  /// Attaches one crossing [pair] to the star groups, when its shape
  /// allows it: two clusters never merge, and only a representative
  /// takes a new member.
  static void _starAttach(
    SimilarityPair pair,
    Map<String, int> degrees,
    Map<String, String> centerOf,
    Map<String, List<String>> members,
  ) {
    final centerA = centerOf[pair.a];
    final centerB = centerOf[pair.b];
    if (centerA != null && centerB != null) return;
    final anchored = _starAnchored(pair, centerA, centerB, degrees);
    if (anchored == null) return;
    _attach(anchored.center, anchored.member, centerOf, members);
  }

  /// The center a [pair] attaches through and the member it adds, or
  /// null when it attaches nothing: the pair either joins two existing
  /// clusters, or its attached side is only a member.
  static ({String center, String member})? _starAnchored(
    SimilarityPair pair,
    String? centerA,
    String? centerB,
    Map<String, int> degrees,
  ) {
    if (centerA == null && centerB == null) {
      final center = _stronger(pair.a, pair.b, degrees);
      return (
        center: center,
        member: center == pair.a ? pair.b : pair.a,
      );
    }
    final center = centerA ?? centerB!;
    final known = centerA != null ? pair.a : pair.b;
    if (known != center) return null;
    return (center: center, member: known == pair.a ? pair.b : pair.a);
  }

  /// Registers [other] as a member of [center]'s cluster.
  static void _attach(
    String center,
    String other,
    Map<String, String> centerOf,
    Map<String, List<String>> members,
  ) {
    centerOf[center] = center;
    centerOf[other] = center;
    members.putIfAbsent(center, () => [center]).add(other);
  }

  /// Number of crossing pairs each file participates in.
  static Map<String, int> _degrees(List<SimilarityPair> pairs) {
    final degrees = <String, int>{};
    for (final pair in pairs) {
      degrees[pair.a] = (degrees[pair.a] ?? 0) + 1;
      degrees[pair.b] = (degrees[pair.b] ?? 0) + 1;
    }
    return degrees;
  }

  /// The [members] file with the most pairs (ties: lexicographically
  /// first).
  static String _strongest(List<String> members, Map<String, int> degrees) {
    var best = members.first;
    for (final member in members.skip(1)) {
      final byDegree = (degrees[member] ?? 0).compareTo(degrees[best] ?? 0);
      if (byDegree > 0 || (byDegree == 0 && member.compareTo(best) < 0)) {
        best = member;
      }
    }
    return best;
  }

  /// The stronger endpoint of a pair: more pairs wins, ties go to the
  /// lexicographically first path.
  static String _stronger(String a, String b, Map<String, int> degrees) =>
      _strongest([a, b], degrees);

  /// [pairs] strongest first, ties broken by path so grouping is
  /// deterministic.
  static List<SimilarityPair> _strongestFirst(List<SimilarityPair> pairs) {
    final ordered = [...pairs];
    ordered.sort((x, y) {
      final byScore = y.jaccard.compareTo(x.jaccard);
      if (byScore != 0) return byScore;
      final byFirst = x.a.compareTo(y.a);
      return byFirst != 0 ? byFirst : x.b.compareTo(y.b);
    });
    return ordered;
  }

  /// Analyzes [dirs] (project-relative, recursive) under [root],
  /// keeping files matching [include] and dropping [exclude] globs.
  ///
  /// Files with fewer than [minShingles] shingles are skipped — tiny
  /// files carry no reliable signal. Pairs cross when Jaccard ≥
  /// [jaccardThreshold] OR containment ≥ [containmentThreshold], and
  /// merge into clusters according to [clusterMode].
  SimilarityReport analyze(
    Directory root, {
    required List<String> dirs,
    required List<String> include,
    required List<String> exclude,
    required double jaccardThreshold,
    required double containmentThreshold,
    required int minShingles,
    SimilarityClusterMode clusterMode = SimilarityClusterMode.chain,
  }) {
    final files = _collect(
      root,
      dirs,
      [for (final pattern in include) Glob(pattern)],
      [for (final pattern in exclude) Glob(pattern)],
    );
    if (files.length > maxScanFiles) {
      throw SimilarityScanTooLargeException(files.length, maxScanFiles);
    }
    final analyzed = <SimilarityFile>[];
    var skipped = 0;
    for (final entry in files) {
      final shingles = shinglesFor(
        entry.readAsStringSync(),
        SimilarityProfiles.profileFor(entry.path),
      );
      if (shingles.length < minShingles) {
        skipped++;
        continue;
      }
      analyzed.add(SimilarityFile(
        path: _relative(root, entry.path),
        shingles: shingles,
      ));
    }
    final pairs = _pairsOverThresholds(
      analyzed,
      jaccardThreshold,
      containmentThreshold,
    );
    return SimilarityReport(
      scanned: analyzed.length,
      skipped: skipped,
      pairs: pairs,
      clusters: _clusters(analyzed, pairs, clusterMode),
    );
  }

  /// Non-excluded files matching [include] under [dirs], sorted by
  /// project-relative path.
  List<File> _collect(
    Directory root,
    List<String> dirs,
    List<Glob> include,
    List<Glob> exclude,
  ) {
    final collected = <File>[];
    for (final dir in dirs) {
      final directory = Directory(
        p.isAbsolute(dir) ? dir : p.join(root.path, dir),
      );
      if (!directory.existsSync()) continue;
      for (final entity in directory.listSync(recursive: true)) {
        if (entity is! File) continue;
        final relative = _relative(root, entity.path);
        if (!_matchesAny(include, relative)) continue;
        if (_matchesAny(exclude, relative)) continue;
        collected.add(entity);
      }
    }
    collected.sort(
      (a, b) => _relative(root, a.path).compareTo(_relative(root, b.path)),
    );
    return collected;
  }
}
