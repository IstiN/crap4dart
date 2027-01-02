import 'dart:io';

import 'package:crap4dart/src/similarity/similarity_analyzer.dart';
import 'package:test/test.dart';

import 'similarity_fixtures.dart';
import 'similarity_word_fixtures.dart';

/// Cluster representatives and the `star` cluster mode.
void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('sim_star_'));
  tearDown(() => root.deleteSync(recursive: true));

  SimilarityReport analyze({
    double jaccard = 0.5,
    double containment = 0.85,
    int minShingles = 10,
    SimilarityClusterMode mode = SimilarityClusterMode.chain,
  }) =>
      const SimilarityAnalyzer().analyze(
        root,
        dirs: ['.'],
        include: const ['**/*.md'],
        exclude: const ['.git/**'],
        jaccardThreshold: jaccard,
        containmentThreshold: containment,
        minShingles: minShingles,
        clusterMode: mode,
      );

  test('representative is the member with the most pairs', () {
    File('${root.path}/a.md').writeAsStringSync(proseA);
    File('${root.path}/b.md').writeAsStringSync(proseA);
    File('${root.path}/c.md').writeAsStringSync(proseA);
    final report = analyze();
    // Every member has two pairs — the tie goes to the first path.
    expect(report.clusters.single.representative, 'a.md');
  });
  test('star mode refuses to chain a member through a non-representative', () {
    // a~b, a~d and b~c cross the threshold; a and c do not. Chain merges
    // all four, star keeps c out because it only matches b, a member.
    final a = words(0, 60);
    final b = changedWords(a, [10, 40]);
    final c = changedWords(b, [20, 50]);
    final d = changedWords(a, [15, 45]);
    File('${root.path}/a.md').writeAsStringSync(a);
    File('${root.path}/b.md').writeAsStringSync(b);
    File('${root.path}/c.md').writeAsStringSync(c);
    File('${root.path}/d.md').writeAsStringSync(d);
    final chained = analyze(mode: SimilarityClusterMode.chain);
    expect(chained.pairs, hasLength(3));
    expect(chained.clusters.single.files, ['a.md', 'b.md', 'c.md', 'd.md']);
    final starred = analyze(mode: SimilarityClusterMode.star);
    expect(starred.pairs, hasLength(3));
    expect(starred.clusters.single.files, ['a.md', 'b.md', 'd.md']);
    expect(starred.clusters.single.representative, 'a.md');
    expect(starred.clusteredPaths, isNot(contains('c.md')));
  });
}
