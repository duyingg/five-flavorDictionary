/// Canonical reading data. Offsets use Dart UTF-16 indices in the exact displayed
/// block, before indentation, markers or pronunciation cells are added.
class ReadingBlock {
  const ReadingBlock({required this.id, required this.text, this.heading = ''});
  final String id;
  final String text;
  final String heading;
}

class ReadingAnchor {
  const ReadingAnchor(this.blockId, this.start, this.end);
  final String blockId;
  final int start;
  final int end;
}

enum ReadingBindingOrigin {
  explicit,
  legacyLineAlignment,
  legacyTermMatch,
  unbound
}

class ReadingReference {
  ReadingReference(
      {required this.id,
      required this.text,
      this.heading = '',
      this.term = '',
      Iterable<ReadingAnchor> anchors = const [],
      this.origin = ReadingBindingOrigin.explicit})
      : anchors = List.unmodifiable(anchors);
  final String id;
  final String text;
  final String heading;
  final String term;
  final List<ReadingAnchor> anchors;
  final ReadingBindingOrigin origin;
}

class ReadingDocument {
  ReadingDocument(
      {required this.id,
      required Iterable<ReadingBlock> blocks,
      Iterable<ReadingReference> notes = const [],
      Iterable<ReadingReference> translations = const [],
      this.noteStatus = '',
      this.appreciation = ''})
      : blocks = List.unmodifiable(blocks),
        notes = List.unmodifiable(notes),
        translations = List.unmodifiable(translations) {
    if (id.isEmpty) throw ArgumentError('A reading document needs an ID');
    for (var i = 0; i < this.blocks.length; i++) {
      final block = this.blocks[i];
      if (block.id.isEmpty || _indices.containsKey(block.id)) {
        throw FormatException(
            'Duplicate or empty reading block ID: ${block.id}');
      }
      _indices[block.id] = i;
    }
    final referenceIds = <String>{};
    for (final reference in [...this.notes, ...this.translations]) {
      if (reference.id.isEmpty || !referenceIds.add(reference.id)) {
        throw FormatException(
            'Duplicate or empty reading reference ID: ${reference.id}');
      }
      for (final anchor in reference.anchors) {
        final index = _indices[anchor.blockId];
        if (index == null) {
          throw FormatException('Unknown reading block: ${anchor.blockId}');
        }
        final text = this.blocks[index].text;
        if (anchor.start < 0 ||
            anchor.end < anchor.start ||
            anchor.end > text.length ||
            !_isBoundary(text, anchor.start) ||
            !_isBoundary(text, anchor.end)) {
          throw FormatException(
              'Invalid reading anchor: ${reference.id}/${anchor.blockId}');
        }
      }
    }
  }

  final String id;
  final List<ReadingBlock> blocks;
  final List<ReadingReference> notes;
  final List<ReadingReference> translations;
  final String noteStatus;
  final String appreciation;
  final _indices = <String, int>{};
  int indexOf(String blockId) => _indices[blockId] ?? -1;

  static bool _isBoundary(String text, int offset) {
    if (offset == 0 || offset == text.length) return true;
    final previous = text.codeUnitAt(offset - 1);
    final next = text.codeUnitAt(offset);
    return !(previous >= 0xd800 &&
        previous <= 0xdbff &&
        next >= 0xdc00 &&
        next <= 0xdfff);
  }
}
