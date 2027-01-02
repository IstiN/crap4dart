/// A prose line of [count] distinct words starting at [start].
String words(int start, int count) => [
      for (var i = start; i < start + count; i++) 'word$i',
    ].join(' ');

/// [text] with the positions in [edits] replaced by other words.
String changedWords(String text, List<int> edits) {
  final words = text.split(' ');
  for (final edit in edits) {
    words[edit] = 'replaced$edit';
  }
  return words.join(' ');
}
