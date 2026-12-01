import 'package:flutter/material.dart';

import '../models/shopping_catalogue.dart';
import '../services/app_feedback.dart';

/// Visual state of a [ShoppingTile] (design B1, "ItemTile · states").
enum ShoppingTileState {
  /// On the list: `primaryContainer` / `onPrimaryContainer`.
  open,

  /// In "Recently bought": `surfaceContainerLow` + 1 px `outlineVariant`,
  /// emoji at 50 %.
  bought,

  /// Catalogue tile, not on the list: `surfaceContainerHigh` / `onSurface`.
  catalogueOff,

  /// Catalogue tile, on the list: open colours + `primary` check badge.
  catalogueOn,
}

/// A square grid tile: emoji, name, optional spec and note glyph.
///
/// Tapping an [ShoppingTileState.open] tile shows the pressed state
/// (`primary` + check) for 180 ms before [onTap] fires, so the "bought"
/// moment is visible before the tile moves away. A
/// [ShoppingTileState.bought] tile flashes `primary` + plus the same way
/// before it goes back onto the list.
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

  /// Grid used everywhere tiles appear (3 columns at 360–412 dp).
  static const gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
    maxCrossAxisExtent: 136,
    mainAxisSpacing: 8,
    crossAxisSpacing: 8,
    childAspectRatio: 1,
  );

  @override
  State<ShoppingTile> createState() => _ShoppingTileState();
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
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final (Color bg, Color fg, BorderSide border) = switch (widget.state) {
      ShoppingTileState.open ||
      ShoppingTileState.catalogueOn =>
        (scheme.primaryContainer, scheme.onPrimaryContainer, BorderSide.none),
      ShoppingTileState.bought => (
          scheme.surfaceContainerLow,
          scheme.onSurface,
          BorderSide(color: scheme.outlineVariant),
        ),
      ShoppingTileState.catalogueOff =>
        (scheme.surfaceContainerHigh, scheme.onSurface, BorderSide.none),
    };

    return Semantics(
      button: true,
      label: widget.spec.isEmpty ? widget.name : '${widget.name}, ${widget.spec}',
      child: Material(
        color: _pressed ? scheme.primary : bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: _pressed ? BorderSide.none : border,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.onTap == null ? null : _handleTap,
          onLongPress: widget.onLongPress == null ? null : _handleLongPress,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest.shortestSide;
              final content = _TileContent(
                name: widget.name,
                emoji: widget.emoji,
                spec: widget.spec,
                fg: fg,
                emojiSize: size * 0.29,
                emojiOpacity: widget.state == ShoppingTileState.bought ? 0.5 : 1,
                nameStyle: text.titleSmall!.copyWith(
                  fontWeight: FontWeight.w500,
                  color: fg,
                ),
                specStyle: text.bodySmall!.copyWith(color: fg.withValues(alpha: 0.72)),
              );
              return Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 120),
                      opacity: _pressed ? 0.15 : 1,
                      child: content,
                    ),
                  ),
                  if (widget.hasNote && !_pressed)
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Icon(Icons.description_outlined, size: 16, color: fg),
                    ),
                  if (widget.state == ShoppingTileState.catalogueOn)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.check, size: 15, color: scheme.onPrimary),
                      ),
                    ),
                  if (_pressed)
                    Center(
                      child: Container(
                        width: size * 0.4,
                        height: size * 0.4,
                        decoration: BoxDecoration(
                          color: scheme.onPrimary,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          widget.state == ShoppingTileState.bought ? Icons.add : Icons.check,
                          size: size * 0.24,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                ],
              );
            },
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
    required this.fg,
    required this.emojiSize,
    required this.emojiOpacity,
    required this.nameStyle,
    required this.specStyle,
  });

  final String name;
  final String emoji;
  final String spec;
  final Color fg;
  final double emojiSize;
  final double emojiOpacity;
  final TextStyle nameStyle;
  final TextStyle specStyle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Opacity(
            opacity: emojiOpacity,
            child: Text(
              emoji,
              style: TextStyle(fontSize: emojiSize, height: 1.15),
            ),
          ),
          const SizedBox(height: 4),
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

/// `emoji` + `Category` + count — the header above each grid.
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
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return SizedBox(
      height: 30,
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Text(ShoppingCatalogue.categoryEmoji(category), style: const TextStyle(fontSize: 14)),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    ShoppingCatalogue.categoryLabel(category),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall!.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 10),
                  Text('$count', style: text.titleSmall!.copyWith(color: scheme.outline)),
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

/// Rounded emoji square used in rows and sheets.
class EmojiSquare extends StatelessWidget {
  const EmojiSquare({
    super.key,
    required this.emoji,
    this.size = 40,
    this.color,
    this.radius = 12,
  });

  final String emoji;
  final double size;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color ?? Theme.of(context).colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Text(emoji, style: TextStyle(fontSize: size * 0.5)),
    );
  }
}
