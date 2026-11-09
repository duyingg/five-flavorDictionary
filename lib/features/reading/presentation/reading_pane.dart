import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;

class ReadingViewportPosition {
  const ReadingViewportPosition(this.index, this.fraction);
  final int index;
  final double fraction;
}

/// Two lazy slivers around an index let the partner viewport seek directly to
/// a distant paragraph without laying out an entire ancient book first.
class ReadingPane extends StatefulWidget {
  const ReadingPane(
      {required this.itemIds,
      required this.builder,
      required this.onPosition,
      required this.onUserScroll,
      required this.revision,
      super.key});
  final List<String> itemIds;
  int get count => itemIds.length;
  final IndexedWidgetBuilder builder;
  final ValueChanged<ReadingViewportPosition> onPosition;
  final VoidCallback onUserScroll;
  final Object revision;
  @override
  State<ReadingPane> createState() => ReadingPaneState();
}

class ReadingPaneState extends State<ReadingPane>
    with AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();
  final _viewport = GlobalKey();
  final _center = GlobalKey();
  final _blocks = <int, GlobalKey>{};
  int _origin = 0;
  int _seekVersion = 0;
  bool _positionScheduled = false;
  ReadingViewportPosition _last = const ReadingViewportPosition(0, 0);
  @override
  bool get wantKeepAlive => true;

  ReadingViewportPosition get position => _position();

  @override
  void didUpdateWidget(covariant ReadingPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    final itemsChanged = !listEquals(oldWidget.itemIds, widget.itemIds);
    if (itemsChanged || oldWidget.revision != widget.revision) {
      int remap(int index) {
        if (index >= 0 && index < oldWidget.count) {
          final next = widget.itemIds.indexOf(oldWidget.itemIds[index]);
          if (next >= 0) return next;
        }
        return index.clamp(0, math.max(0, widget.count - 1));
      }

      final mark = ReadingViewportPosition(remap(_last.index), _last.fraction);
      _last = mark;
      if (itemsChanged) _origin = remap(_origin);
      _blocks.clear();
      final version = ++_seekVersion;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && version == _seekVersion) showPosition(mark);
      });
    }
  }

  Rect? _rect(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  ReadingViewportPosition _position() {
    final viewport = _rect(_viewport);
    if (viewport == null || !_scroll.hasClients) return _last;
    int index = _origin;
    double fraction = 0;
    double closest = double.infinity;
    if (_blocks.length > 128) {
      _blocks.removeWhere((_, key) => key.currentContext == null);
    }
    for (final entry in _blocks.entries) {
      final rect = _rect(entry.value);
      if (rect == null ||
          rect.bottom <= viewport.top ||
          rect.top >= viewport.bottom) {
        continue;
      }
      final distance = (rect.top - viewport.top).abs();
      if (rect.top <= viewport.top || distance < closest) {
        index = entry.key;
        final travel = math.max(0.0, rect.height - viewport.height);
        fraction = travel == 0
            ? 0
            : ((viewport.top - rect.top) / travel).clamp(0.0, 1.0);
        closest = distance;
        if (rect.top <= viewport.top) break;
      }
    }
    return ReadingViewportPosition(index, fraction);
  }

  void _jump(double offset) {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final next =
        offset.clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((position.pixels - next).abs() > .5) _scroll.jumpTo(next);
  }

  String? firstVisibleAnchor(Map<String, GlobalKey> anchors) {
    final viewport = _rect(_viewport);
    if (viewport == null) return null;
    String? first;
    var top = double.infinity;
    for (final entry in anchors.entries) {
      final rect = _rect(entry.value);
      if (rect != null &&
          rect.bottom >= viewport.top &&
          rect.top < viewport.bottom &&
          rect.top < top) {
        first = entry.key;
        top = rect.top;
      }
    }
    return first;
  }

  bool showAnchor(GlobalKey key) {
    final rect = _rect(key);
    final viewport = _rect(_viewport);
    if (rect == null || viewport == null || !_scroll.hasClients) return false;
    ++_seekVersion;
    _jump(_scroll.offset + rect.top - viewport.top);
    return true;
  }

  void cancelPendingSeek() => ++_seekVersion;

  void showPosition(ReadingViewportPosition mark) {
    if (!mounted || !_scroll.hasClients || widget.count == 0) return;
    final index = mark.index.clamp(0, widget.count - 1);
    _last = ReadingViewportPosition(index, mark.fraction.clamp(0.0, 1.0));
    final version = ++_seekVersion;
    bool align() {
      final key = _blocks[index];
      final rect = key == null ? null : _rect(key);
      final viewport = _rect(_viewport);
      if (rect == null || viewport == null) return false;
      _jump(_scroll.offset +
          rect.top -
          viewport.top +
          mark.fraction * math.max(0.0, rect.height - viewport.height));
      // Rebasing a distant item can keep pixels at zero, so there may be no
      // ScrollUpdateNotification. Semantic navigation still has to be reported.
      _reportPositionAfterLayout();
      return true;
    }

    if (align()) return;
    setState(() => _origin = index);
    _scroll.jumpTo(0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && version == _seekVersion) align();
    });
  }

  void _reportPositionAfterLayout() {
    if (_positionScheduled) return;
    _positionScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _positionScheduled = false;
      if (!mounted) return;
      _last = _position();
      widget.onPosition(_last);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Widget _block(BuildContext context, int index, double viewportHeight) {
    final content = Padding(
        key: _blocks.putIfAbsent(index, GlobalKey.new),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
        child: widget.builder(context, index));
    if (index != widget.count - 1) return content;
    // Let even the last short paragraph align to the top. Measure only the
    // actual paragraph above, excluding this trailing viewport space.
    return ConstrainedBox(
        constraints: BoxConstraints(minHeight: viewportHeight),
        child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: double.infinity, child: content)));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.depth != 0) return false;
        if ((notification is ScrollStartNotification &&
                notification.dragDetails != null) ||
            (notification is UserScrollNotification &&
                notification.direction != ScrollDirection.idle)) {
          widget.onUserScroll();
        }
        if (notification is ScrollUpdateNotification ||
            notification is ScrollEndNotification) {
          _reportPositionAfterLayout();
        }
        return false;
      },
      child: SizedBox.expand(
          key: _viewport,
          child: LayoutBuilder(
              builder: (context, constraints) => SelectionArea(
                      child: CustomScrollView(
                          controller: _scroll,
                          center: _center,
                          slivers: [
                        SliverList(
                            delegate: SliverChildBuilderDelegate(
                                (context, index) => _block(context,
                                    _origin - index - 1, constraints.maxHeight),
                                childCount: _origin)),
                        SliverList(
                            key: _center,
                            delegate: SliverChildBuilderDelegate(
                                (context, index) => _block(context,
                                    _origin + index, constraints.maxHeight),
                                childCount: widget.count - _origin)),
                      ])))),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }
}
