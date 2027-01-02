part of 'duplication_gate.dart';

/// Inclusive-start, exclusive-end token range inside one file.
typedef _TokenRange = ({int start, int end});

/// How one occurrence lines up with the bucket reference: the seed
/// window grown left and right on both sides. `curStart`/`curEnd` are
/// the occurrence's own aligned range, `refStart`/`refEnd` the
/// reference's, and `grownLeft`/`grownRight` how far the occurrence's
/// side reached beyond its seed.
typedef _Alignment = ({
  int fileIndex,
  int curStart,
  int curEnd,
  int grownLeft,
  int grownRight,
  int refStart,
  int refEnd,
});

/// The duplication engine: window indexing, fingerprint verification,
/// maximal-extent clone groups, and the greedy longest-first
/// non-overlapping selection (PMD CPD Match semantics).
class _CloneDetector {
  static const int _base = 0x9e3779b97f4a7c15;

  /// How many matching tokens confirm a resynchronisation across a gap:
  /// short enough for a copied block to keep lining up after an inserted
  /// line, long enough that coincidence inside unrelated code does not.
  static const int _gapAnchorRun = 4;

  static final int _mask = (1 << 64) - 1;

  /// The reporting order: longest clones first, then most occurrences,
  /// then first position.
  static int _byPriority(_CloneGroup a, _CloneGroup b) {
    final byLength = b.tokenCount.compareTo(a.tokenCount);
    if (byLength != 0) return byLength;
    final byOcc = b.occurrences.length.compareTo(a.occurrences.length);
    if (byOcc != 0) return byOcc;
    final firstA = a.occurrences.first;
    final firstB = b.occurrences.first;
    if (firstA.fileIndex != firstB.fileIndex) {
      return firstA.fileIndex.compareTo(firstB.fileIndex);
    }
    return firstA.startToken.compareTo(firstB.startToken);
  }

  /// Detects duplicated windows, marks the involved tokens and returns
  /// the accepted clone groups (longest-first, non-overlapping — the
  /// PMD CPD Match semantics).
  ///
  /// Two passes: the raw pass compares lexemes (Type-1 copy-paste) and
  /// always runs; when `ignore_locals` is enabled a second pass compares
  /// masked values (Type-2 renamed clones). Candidates from both passes
  /// compete in one greedy selection, so a longer renamed clone wins
  /// over the shorter exact copy it contains.
  List<_CloneGroup> detect(
    List<_FileTokens> files,
    DuplicationMatching matching,
  ) {
    final candidates = <_CloneGroup>[];
    if (matching.ignoreLocals) {
      candidates.addAll(
        _collectGroups(files, matching, _rawCodes),
      );
    }
    candidates.addAll(_collectGroups(files, matching, _maskedCodes));

    // Longest clones first, then most occurrences, then position — the
    // selection order that keeps reporting deterministic.
    candidates.sort(_byPriority);
    return _accept(files, candidates);
  }

  /// Greedily accepts non-overlapping groups and marks their tokens.
  List<_CloneGroup> _accept(
    List<_FileTokens> files,
    List<_CloneGroup> candidates,
  ) {
    final accepted = <_CloneGroup>[];
    final taken = <int, List<_TokenRange>>{};
    for (final group in candidates) {
      if (group.occurrences.any(
        (o) => _overlaps(taken[o.fileIndex], o.startToken, o.endToken),
      )) {
        continue;
      }
      for (final o in group.occurrences) {
        taken
            .putIfAbsent(o.fileIndex, () => [])
            .add((start: o.startToken, end: o.endToken));
        final tokens = files[o.fileIndex].tokens;
        for (var i = o.startToken; i < o.endToken; i++) {
          tokens[i].duplicated = true;
        }
      }
      accepted.add(group);
    }
    return accepted;
  }

  /// Whether [start]..[end) overlaps any accepted range of one file.
  bool _overlaps(List<_TokenRange>? ranges, int start, int end) {
    if (ranges == null) return false;
    return ranges.any((r) => start < r.end && r.start < end);
  }

