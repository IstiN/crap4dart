import 'dart:io';
import 'dart:math';

import 'package:crap4dart/src/similarity/shingles.dart';
import 'package:crap4dart/src/similarity/similarity_analyzer.dart';
import 'package:crap4dart/src/similarity/similarity_profile.dart';
import 'package:test/test.dart';

/// The exact prefix filter must never lose a pair a brute-force all-pairs
/// scan would report, and must not choke when boilerplate is everywhere.
/// Brute-force pair set from the public shingle math.
Set<String> _bruteForce(
  Directory root, {
  required double jaccard,
  required double containment,
  required int minShingles,
}) {
  final files = <String, Set<int>>{};
  for (final entity in root.listSync()) {
    if (entity is! File) continue;
    final shingles = shinglesFor(
      entity.readAsStringSync(),
      SimilarityProfiles.profileFor(entity.path),
    );
    if (shingles.length >= minShingles) {
      files[entity.uri.pathSegments.last] = shingles;
    }
  }
  final names = files.keys.toList()..sort();
  final pairs = <String>{};
  for (var i = 0; i < names.length; i++) {
    for (var j = i + 1; j < names.length; j++) {
      final a = files[names[i]]!;
      final b = files[names[j]]!;
      if (_score(a, b, jaccard, containment)) {
        pairs.add('${names[i]}|${names[j]}');
      }
    }
  }
  return pairs;
}

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('sim_prune_'));
  tearDown(() => root.deleteSync(recursive: true));

  SimilarityReport analyze({
    double jaccard = 0.5,
    double containment = 0.85,
    int minShingles = 5,
  }) =>
      const SimilarityAnalyzer().analyze(
        root,
        dirs: ['.'],
        include: const ['**/*.md'],
        exclude: const [],
        jaccardThreshold: jaccard,
        containmentThreshold: containment,
        minShingles: minShingles,
      );

  test('prefix pruning matches brute force on a mixed corpus', () {
    final random = Random(20260102);
    final vocabulary = [
      for (var i = 0; i < 60; i++) 'word$i',
    ];
    String sentence(int length) => [
          for (var i = 0; i < length; i++)
            vocabulary[random.nextInt(vocabulary.length)],
        ].join(' ');
    for (var i = 0; i < 24; i++) {
      File('${root.path}/f$i.md').writeAsStringSync(sentence(40 + i * 3));
    }
    // Planted copies at different distances.
    final base = File('${root.path}/f0.md').readAsStringSync();
    File('${root.path}/copy.md').writeAsStringSync(base);
    File('${root.path}/drift.md').writeAsStringSync('$base word0 word1');
    for (final (jaccard, containment) in [
      (0.8, 0.95),
      (0.5, 0.85),
      (0.3, 0.6),
      (0.1, 0.2),
    ]) {
      final expected = _bruteForce(
        root,
        jaccard: jaccard,
        containment: containment,
        minShingles: 5,
      );
      expect(expected, isNotEmpty);
      final report =
          analyze(jaccard: jaccard, containment: containment, minShingles: 5);
      final found = {for (final p in report.pairs) '${p.a}|${p.b}'};
      expect(found, expected, reason: 'thresholds $jaccard/$containment');
    }
  });

  test('near-duplicates are still paired when boilerplate is everywhere', () {
    // 120 near-identical files: every shared shingle is high-frequency,
    // so a postings-length cutoff would drop the whole corpus.
    final base = [
      for (var i = 0; i < 60; i++) 'boilerplate word number $i here now',
    ].join(' ');
    for (var i = 0; i < 120; i++) {
      File('${root.path}/t$i.md').writeAsStringSync('$base unique$i');
    }
    final report = analyze();
    expect(report.scanned, 120);
    expect(report.pairs, hasLength(120 * 119 ~/ 2));
    expect(report.clusters, hasLength(1));
  });
}

/// Whether two shingle sets cross either threshold.
bool _score(Set<int> a, Set<int> b, double jaccard, double containment) =>
    _jaccard(a, b) >= jaccard || _containment(a, b) >= containment;

/// Jaccard of two shingle sets.
double _jaccard(Set<int> a, Set<int> b) {
  final shared = intersectionCount(a, b);
  return shared / (a.length + b.length - shared);
}

/// Containment of the smaller shingle set in the larger one.
double _containment(Set<int> a, Set<int> b) =>
    intersectionCount(a, b) / min(a.length, b.length);
