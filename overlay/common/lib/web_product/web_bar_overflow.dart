// The buttons of the top bar that do not fit its width go into a "More" menu (owner, 23 Dec 2026): nothing is cut off and
// the bar does not scroll sideways. Used on the full bar only; a phone has every button in its menu drawer (web_rules.dart).
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A button of the bar. [rank]: 0 is the most important; the highest ranks go into the More menu first.
/// [minWidth]: a button with a long label (Activity) is shortened down to this before other buttons leave the bar.
class BarItem {
  const BarItem({required this.child, required this.rank, this.minWidth, this.dot = false});
  final Widget child;
  final int rank;
  final double? minWidth;

  /// The button carries a dot ("Lesson updated"): the More button shows it while this one is in the menu.
  final bool dot;
}

/// Set around the buttons inside the More menu: a [BarButton] there draws itself as a menu row and calls [close] once it
/// has acted (never before: its own context opens the dialog).
class BarMenuScope extends InheritedWidget {
  const BarMenuScope({super.key, required this.close, required super.child});
  final VoidCallback close;

  static BarMenuScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<BarMenuScope>();

  @override
  bool updateShouldNotify(BarMenuScope old) => false;
}

class BarOverflow extends StatefulWidget {
  const BarOverflow({super.key, required this.items});
  final List<BarItem> items;

  @override
  State<BarOverflow> createState() => _BarOverflowState();
}

class _BarOverflowState extends State<BarOverflow> {
  final MenuController _menu = MenuController();

  /// Indexes of the items that did not fit at the last layout, in bar order.
  List<int> _hidden = const [];

  void _onHidden(List<int> hidden) {
    if (mounted) setState(() => _hidden = hidden);
  }

  @override
  Widget build(BuildContext context) => _OverflowRow(
        ranks: [for (final i in widget.items) i.rank],
        minWidths: [for (final i in widget.items) i.minWidth],
        onHidden: _onHidden,
        children: [
          for (final (i, item) in widget.items.indexed)
            // Tab must not stop on a button that is not on the bar.
            ExcludeFocus(excluding: _hidden.contains(i), child: item.child),
          ExcludeFocus(
            excluding: _hidden.isEmpty,
            child: MenuAnchor(
              controller: _menu,
              menuChildren: [
                for (final i in _hidden)
                  if (i < widget.items.length) BarMenuScope(close: _menu.close, child: widget.items[i].child),
              ],
              builder: (context, menu, _) => IconButton(
                key: const Key('web.bar.more'),
                tooltip: 'More',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                icon: Badge(
                  smallSize: 9,
                  isLabelVisible: _hidden.any((i) => i < widget.items.length && widget.items[i].dot),
                  child: const Icon(Icons.more_horiz),
                ),
              ),
            ),
          ),
        ],
      );
}

/// Lays out the buttons and, as the last child, the More button.
class _OverflowRow extends MultiChildRenderObjectWidget {
  const _OverflowRow({required this.ranks, required this.minWidths, required this.onHidden, required super.children});
  final List<int> ranks;
  final List<double?> minWidths;
  final ValueChanged<List<int>> onHidden;

  @override
  MultiChildRenderObjectElement createElement() => _OverflowRowElement(this);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderOverflowRow(ranks, minWidths, onHidden);

  @override
  void updateRenderObject(BuildContext context, _RenderOverflowRow renderObject) => renderObject.update(ranks, minWidths, onHidden);
}

class _OverflowRowElement extends MultiChildRenderObjectElement {
  _OverflowRowElement(_OverflowRow super.widget);

  /// Widget tests see only the buttons that are on the bar.
  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {
    for (final e in children) {
      if ((e.renderObject!.parentData! as _SlotData).shown) visitor(e);
    }
  }
}

class _SlotData extends ContainerBoxParentData<RenderBox> {
  bool shown = true;
}

class _RenderOverflowRow extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _SlotData>, RenderBoxContainerDefaultsMixin<RenderBox, _SlotData> {
  _RenderOverflowRow(this._ranks, this._minWidths, this._onHidden);
  List<int> _ranks;
  List<double?> _minWidths;
  ValueChanged<List<int>> _onHidden;
  List<int> _reported = const [];

  void update(List<int> ranks, List<double?> minWidths, ValueChanged<List<int>> onHidden) {
    _onHidden = onHidden;
    if (listEquals(ranks, _ranks) && listEquals(minWidths, _minWidths)) return;
    _ranks = ranks;
    _minWidths = minWidths;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _SlotData) child.parentData = _SlotData();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void performLayout() {
    size = constraints.biggest;
    final loose = BoxConstraints(maxWidth: size.width, maxHeight: size.height);
    final boxes = getChildrenAsList();
    for (final b in boxes) {
      b.layout(loose, parentUsesSize: true);
    }
    final more = boxes.removeLast();
    // The least width each button can live with.
    final least = [for (final (i, b) in boxes.indexed) math.min(b.size.width, _minWidths[i] ?? double.infinity)];
    final shown = <int>{};
    var used = 0.0;
    if (least.fold(0.0, (a, w) => a + w) <= size.width) {
      shown.addAll([for (var i = 0; i < boxes.length; i++) i]);
      used = least.fold(0.0, (a, w) => a + w);
    } else {
      // The most important first; a button that does not fit leaves its place to a smaller one after it.
      used = more.size.width;
      final order = [for (var i = 0; i < boxes.length; i++) i]
        ..sort((a, b) => _ranks[a] != _ranks[b] ? _ranks[a].compareTo(_ranks[b]) : a.compareTo(b));
      for (final i in order) {
        if (used + least[i] > size.width) continue;
        shown.add(i);
        used += least[i];
      }
    }
    // Room left over goes back to the shortened buttons.
    var spare = size.width - used;
    var x = 0.0;
    void place(RenderBox b) {
      (b.parentData! as _SlotData)
        ..shown = true
        ..offset = Offset(x, (size.height - b.size.height) / 2);
      x += b.size.width;
    }

    final hidden = <int>[];
    for (final (i, b) in boxes.indexed) {
      if (!shown.contains(i)) {
        hidden.add(i);
        (b.parentData! as _SlotData).shown = false;
        continue;
      }
      if (least[i] < b.size.width) {
        final w = math.min(b.size.width, least[i] + spare);
        spare -= w - least[i];
        b.layout(loose.copyWith(maxWidth: w), parentUsesSize: true);
      }
      place(b);
    }
    if (hidden.isEmpty) {
      (more.parentData! as _SlotData).shown = false;
    } else {
      place(more);
    }
    if (!listEquals(hidden, _reported)) {
      _reported = hidden;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (attached) _onHidden(_reported);
      });
      markNeedsSemanticsUpdate();
    }
  }

  Iterable<RenderBox> get _shown => getChildrenAsList().where((b) => (b.parentData! as _SlotData).shown);

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final b in _shown) {
      context.paintChild(b, offset + (b.parentData! as _SlotData).offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final b in _shown) {
      final hit = result.addWithPaintOffset(
        offset: (b.parentData! as _SlotData).offset,
        position: position,
        hitTest: (r, p) => b.hitTest(r, position: p),
      );
      if (hit) return true;
    }
    return false;
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) => _shown.forEach(visitor);
}
