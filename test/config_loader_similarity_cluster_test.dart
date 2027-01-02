import 'package:crap4dart/src/config/config_loader.dart';
import 'package:crap4dart/src/similarity/similarity_analyzer.dart';
import 'package:test/test.dart';

void main() {
  const loader = ConfigLoader();

  group('similarity cluster_mode', () {
    test('cluster_mode accepts chain and star only', () {
      expect(
        loader
            .loadString('gates:\n  similarity:\n    cluster_mode: star\n')
            .gates
            .similarity
            .clusterMode,
        SimilarityClusterMode.star,
      );
      expect(
        () => loader.loadString(
          'gates:\n  similarity:\n    cluster_mode: ladder\n',
        ),
        throwsA(
          isA<ConfigException>().having(
            (e) => e.key,
            'key',
            'gates.similarity.cluster_mode',
          ),
        ),
      );
    });
  });
}