  /// Token codes from the raw lexemes.
  List<int> _rawCodes(List<_NormalizedToken> tokens) =>
      [for (final t in tokens) t.lexeme.hashCode.toUnsigned(64)];

  /// Token codes from the masked (normalized) values.
  List<int> _maskedCodes(List<_NormalizedToken> tokens) =>
      [for (final t in tokens) t.value.hashCode.toUnsigned(64)];

  /// Indexes all valid windows of a single file.
  void _indexFile(
    _FileTokens file,
    int fileIndex,
    DuplicationMatching matching,
    List<int> Function(List<_NormalizedToken>) codeOf,
    Map<int, List<_TokenPos>> occurrences,
  ) {
    final tokens = file.tokens;
    final n = tokens.length;
    if (n < matching.minTokens) return;

    final minTokens = matching.minTokens;
    final minLines = matching.minLines;
    final lines = tokens.map((t) => t.line).toList();
    final codes = codeOf(tokens);
    final pow = _modPow(_base, minTokens - 1);

    var hash = 0;
    for (var i = 0; i < minTokens; i++) {
      hash = ((hash * _base) + codes[i]) & _mask;
    }
    _recordIfValid(occurrences, hash, fileIndex, 0, lines, minTokens, minLines);

    for (var start = 1; start <= n - minTokens; start++) {
      final removed = (codes[start - 1] * pow) & _mask;
      hash = (hash - removed) & _mask;
      hash = ((hash * _base) + codes[start + minTokens - 1]) & _mask;
      _recordIfValid(
        occurrences,
        hash,
        fileIndex,
        start,
        lines,
        minTokens,
        minLines,
      );
    }
  }

  /// Records a window only when it spans at least [minLines] lines.
  void _recordIfValid(
    Map<int, List<_TokenPos>> occurrences,
    int hash,
    int fileIndex,
    int start,
    List<int> lines,
    int minTokens,
    int minLines,
  ) {
    final firstLine = lines[start];
    final lastLine = lines[start + minTokens - 1];
    if (lastLine - firstLine + 1 < minLines) return;
    occurrences.putIfAbsent(hash, () => <_TokenPos>[]).add(
          _TokenPos(fileIndex, start),
        );
  }

  /// Turns the window index into clone-group candidates for one pass.
  ///
  /// Every bucket of at least two window positions becomes one candidate:
  /// the windows are verified against the bucket reference by actual code
  /// equality (Rabin-Karp fingerprints can collide), extended to the
  /// maximal extent all occurrences share, and clipped to the common
  /// token count.
  List<_CloneGroup> _collectGroups(
    List<_FileTokens> files,
    DuplicationMatching matching,
    List<int> Function(List<_NormalizedToken>) codeOf,
  ) {
    final occurrences = <int, List<_TokenPos>>{};
    for (var fileIndex = 0; fileIndex < files.length; fileIndex++) {
      _indexFile(files[fileIndex], fileIndex, matching, codeOf, occurrences);
    }

    final codeCache = <int, List<int>>{
      for (var i = 0; i < files.length; i++) i: codeOf(files[i].tokens),
    };
    final groups = <_CloneGroup>[];
    for (final positions in occurrences.values) {
      if (positions.length < 2) continue;
      final group = _groupFromBucket(files, positions, codeCache, matching);
      if (group != null) groups.add(group);
    }
    return groups;
  }

