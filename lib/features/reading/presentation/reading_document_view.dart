import 'package:flutter/material.dart';

import '../domain/reading_document.dart';
import '../domain/reading_navigation.dart';
import 'reading_pane.dart';
import 'reading_text.dart';

/// A reusable view of a compiled document. No corpus lookup, global providers,
/// legacy note matching or guessed whole-document scroll ratios live here.
class ReadingDocumentView extends StatefulWidget {
  const ReadingDocumentView(
      {required this.document,
      required this.header,
      required this.sourceBuilder,
      required this.open,
      required this.onClose,
      required this.revision,
      this.indentParagraphs = true,
      this.showParagraphNumbers = true,
      this.showAnnotationMarkers = true,
      super.key});
  final ReadingDocument document;
  final Widget header;
  final IndexedWidgetBuilder sourceBuilder;
  final bool open;
  final VoidCallback onClose;
  final Object revision;
  final bool indentParagraphs;
  final bool showParagraphNumbers;
  final bool showAnnotationMarkers;
  @override
  State<ReadingDocumentView> createState() => _ReadingDocumentViewState();
}

class _ReadingDocumentViewState extends State<ReadingDocumentView>
    with SingleTickerProviderStateMixin {
  final _source = GlobalKey<ReadingPaneState>();
  final _references = List.generate(3, (_) => GlobalKey<ReadingPaneState>());
  late final TabController _tabs;
  List<ReadingReference> get _notes => widget.document.notes;
  late ReadingNavigation _navigation;
  final _noteSourceIndices = <int, int>{};
  final _noteMarkerKeys = <String, GlobalKey>{};
  final _markerNotes = <String, int>{};
  final _firstMarkerForNote = <int, String>{};
  final _sourceMarkers = <int, List<ReadingMarker>>{};
  final _noteAnchors = <({int source, int note, int offset})>[];
  int _syncGeneration = 0;
  int _activePane = 0;
  ({int pane, int note})? _noteTarget;
  int _selectedTab = 1;
  int _pendingFrom = 0;
  bool _scheduled = false;
  ReadingViewportPosition? _pending;
  ReadingViewportPosition _sourcePosition = const ReadingViewportPosition(0, 0);

  @override
  void initState() {
    super.initState();
    _indexNoteSources();
    _tabs = TabController(
        length: 3,
        vsync: this,
        initialIndex:
            _notes.isNotEmpty || widget.document.noteStatus.trim().isNotEmpty
                ? 0
                : 1);
    _selectedTab = _tabs.index;
    _tabs.addListener(_tabChanged);
  }

  void _tabChanged() {
    if (_selectedTab == _tabs.index) return;
    setState(() => _selectedTab = _tabs.index);
    _syncGeneration++;
    _noteTarget = null;
    _pending = null;
    _activePane = 0;
    _source.currentState?.cancelPendingSeek();
    for (final reference in _references) {
      reference.currentState?.cancelPendingSeek();
    }
    if (_selectedTab != 2) _queueSync(_sourcePosition);
  }

  // Display numbers follow passage/occurrence order. Library sense numbers
  // remain part of the note text and never serve as global scroll indices.
  void _indexNoteSources() {
    _navigation = ReadingNavigation(widget.document);
    _noteTarget = null;
    _syncGeneration++;
    _noteSourceIndices.clear();
    _sourceMarkers.clear();
    _noteMarkerKeys.clear();
    _noteAnchors.clear();
    _markerNotes.clear();
    _firstMarkerForNote.clear();
    for (var note = 0; note < _notes.length; note++) {
      final reference = _notes[note];
      for (var a = 0; a < reference.anchors.length; a++) {
        final anchor = reference.anchors[a];
        final source = widget.document.indexOf(anchor.blockId);
        final markerId = '${reference.id}/$a';
        _noteSourceIndices.putIfAbsent(note, () => source + 1);
        _firstMarkerForNote.putIfAbsent(note, () => markerId);
        _markerNotes[markerId] = note;
        (_sourceMarkers[source] ??= [])
            .add(ReadingMarker(anchor.end, note + 1, anchorId: markerId));
        _noteAnchors
            .add((source: source + 1, note: note, offset: anchor.start));
      }
    }
    for (final markers in _sourceMarkers.values) {
      markers.sort((a, b) {
        final end = a.endOffset.compareTo(b.endOffset);
        return end != 0 ? end : a.number.compareTo(b.number);
      });
    }
    _noteAnchors.sort((a, b) {
      final paragraph = a.source.compareTo(b.source);
      return paragraph != 0 ? paragraph : a.offset.compareTo(b.offset);
    });
  }

  @override
  void didUpdateWidget(covariant ReadingDocumentView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.document, widget.document)) {
      final oldIndex = _sourcePosition.index - 1;
      final oldId = oldIndex >= 0 && oldIndex < oldWidget.document.blocks.length
          ? oldWidget.document.blocks[oldIndex].id
          : null;
      final nextIndex = oldId == null ? -1 : widget.document.indexOf(oldId);
      _sourcePosition = ReadingViewportPosition(
          nextIndex + 1, nextIndex < 0 ? 0 : _sourcePosition.fraction);
      _pending = null;
      _indexNoteSources();
    }
    if (oldWidget.open != widget.open) {
      _syncGeneration++;
      _noteTarget = null;
      _pending = null;
    }
    if (!oldWidget.open && widget.open) {
      _activePane = 0;
      _queueSync(_sourcePosition);
    }
  }

  void _changed(int pane, ReadingViewportPosition position) {
    if (pane == 0) _sourcePosition = position;
    if (widget.open && _selectedTab != 2 && pane == _activePane) {
      _queueSync(position);
    }
  }

  void _activatePane(int pane) {
    if (_activePane == pane) return;
    _activePane = pane;
    _syncGeneration++;
    _pending = null;
    _noteTarget = null;
    _source.currentState?.cancelPendingSeek();
    for (final reference in _references) {
      reference.currentState?.cancelPendingSeek();
    }
  }

  void _queueSync(ReadingViewportPosition position) {
    if (_selectedTab == 2) return;
    _pending = position;
    _pendingFrom = _activePane;
    if (_scheduled) return;
    _scheduled = true;
    final generation = _syncGeneration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || !widget.open || _selectedTab == 2) return;
      if (generation != _syncGeneration) {
        if (_pending != null) _queueSync(_pending!);
        return;
      }
      if (_pendingFrom != _activePane) return;
      final mark = _pending;
      if (mark == null) return;
      final target = _activePane == 0
          ? _references[_tabs.index].currentState
          : _source.currentState;
      if (target == null) return;
      if (_selectedTab == 0) {
        if (_activePane == 0) {
          if (_noteAnchors.isEmpty) return;
          final visible =
              _source.currentState?.firstVisibleAnchor(_noteMarkerKeys);
          final note = visible == null
              ? _noteAnchors
                  .firstWhere((anchor) => anchor.source >= mark.index,
                      orElse: () => _noteAnchors.last)
                  .note
              : _markerNotes[visible]!;
          final destination = (pane: _activePane, note: note);
          if (_noteTarget == destination) return;
          _noteTarget = destination;
          target.showPosition(ReadingViewportPosition(note, 0));
        } else {
          final source = _noteSourceIndices[mark.index];
          if (source != null) {
            final destination = (pane: _activePane, note: mark.index);
            if (_noteTarget == destination) return;
            _noteTarget = destination;
            final marker = _noteMarkerKeys[_firstMarkerForNote[mark.index]];
            if (marker != null && target.showAnchor(marker)) return;
            target.showPosition(ReadingViewportPosition(source, 0));
            // A distant paragraph must first be laid out before its inline
            // marker has a screen position. Then align the actual headword.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted ||
                  !widget.open ||
                  generation != _syncGeneration ||
                  _noteTarget != destination ||
                  _selectedTab != 0 ||
                  _activePane != 1) {
                return;
              }
              final key = _noteMarkerKeys[_firstMarkerForNote[mark.index]];
              if (key != null) target.showAnchor(key);
            });
          }
        }
      } else {
        final translations = widget.document.translations;
        if (_activePane == 0) {
          final index = mark.index - 1;
          if (index < 0 || index >= widget.document.blocks.length) return;
          final mapped = _navigation.referenceFor(
              ReadingLocation(widget.document.blocks[index].id, mark.fraction),
              translations);
          if (mapped == null) return;
          final targetIndex =
              translations.indexWhere((reference) => reference.id == mapped.id);
          target.showPosition(
              ReadingViewportPosition(targetIndex + 1, mapped.fraction));
        } else {
          final index = mark.index - 1;
          if (index < 0 || index >= translations.length) return;
          final mapped = _navigation.sourceFor(
              ReadingLocation(translations[index].id, mark.fraction),
              translations);
          if (mapped == null) return;
          target.showPosition(ReadingViewportPosition(
              widget.document.indexOf(mapped.id) + 1, mapped.fraction));
        }
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Widget _reference(int tab) {
    final translations = widget.document.translations;
    final references = tab == 0 ? _notes : translations;
    final hasContent = tab != 2 && references.isNotEmpty;
    return ColoredBox(
      color: _referenceColor(context, .12),
      child: ReadingPane(
        key: _references[tab],
        itemIds: hasContent
            ? [
                if (tab == 1) '${widget.document.id}/translation-heading',
                ...references.map((reference) => reference.id),
              ]
            : ['${widget.document.id}/empty/$tab'],
        revision: Object.hash(widget.document, widget.revision, tab,
            widget.showParagraphNumbers, widget.showAnnotationMarkers),
        onUserScroll: () => _activatePane(tab + 1),
        onPosition: (mark) => _changed(tab + 1, mark),
        builder: (context, index) {
          if (hasContent && tab == 1 && index == 0) {
            return Text('译文', style: Theme.of(context).textTheme.titleMedium);
          }
          final reference =
              hasContent ? references[index - (tab == 1 ? 1 : 0)] : null;
          final content = reference?.text ??
              (tab == 2
                  ? widget.document.appreciation
                  : tab == 0
                      ? widget.document.noteStatus
                      : '');
          const labels = ['注释', '译文', '赏析'];
          final paragraph = content.trim().isEmpty
              ? (reference != null && tab == 1
                  ? '本段暂无译文'
                  : '当前内容暂无${labels[tab]}')
              : content;
          final number = reference == null
              ? null
              : tab == 1 && widget.showParagraphNumbers
                  ? index
                  : tab == 0 && widget.showAnnotationMarkers
                      ? index + 1
                      : null;
          final body = readingReferenceParagraph(context, paragraph,
              indent: widget.indentParagraphs,
              number: number,
              paragraph: tab == 1);
          if (reference != null && reference.heading.isNotEmpty) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(reference.heading,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  body,
                ]);
          }
          return body;
        },
      ),
    );
  }

  Color _referenceColor(BuildContext context, double shade) => Color.alphaBlend(
      Colors.black.withValues(alpha: shade),
      Theme.of(context).scaffoldBackgroundColor);

  Widget _sourceBlock(BuildContext context, int index) {
    final child = widget.sourceBuilder(context, index);
    return ReadingTextScope(
        boundMarkers:
            widget.open && _selectedTab == 0 && widget.showAnnotationMarkers
                ? _sourceMarkers[index] ?? const []
                : const [],
        markerKeys: _noteMarkerKeys,
        indentParagraphs: widget.indentParagraphs,
        paragraphNumber:
            widget.open && _selectedTab == 1 && widget.showParagraphNumbers
                ? index + 1
                : null,
        child: child);
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(
            flex: widget.open ? 55 : 1,
            child: ReadingPane(
                key: _source,
                itemIds: [
                  '${widget.document.id}/header',
                  ...widget.document.blocks.map((block) => block.id),
                ],
                revision: Object.hash(
                    widget.document,
                    widget.revision,
                    widget.open,
                    widget.indentParagraphs,
                    _selectedTab,
                    widget.showParagraphNumbers,
                    widget.showAnnotationMarkers),
                onUserScroll: () => _activatePane(0),
                onPosition: (mark) => _changed(0, mark),
                builder: (context, index) => index == 0
                    ? widget.header
                    : _sourceBlock(context, index - 1))),
        if (widget.open) ...[
          const Divider(height: 1),
          Material(
              color: _referenceColor(context, .20),
              child: Row(children: [
                Expanded(
                    child: TabBar(controller: _tabs, tabs: const [
                  Tab(text: '注释'),
                  Tab(text: '译文'),
                  Tab(text: '赏析')
                ])),
                IconButton(
                    tooltip: '收起翻译',
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.expand_more)),
              ])),
          Expanded(
              flex: 45,
              child: TabBarView(controller: _tabs, children: [
                for (var tab = 0; tab < 3; tab++) _reference(tab)
              ])),
        ],
      ]);

  @override
  void dispose() {
    _tabs.removeListener(_tabChanged);
    _tabs.dispose();
    super.dispose();
  }
}
