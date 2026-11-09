import 'dart:math' as math;

import 'reading_document.dart';

class ReadingLocation {
  const ReadingLocation(this.id, this.fraction);
  final String id;
  final double fraction;
}

/// Bidirectional navigation across explicit source ranges. Unbound commentary
/// deliberately has no invented relationship to whole-document scroll progress.
class ReadingNavigation {
  ReadingNavigation(this.document);
  final ReadingDocument document;
  final _indices = Map<List<ReadingReference>, _ReferenceIndex>.identity();
  _ReferenceIndex _index(List<ReadingReference> references) =>
      _indices.putIfAbsent(references, () => _ReferenceIndex(references));

  ReadingLocation? referenceFor(
      ReadingLocation source, List<ReadingReference> references) {
    final index = document.indexOf(source.id);
    if (index < 0) return null;
    final offset =
        source.fraction.clamp(0.0, 1.0) * document.blocks[index].text.length;
    ReadingLocation? nearest;
    var nearestDistance = double.infinity;
    for (final segment
        in _index(references).bySource[source.id] ?? <_ReferenceSegment>[]) {
      final anchor = segment.anchor;
      final local = (offset - anchor.start).clamp(0, _length(anchor));
      final target = ReadingLocation(
          segment.referenceId, (segment.consumed + local) / segment.total);
      if (offset >= anchor.start &&
          (offset < anchor.end ||
              offset == document.blocks[index].text.length &&
                  offset == anchor.end)) {
        return target;
      }
      final distance = offset < anchor.start
          ? anchor.start - offset
          : (offset - anchor.end).abs();
      if (distance < nearestDistance) {
        nearest = target;
        nearestDistance = distance;
      }
    }
    return nearest;
  }

  ReadingLocation? sourceFor(
      ReadingLocation location, List<ReadingReference> references) {
    final reference = _index(references).byId[location.id];
    if (reference == null || reference.anchors.isEmpty) return null;
    final anchors = reference.anchors;
    final total = anchors.fold<int>(0, (sum, a) => sum + _length(a));
    var offset = location.fraction.clamp(0.0, 1.0) * total;
    for (var i = 0; i < anchors.length; i++) {
      final anchor = anchors[i];
      final length = _length(anchor);
      if (offset < length || i == anchors.length - 1) {
        final block = document.blocks[document.indexOf(anchor.blockId)];
        return ReadingLocation(
            anchor.blockId,
            ((anchor.start + offset) / math.max(1, block.text.length))
                .clamp(0.0, 1.0));
      }
      offset -= length;
    }
    return null;
  }

  static int _length(ReadingAnchor anchor) =>
      math.max(1, anchor.end - anchor.start);
}

class _ReferenceSegment {
  const _ReferenceSegment(
      this.referenceId, this.anchor, this.consumed, this.total);
  final String referenceId;
  final ReadingAnchor anchor;
  final int consumed;
  final int total;
}

class _ReferenceIndex {
  _ReferenceIndex(List<ReadingReference> references) {
    for (final reference in references) {
      byId[reference.id] = reference;
      final total = reference.anchors
          .fold<int>(0, (sum, a) => sum + ReadingNavigation._length(a));
      var consumed = 0;
      for (final anchor in reference.anchors) {
        (bySource[anchor.blockId] ??= [])
            .add(_ReferenceSegment(reference.id, anchor, consumed, total));
        consumed += ReadingNavigation._length(anchor);
      }
    }
  }
  final byId = <String, ReadingReference>{};
  final bySource = <String, List<_ReferenceSegment>>{};
}