  /// Builds one candidate clone group from a bucket of window
  /// positions, or null when the bucket holds no real duplicate of at
  /// least [DuplicationMatching.minLines] lines.
  ///
  /// Every verified occurrence is aligned against the bucket reference:
  /// the identical seed window grown left and right, tolerating the gaps
  /// `ignore_gaps` allows. The group then covers the span all
  /// occurrences agree on — the intersection of the aligned reference
  /// ranges — and each occurrence is clipped to it.
  _CloneGroup? _groupFromBucket(
    List<_FileTokens> files,
    List<_TokenPos> positions,
    Map<int, List<int>> codeCache,
    DuplicationMatching matching,
  ) {
    final ref = positions.first;
    final refCodes = codeCache[ref.fileIndex]!;
    final al = <_Alignment>[];
    var seeds = 0;
    for (final pos in positions) {
      final codes = codeCache[pos.fileIndex]!;
      if (!_sameWindow(
        codes,
        pos.tokenIndex,
        refCodes,
        ref.tokenIndex,
        matching.minTokens,
      )) {
        continue; // fingerprint collision, not a real duplicate
      }
      seeds++;
      // The reference cannot be aligned against itself: it would grow
      // over the whole file.
      if (identical(pos, ref)) continue;
      al.add(_align(pos, codes, refCodes, ref.tokenIndex, matching));
    }
    if (seeds < 2) return null;
    return _group(files, ref, al, matching);
  }

  /// The clone group of one verified bucket: the reference range is the
  /// part every alignment reaches, and each occurrence keeps its own
  /// aligned range clipped to the same amount on either side of the
  /// seed.
  _CloneGroup? _group(
    List<_FileTokens> files,
    _TokenPos ref,
    List<_Alignment> alignments,
    DuplicationMatching matching,
  ) {
    final left = alignments.map((a) => ref.tokenIndex - a.refStart).reduce(min);
    final right = alignments
        .map((a) => a.refEnd - (ref.tokenIndex + matching.minTokens))
        .reduce(min);
    final start = ref.tokenIndex - left;
    final end = ref.tokenIndex + matching.minTokens + right;
    final refTokens = files[ref.fileIndex].tokens;
    if (refTokens[end - 1].line - refTokens[start].line + 1 <
        matching.minLines) {
      return null;
    }
    return _CloneGroup([
      _CloneOccurrence(ref.fileIndex, start, end),
      for (final a in alignments)
        _occurrence(a, left, right, matching.minTokens),
    ]);
  }

  /// One occurrence clipped to [left] tokens before and [right] tokens
  /// after its seed: the alignment may reach further (it carries the
  /// gap tokens), the reported range stays comparable to the others.
  _CloneOccurrence _occurrence(
    _Alignment alignment,
    int left,
    int right,
    int minTokens,
  ) {
    final seed = alignment.curStart + alignment.grownLeft;
    return _CloneOccurrence(
      alignment.fileIndex,
      seed - min(alignment.grownLeft, left),
      seed + minTokens + min(alignment.grownRight, right),
    );
  }

  /// Whether the two token windows are equal by code.
  bool _sameWindow(
    List<int> a,
    int aStart,
    List<int> b,
    int bStart,
    int length,
  ) {
    for (var i = 0; i < length; i++) {
      if (a[aStart + i] != b[bStart + i]) return false;
    }
    return true;
  }

  /// Aligns the seed window at [curStart] against the reference seed at
  /// [refStart]: grown left and right while the two token streams match,
  /// skipping up to [DuplicationMatching.ignoreGaps] tokens on one side
  /// where a run of [_gapAnchorRun] matches resumes the alignment.
  _Alignment _align(
    _TokenPos pos,
    List<int> cur,
    List<int> ref,
    int refStart,
    DuplicationMatching matching,
  ) {
    final curStart = pos.tokenIndex;
    final left = _growBackward(cur, curStart, ref, refStart, matching);
    final right = _growForward(
      cur,
      curStart + matching.minTokens,
      ref,
      refStart + matching.minTokens,
      matching,
    );
    return (
      fileIndex: pos.fileIndex,
      curStart: curStart - left.cur,
      curEnd: curStart + matching.minTokens + right.cur,
      grownLeft: left.cur,
      grownRight: right.cur,
      refStart: refStart - left.ref,
      refEnd: refStart + matching.minTokens + right.ref,
    );
  }

