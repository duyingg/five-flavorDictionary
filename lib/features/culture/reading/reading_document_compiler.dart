import '../../domain/culture_content.dart';
import '../../reading/domain/reading_document.dart';
import '../../reading/domain/reading_text_rules.dart';
import '../reading_note_layout.dart';

/// Boundary between existing content editions and the reader. Legacy matching
/// is identified here; the renderer never guesses semantic relationships.
abstract final class ReadingDocumentCompiler {
  static ReadingDocument article(
      {required String id,
      required List<String> sources,
      List<String>? translations,
      String translation = '',
      String notes = '',
      List<ReadingNotePlacement>? placements,
      String noteStatus = '',
      String appreciation = ''}) {
    final blocks = [
      for (var i = 0; i < sources.length; i++)
        ReadingBlock(id: '$id/source/$i', text: sources[i])
    ];
    final effectiveNotes = placements ??
        layoutLegacyReadingNotes(
            sources,
            parseReadingNotes(notes)
                .map((note) => (text: note.text, term: note.term))
                .toList());
    final translated = translations ??
        translation
            .split('\n')
            .where((text) => text.trim().isNotEmpty)
            .toList();
    if (translations != null && translations.length != sources.length) {
      throw const FormatException(
          'Explicit translation list must match its source blocks');
    }
    final aligned = translated.length == sources.length;
    return ReadingDocument(
        id: id,
        blocks: blocks,
        notes: _notes(
            id,
            blocks,
            effectiveNotes,
            placements == null
                ? ReadingBindingOrigin.legacyTermMatch
                : ReadingBindingOrigin.explicit),
        translations: [
          for (var i = 0; i < translated.length; i++)
            ReadingReference(
                id: '$id/translation/$i',
                text: translated[i],
                anchors: aligned ? [_whole(blocks[i])] : [],
                origin: translations != null
                    ? ReadingBindingOrigin.explicit
                    : aligned
                        ? ReadingBindingOrigin.legacyLineAlignment
                        : ReadingBindingOrigin.unbound)
        ],
        noteStatus: noteStatus,
        appreciation: cleanReadingAppreciation(appreciation));
  }

  static ReadingDocument passages(
      {required String id,
      required List<CulturePassage> passages,
      required String Function(String) display,
      bool trailingGroupTranslations = false,
      String notes = '',
      String appreciation = ''}) {
    final blocks = [
      for (var i = 0; i < passages.length; i++)
        ReadingBlock(
            id: '$id/passage/$i',
            text: display(passages[i].original),
            heading: display(passages[i].heading))
    ];
    final hasBindings = passages.any((passage) => passage.annotations != null);
    final placements = hasBindings
        ? [
            for (var i = 0; i < passages.length; i++)
              for (final note
                  in (List<CultureAnnotation>.of(passages[i].annotations ?? [])
                    ..sort((a, b) => a.start != b.start
                        ? a.start.compareTo(b.start)
                        : a.end.compareTo(b.end))))
                ReadingNotePlacement(
                    i, note.converted(passages[i].original, display)),
          ]
        : layoutLegacyReadingNotes(
            blocks.map((block) => block.text).toList(),
            parseReadingNotes(display(notes))
                .map((note) => (text: note.text, term: note.term))
                .toList());
    final references = <ReadingReference>[];
    final pending = <ReadingBlock>[];
    void flushEmpty() {
      for (final block in pending) {
        references.add(ReadingReference(
            id: '$id/translation/${references.length}',
            text: '',
            heading: block.heading,
            anchors: [_whole(block)]));
      }
      pending.clear();
    }

    for (var i = 0; i < passages.length; i++) {
      final passage = passages[i];
      if (passage.heading.isNotEmpty) flushEmpty();
      pending.add(blocks[i]);
      if (!trailingGroupTranslations || passage.translation.isNotEmpty) {
        references.add(ReadingReference(
            id: '$id/translation/${references.length}',
            text: display(passage.translation),
            heading: pending.first.heading,
            anchors: pending.map(_whole)));
        pending.clear();
      }
    }
    flushEmpty();
    return ReadingDocument(
        id: id,
        blocks: blocks,
        notes: _notes(
            id,
            blocks,
            placements,
            hasBindings
                ? ReadingBindingOrigin.explicit
                : ReadingBindingOrigin.legacyTermMatch),
        translations: references,
        appreciation: cleanReadingAppreciation(display(appreciation)));
  }

  static ReadingAnchor _whole(ReadingBlock block) =>
      ReadingAnchor(block.id, 0, block.text.length);

  static List<ReadingReference> _notes(String id, List<ReadingBlock> blocks,
          List<ReadingNotePlacement> placements, ReadingBindingOrigin origin) =>
      [
        for (var i = 0; i < placements.length; i++)
          ReadingReference(
              id: '$id/note/$i',
              text: placements[i].annotation.text,
              term: placements[i].annotation.term,
              anchors: placements[i].source < 0
                  ? []
                  : [
                      ReadingAnchor(
                          blocks[placements[i].source].id,
                          placements[i].annotation.start,
                          placements[i].annotation.end)
                    ],
              origin: placements[i].source < 0
                  ? ReadingBindingOrigin.unbound
                  : origin),
      ];
}
