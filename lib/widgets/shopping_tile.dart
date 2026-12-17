import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../models/shopping_catalogue.dart';
import '../services/app_feedback.dart';
import 'stv.dart';

/// Visual state of a [ShoppingTile] (design "Tile" states).
enum ShoppingTileState {
  /// On the list: ink cell, paper name.
  open,

  /// In "Recently bought": ink cell, grey name, emoji at 35 %.
  bought,

  /// Catalogue tile, not on the list: raised cell.
  catalogueOff,

  /// Catalogue tile, on the list: inverted (paper) + ink check square.
  catalogueOn,
}

/// A grid cell: emoji, name, optional spec and note glyph.
///
/// Tapping an [ShoppingTileState.open] tile inverts it (paper + check)
/// for 180 ms before [onTap] fires, so the "bought" moment is visible
/// before the tile moves away. A [ShoppingTileState.bought] tile flashes
/// paper + plus the same way before it goes back onto the list.
class ShoppingTile extends StatefulWidget {
  const ShoppingTile({
    super.key,
    required this.name,
    required this.emoji,
    this.spec = '',
    this.hasNote = false,
    this.state = ShoppingTileState.open,
    this.onTap,
    this.onLongPress,
  });

  final String name;
  final String emoji;
  final String spec;
  final bool hasNote;
  final ShoppingTileState state;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  static const pressedDuration = Duration(milliseconds: 180);

  /// Grid used everywhere tiles appear: cells on 2 px lines, 3 columns at
  /// 360–412 dp. A short last row ends where its last tile ends.
  static const gridDelegate = ShoppingGridDelegate();

  @override
  State<ShoppingTile> createState() => _ShoppingTileState();
}

/// Lays tiles out so neighbouring 2 px borders overlap into a single
/// 2 px line (stride = tile extent − 2).
class ShoppingGridDelegate extends SliverGridDelegate {
  const ShoppingGridDelegate({this.minTileWidth = 116, this.tileHeight = 100});

  final double minTileWidth;
  final double tileHeight;

  static const _line = 2.0;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final width = constraints.crossAxisExtent;
    final columns = ((width - _line) / (minTileWidth - _line)).floor().clamp(3, 12);
    final tileWidth = (width + (columns - 1) * _line) / columns;
    return SliverGridRegularTileLayout(
      crossAxisCount: columns,
      mainAxisStride: tileHeight - _line,
      crossAxisStride: tileWidth - _line,
      childMainAxisExtent: tileHeight,
      childCrossAxisExtent: tileWidth,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(covariant ShoppingGridDelegate oldDelegate) =>
      oldDelegate.minTileWidth != minTileWidth || oldDelegate.tileHeight != tileHeight;
}

class _ShoppingTileState extends State<ShoppingTile> {
  bool _pressed = false;

  @override
  void didUpdateWidget(covariant ShoppingTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A reused tile (different item in the same grid slot) starts fresh.
    if (oldWidget.name != widget.name) _pressed = false;
  }

  void _handleTap() {
    if (widget.onTap == null) return;
    AppFeedback.light();
    if (!_flashes) {
      widget.onTap!();
      return;
    }
    if (_pressed) return;
    setState(() => _pressed = true);
    Future.delayed(ShoppingTile.pressedDuration, () {
      if (!mounted) return;
      widget.onTap!();
      // If the tile is still around (e.g. undo), drop the pressed state.
      Future.delayed(const Duration(milliseconds: 400), () {
        if (mounted) setState(() => _pressed = false);
      });
    });
  }

  /// Open (→ bought) and bought (→ back on the list) tiles leave their
  /// grid on tap, so they flash first.
  bool get _flashes =>
      widget.state == ShoppingTileState.open || widget.state == ShoppingTileState.bought;

