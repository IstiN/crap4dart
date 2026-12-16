import 'structure_extractor.dart';

/// One strongly connected component with more than one file (an import
/// cycle group), files sorted by path.
typedef ImportCycle = ({int size, List<String> files});

/// Iterative Tarjan SCC over the import graph. Reports only components
/// with size > 1 (real cycles), sorted by descending size.
class ImportCycles {
  /// Computes all cycle groups of [graph].
  List<ImportCycle> compute(StructureGraph graph) {
    var index = 0;
    final indices = <String, int>{};
    final lowlink = <String, int>{};
    final onStack = <String, bool>{};
    final stack = <String>[];
    final groups = <ImportCycle>[];
    for (final file in graph.nodes.keys) {
      if (indices.containsKey(file)) continue;
      _strongConnect(
          file, graph, () => index++, indices, lowlink, onStack, stack, groups);
    }
    groups.sort((a, b) => b.size.compareTo(a.size));
    return groups;
  }

  void _strongConnect(
    String root,
    StructureGraph graph,
    int Function() nextIndex,
    Map<String, int> indices,
    Map<String, int> lowlink,
    Map<String, bool> onStack,
    List<String> stack,
    List<ImportCycle> groups,
  ) {
    // Explicit DFS stack: (file, dependency iterator index) — recursion
    // on thousands of files could overflow the call stack.
    final work = <(String, int)>[(root, 0)];
    while (work.isNotEmpty) {
      final frame = work.removeLast();
      final file = frame.$1;
      final depIndex = frame.$2;
      if (depIndex == 0) {
        indices[file] = nextIndex();
        lowlink[file] = indices[file]!;
        stack.add(file);
        onStack[file] = true;
      }
      final deps = graph.nodes[file]!.dependencies.toList();
      var recursed = false;
      for (var i = depIndex; i < deps.length; i++) {
        final dep = deps[i];
        if (!indices.containsKey(dep)) {
          work.add((file, i + 1));
          work.add((dep, 0));
          recursed = true;
          break;
        }
        if (onStack[dep] == true) {
          lowlink[file] = _min(lowlink[file]!, indices[dep]!);
        }
      }
      if (recursed) continue;
      _finishNode(file, indices, lowlink, onStack, stack, groups, work);
    }
  }

  void _finishNode(
    String file,
    Map<String, int> indices,
    Map<String, int> lowlink,
    Map<String, bool> onStack,
    List<String> stack,
    List<ImportCycle> groups,
    List<(String, int)> work,
  ) {
    if (work.isNotEmpty) {
      final parent = work.last.$1;
      lowlink[parent] = _min(lowlink[parent]!, lowlink[file]!);
    }
    if (lowlink[file] != indices[file]) return;
    final members = <String>[];
    while (stack.isNotEmpty) {
      final member = stack.removeLast();
      onStack[member] = false;
      members.add(member);
      if (member == file) break;
    }
    if (members.length > 1) {
      groups.add((size: members.length, files: members..sort()));
    }
  }

  int _min(int a, int b) => a < b ? a : b;
}