  /// Grows a match forward from the two stream positions; returns how
  /// many tokens each side consumed.
  ({int cur, int ref}) _growForward(
    List<int> cur,
    int curStart,
    List<int> ref,
    int refStart,
    DuplicationMatching matching,
  ) {
    var curPos = curStart;
    var refPos = refStart;
    var budget = matching.ignoreGaps;
    while (true) {
      if (curPos < cur.length &&
          refPos < ref.length &&
          cur[curPos] == ref[refPos]) {
        curPos++;
        refPos++;
        continue;
      }
      final shift = _resync(cur, curPos, ref, refPos, budget);
      if (shift == null) break;
      curPos += shift.cur;
      refPos += shift.ref;
      budget -= shift.cur + shift.ref;
    }
    return (cur: curPos - curStart, ref: refPos - refStart);
  }

  /// Grows a match backward from the two stream positions; returns how
  /// many tokens each side consumed.
  ({int cur, int ref}) _growBackward(
    List<int> cur,
    int curStart,
    List<int> ref,
    int refStart,
    DuplicationMatching matching,
  ) {
    var curPos = curStart;
    var refPos = refStart;
    var budget = matching.ignoreGaps;
    while (true) {
      if (curPos > 0 && refPos > 0 && cur[curPos - 1] == ref[refPos - 1]) {
        curPos--;
        refPos--;
        continue;
      }
      final shift = _resyncBackward(cur, curPos, ref, refPos, budget);
      if (shift == null) break;
      curPos -= shift.cur;
      refPos -= shift.ref;
      budget -= shift.cur + shift.ref;
    }
    return (cur: curStart - curPos, ref: refStart - refPos);
  }

  /// The smallest gap in either stream that resumes a matching run, or
  /// null when no alignment resumes within [budget].
  ({int cur, int ref})? _resync(
    List<int> cur,
    int curPos,
    List<int> ref,
    int refPos,
    int budget,
  ) {
    for (var skip = 1; skip <= budget; skip++) {
      if (_anchored(cur, curPos + skip, ref, refPos)) {
        return (cur: skip, ref: 0);
      }
      if (_anchored(cur, curPos, ref, refPos + skip)) {
        return (cur: 0, ref: skip);
      }
    }
    return null;
  }

  /// Mirror of [_resync] for backward growth: the gap sits before the
  /// current positions.
  ({int cur, int ref})? _resyncBackward(
    List<int> cur,
    int curPos,
    List<int> ref,
    int refPos,
    int budget,
  ) {
    for (var skip = 1; skip <= budget; skip++) {
      if (_anchored(
          cur, curPos - skip - _gapAnchorRun, ref, refPos - _gapAnchorRun)) {
        return (cur: skip, ref: 0);
      }
      if (_anchored(
          cur, curPos - _gapAnchorRun, ref, refPos - skip - _gapAnchorRun)) {
        return (cur: 0, ref: skip);
      }
    }
    return null;
  }

  /// Whether [_gapAnchorRun] tokens match from the two positions — the
  /// confirmation a resumed alignment needs, so a coincidence inside
  /// unrelated code does not swallow the rest of a file.
  bool _anchored(List<int> cur, int curPos, List<int> ref, int refPos) {
    if (curPos < 0 ||
        refPos < 0 ||
        curPos + _gapAnchorRun > cur.length ||
        refPos + _gapAnchorRun > ref.length) {
      return false;
    }
    for (var i = 0; i < _gapAnchorRun; i++) {
      if (cur[curPos + i] != ref[refPos + i]) return false;
    }
    return true;
  }

  /// Computes `base^exp mod 2^64`.
  int _modPow(int base, int exp) {
    var result = 1 & _mask;
    var b = base & _mask;
    var e = exp;
    while (e > 0) {
      if (e & 1 == 1) result = (result * b) & _mask;
      b = (b * b) & _mask;
      e >>= 1;
    }
    return result;
  }
}