  void _handleLongPress() {
    if (widget.onLongPress == null) return;
    AppFeedback.medium();
    widget.onLongPress!();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final inverted = _pressed || state == ShoppingTileState.catalogueOn;
    final dim = state == ShoppingTileState.bought && !_pressed;
    final Color fill = inverted
        ? Stv.paper
        : state == ShoppingTileState.catalogueOff
            ? Stv.raised
            : Stv.ink;
    final Color fg = inverted ? Stv.ink : (dim ? Stv.grey500 : Stv.paper);
    final Color meta = inverted ? Stv.grey700 : Stv.grey500;
    // Pressed shows what the tap does: check = bought, plus = back on the list.
    final StvGlyph? badge = _pressed
        ? (state == ShoppingTileState.bought ? StvGlyph.plus : StvGlyph.check)
        : state == ShoppingTileState.catalogueOn
            ? StvGlyph.check
            : null;

    return Semantics(
      button: true,
      selected: state == ShoppingTileState.catalogueOn,
      label: widget.spec.isEmpty ? widget.name : '${widget.name}, ${widget.spec}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap == null ? null : _handleTap,
        onLongPress: widget.onLongPress == null ? null : _handleLongPress,
        child: AnimatedContainer(
          duration: Motion.reduced(context) ? Duration.zero : Motion.press,
          curve: Motion.easeOut,
          decoration: BoxDecoration(
            color: fill,
            border: Border.all(color: Stv.line, width: 2),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: _TileContent(
                  name: widget.name,
                  emoji: widget.emoji,
                  spec: widget.spec,
                  emojiOpacity: dim ? 0.35 : 1,
                  nameStyle: Stv.sansStyle(14, color: fg, height: 1.25),
                  specStyle: Stv.monoStyle(11, color: meta),
                ),
              ),
              if (widget.hasNote && badge == null)
                Positioned(
                  top: 6,
                  right: 6,
                  child: StvIcon(StvGlyph.doc, size: 12, color: meta, strokeWidth: 1.4),
                ),
              if (badge != null)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(
                    width: 18,
                    height: 18,
                    color: Stv.ink,
                    alignment: Alignment.center,
                    child: StvIcon(badge, size: 12, color: Stv.paper, strokeWidth: 2),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TileContent extends StatelessWidget {
  const _TileContent({
    required this.name,
    required this.emoji,
    required this.spec,
    required this.emojiOpacity,
    required this.nameStyle,
    required this.specStyle,
  });

  final String name;
  final String emoji;
  final String spec;
  final double emojiOpacity;
  final TextStyle nameStyle;
  final TextStyle specStyle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Opacity(
            opacity: emojiOpacity,
            child: Text(
              emoji,
              style: const TextStyle(fontSize: 26, height: 1.15),
            ),
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, c) => Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: fitFontSize(name, nameStyle, c.maxWidth, min: 11),
            ),
          ),
          if (spec.isNotEmpty)
            Text(
              spec,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: specStyle,
            ),
        ],
      ),
    );
  }
}

/// Shrinks [style] until [text] fits [maxWidth], down to [min] sp; beyond
/// that the caller's ellipsis takes over.
TextStyle fitFontSize(String text, TextStyle style, double maxWidth, {double min = 11}) {
  final base = style.fontSize ?? 14;
  if (!maxWidth.isFinite || maxWidth <= 0) return style;
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    maxLines: 1,
    textDirection: TextDirection.ltr,
  )..layout();
  final width = painter.width;
  painter.dispose();
  if (width <= maxWidth) return style;
  final size = (base * maxWidth / width).clamp(min, base).toDouble();
  return style.copyWith(fontSize: size);
}

/// `emoji` + `CATEGORY` + count — the header above each grid.
class ShoppingCategoryHeader extends StatelessWidget {
  const ShoppingCategoryHeader({
    super.key,
    required this.category,
    this.count,
    this.trailing,
  });

  final String category;
  final int? count;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Text(ShoppingCatalogue.categoryEmoji(category), style: const TextStyle(fontSize: 14)),
                const SizedBox(width: 10),
                Flexible(child: Caps(ShoppingCatalogue.categoryLabel(category), size: 12)),
                if (count != null) ...[
                  const SizedBox(width: 8),
                  Text('$count', style: Stv.monoStyle(12, color: Stv.grey500)),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Square emoji cell used in rows and sheets.
class EmojiSquare extends StatelessWidget {
  const EmojiSquare({
    super.key,
    required this.emoji,
    this.size = 40,
    this.color,
  });

  final String emoji;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      color: color ?? Stv.raised,
      child: Text(emoji, style: TextStyle(fontSize: size * 0.48)),
    );
  }
}
