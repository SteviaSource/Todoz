import 'package:flutter/material.dart';

import '../models/todo.dart';
import '../services/app_feedback.dart';
import '../theme/stv.dart';
import 'stv_icon.dart';

export '../theme/stv.dart';
export 'stv_icon.dart';

// =============================================================================================== marks

/// Cells of the Todoz check on an 8 × 8 grid (`CHECK_CELLS`, tzss_lib.py).
const todozCheckCells = <(int, int)>[
  (0, 4), (1, 4), (1, 5), (2, 5), (2, 6), (3, 6), (3, 5), (4, 5), (4, 4), (5, 4), (5, 3), //
  (6, 3), (6, 2), (7, 2), (7, 1),
];

/// The Todoz mark: a check built from cells on an 8 × 8 grid. Cells keep a
/// gap of 0.14 cell from 48 dp up; smaller marks are drawn solid.
class TodozMark extends StatelessWidget {
  const TodozMark({super.key, this.size = 16, this.color = Stv.paper});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: _MarkPainter(color)),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.width / 8;
    final gap = size.width >= 48 ? (c * 0.14).roundToDouble() : 0.0;
    final p = Paint()
      ..color = color
      ..isAntiAlias = gap > 0;
    for (final (x, y) in todozCheckCells) {
      canvas.drawRect(Rect.fromLTWH(x * c, y * c, c - gap + (gap == 0 ? 0.5 : 0), c - gap + (gap == 0 ? 0.5 : 0)), p);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}

// =============================================================================================== lines

/// The 2 px seam between zones.
class Seam extends StatelessWidget {
  const Seam({super.key, this.vertical = false});
  final bool vertical;

  @override
  Widget build(BuildContext context) => vertical
      ? const SizedBox(
          width: Stv.seam,
          child: ColoredBox(color: Stv.line),
        )
      : const SizedBox(
          height: Stv.seam,
          width: double.infinity,
          child: ColoredBox(color: Stv.line),
        );
}

/// The 1 px hairline between rows inside a zone (inset by the side margin).
class Hairline extends StatelessWidget {
  const Hairline({super.key, this.inset = Stv.x});
  final double inset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: inset),
    child: const SizedBox(
      height: 1,
      width: double.infinity,
      child: ColoredBox(color: Stv.hair),
    ),
  );
}

// =============================================================================================== text

/// Hack caps label (`CAPS` in the builder). [text] is upper-cased.
class Caps extends StatelessWidget {
  const Caps(
    this.text, {
    super.key,
    this.size = 12,
    this.color = Stv.paper,
    this.bold = true,
    this.ls = 8,
    this.maxLines = 1,
    this.textAlign,
  });

  final String text;
  final double size;
  final Color color;
  final bool bold;
  final double ls;
  final int? maxLines;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    Stv.caps(text),
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    textAlign: textAlign,
    style: Stv.capsStyle(size, color: color, bold: bold, ls: ls),
  );
}

/// Grey Hack field label above an input ("TITLE", "PRIORITY", …).
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 22,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Caps(text, size: 11, color: Stv.grey500, bold: false)),
        ?trailing,
      ],
    ),
  );
}

/// `( → )` — only where a row opens another screen.
class LinkMarker extends StatelessWidget {
  const LinkMarker({super.key, this.color = Stv.grey500});
  final Color color;

  @override
  Widget build(BuildContext context) => Text('( → )', style: Stv.monoStyle(13, color: color));
}

// =============================================================================================== press

/// Press feedback on pointer down: an ink control fills with
/// [Stv.selected] (or [fill]), or ([scale]) a white square scales to 0.97 —
/// 120 ms ease-out both ways, interruptible. No ink splash. Reduced
/// motion keeps the fill and drops the scale.
class PressFeedback extends StatefulWidget {
  const PressFeedback({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = false,
    this.fill = Stv.selected,
  });

  final Widget child;
  final bool enabled;
  final bool scale;
  final Color fill;

  @override
  State<PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<PressFeedback> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final on = _down && widget.enabled;
    final reduced = Motion.reduced(context);
    Widget child = widget.child;
    if (widget.scale) {
      if (!reduced) {
        child = AnimatedScale(scale: on ? 0.97 : 1, duration: Motion.press, curve: Motion.easeOut, child: child);
      }
    } else {
      child = AnimatedContainer(
        duration: reduced ? Duration.zero : Motion.press,
        curve: Motion.easeOut,
        color: on ? widget.fill : widget.fill.withAlpha(0),
        child: child,
      );
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: child,
    );
  }
}

/// A square tappable area with press feedback and no splash.
class Tap extends StatelessWidget {
  const Tap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.fill = Stv.selected,
    this.semanticLabel,
    this.button = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color fill;
  final String? semanticLabel;
  final bool button;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null || onLongPress != null;
    return Semantics(
      button: button && enabled,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: PressFeedback(enabled: enabled, fill: fill, child: child),
      ),
    );
  }
}

/// A 48 dp icon button with a design glyph.
class StvIconButton extends StatelessWidget {
  const StvIconButton(
    this.glyph, {
    super.key,
    required this.onPressed,
    this.tooltip,
    this.size = 20,
    this.color = Stv.paper,
    this.box = 48,
  });

  final StvGlyph glyph;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final Color color;
  final double box;

  @override
  Widget build(BuildContext context) {
    final b = Tap(
      onTap: onPressed,
      semanticLabel: tooltip,
      child: SizedBox.square(
        dimension: box,
        child: Center(
          child: StvIcon(glyph, size: size, color: onPressed == null ? Stv.grey500 : color),
        ),
      ),
    );
    return tooltip == null ? b : Tooltip(message: tooltip!, excludeFromSemantics: true, child: b);
  }
}

// =============================================================================================== buttons

enum StvButtonKind { primary, ghost, danger }

/// primary = accent square, ink caps (the one main action) · ghost = 1.5 px
/// line outline · danger = red outline, red caps.
class StvButton extends StatelessWidget {
  const StvButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.kind = StvButtonKind.primary,
    this.glyph,
    this.height = 48,
    this.expand = false,
    this.busy = false,
    this.padding = 20,
  });

  final String label;
  final VoidCallback? onPressed;
  final StvButtonKind kind;
  final StvGlyph? glyph;
  final double height;
  final bool expand;
  final bool busy;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final accent = Stv.accent(context);
    final enabled = onPressed != null && !busy;
    final (Color fill, Color fg, Color? stroke) = switch (kind) {
      StvButtonKind.primary => (enabled ? accent : Stv.line, enabled ? Stv.onAccent(context) : Stv.grey300, null),
      StvButtonKind.ghost => (Colors.transparent, enabled ? Stv.paper : Stv.grey500, Stv.line),
      StvButtonKind.danger => (Colors.transparent, enabled ? Stv.signal : Stv.grey500, enabled ? Stv.signal : Stv.line),
    };
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
        else if (glyph != null)
          StvIcon(glyph!, size: 16, color: fg, strokeWidth: 2),
        if (busy || glyph != null) const SizedBox(width: 10),
        Flexible(child: Caps(label, size: 13, color: fg)),
      ],
    );
    final box = Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: padding),
      decoration: BoxDecoration(
        color: fill,
        border: stroke == null ? null : Border.all(color: stroke, width: Stv.outline),
      ),
      child: content,
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                AppFeedback.light();
                onPressed!();
              }
            : null,
        child: kind == StvButtonKind.primary
            ? PressFeedback(enabled: enabled, scale: true, child: box)
            : PressFeedback(enabled: enabled, child: box),
      ),
    );
  }
}

/// The floating "+ NEW TASK" / "+ ADD ITEMS" square (56 dp, accent).
class StvFab extends StatelessWidget {
  const StvFab(this.label, {super.key, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) =>
      StvButton(label, onPressed: onPressed, glyph: StvGlyph.plus, height: 56, padding: 22);
}

// =============================================================================================== chips + tags

/// Choice chip: square, Hack caps; on = inverted (paper).
class StvChip extends StatelessWidget {
  const StvChip(
    this.label, {
    super.key,
    this.on = false,
    this.onTap,
    this.emoji,
    this.height = 36,
    this.size = 12,
    this.trailing,
  });

  final String label;
  final bool on;
  final VoidCallback? onTap;
  final String? emoji;
  final double height;
  final double size;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final fg = on ? Stv.ink : Stv.paper;
    return Semantics(
      selected: on,
      button: onTap != null,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: PressFeedback(
          enabled: onTap != null && !on,
          child: AnimatedContainer(
            duration: Motion.press,
            curve: Motion.easeOut,
            height: height,
            padding: EdgeInsets.only(left: emoji != null ? 12 : 14, right: 14),
            decoration: BoxDecoration(
              color: on ? Stv.paper : Colors.transparent,
              border: Border.all(color: on ? Stv.paper : Stv.line, width: Stv.outline),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (emoji != null) ...[
                  Text(emoji!, style: const TextStyle(fontSize: 15, height: 1.2)),
                  const SizedBox(width: 9),
                ],
                Text(
                  Stv.caps(label),
                  style: Stv.capsStyle(size, color: fg, bold: on, ls: 6),
                ),
                if (trailing != null) ...[const SizedBox(width: 6), trailing!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlined pill tag (DS UI/Tag): Hack caps, 1.5 px outline.
class StvTag extends StatelessWidget {
  const StvTag(
    this.label, {
    super.key,
    this.glyph,
    this.color = Stv.grey300,
    this.stroke = Stv.line,
    this.fill = Colors.transparent,
    this.height = 22,
  });

  final String label;
  final StvGlyph? glyph;
  final Color color;
  final Color stroke;
  final Color fill;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: stroke, width: Stv.outline),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (glyph != null) ...[StvIcon(glyph!, size: 11, color: color, strokeWidth: 1.4), const SizedBox(width: 5)],
        Text(Stv.caps(label), style: Stv.monoStyle(10, color: color, ls: 8, height: 1.1)),
      ],
    ),
  );
}

/// Inverted "TODAY" tag (priority today), filled with [color].
class TodayTag extends StatelessWidget {
  const TodayTag({super.key, this.color = Stv.paper});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    height: 18,
    padding: const EdgeInsets.symmetric(horizontal: 7),
    color: color,
    alignment: Alignment.center,
    child: Text('TODAY', style: Stv.capsStyle(10, color: color.computeLuminance() > 0.35 ? Stv.ink : Stv.paper)),
  );
}

/// Priority as data: TODAY = inverted tag; high/medium/low = 3 cells filled
/// 3/2/1; none = nothing. [colored]: in the priority's own colour
/// ([TodoPriority.badgeColor]: low blue, medium amber, high orange, today
/// red), as the task rows show it; otherwise paper.
class PriorityCells extends StatelessWidget {
  const PriorityCells({super.key, required this.priority, this.colored = false});
  final TodoPriority priority;
  final bool colored;

  Color get color => colored ? priority.badgeColor : Stv.paper;

  int get filled => switch (priority) {
    TodoPriority.high => 3,
    TodoPriority.medium => 2,
    TodoPriority.low => 1,
    _ => 0,
  };

  @override
  Widget build(BuildContext context) {
    if (priority == TodoPriority.today) {
      return Semantics(
        label: 'Priority today',
        child: ExcludeSemantics(child: TodayTag(color: color)),
      );
    }
    if (priority == TodoPriority.none) return const SizedBox.shrink();
    return Semantics(
      label: 'Priority ${priority.name}',
      child: SizedBox(
        width: 26,
        height: 8,
        child: Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Container(
                width: 6,
                height: 8,
                decoration: BoxDecoration(
                  color: i < filled ? color : Colors.transparent,
                  border: i < filled
                      ? null
                      : Border.all(color: colored ? color.withValues(alpha: 0.45) : Stv.grey500, width: 1),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// =============================================================================================== checkbox

/// Square checkbox. Done = accent square with an ink check. 48 dp target.
class StvCheckbox extends StatelessWidget {
  const StvCheckbox({super.key, required this.done, this.onTap, this.size = 22, this.tooltip});

  final bool done;
  final VoidCallback? onTap;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final accent = Stv.accent(context);
    final box = AnimatedContainer(
      duration: Motion.press,
      curve: Motion.easeOut,
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: done ? accent : Colors.transparent,
        border: done ? null : Border.all(color: Stv.grey300, width: Stv.outline),
      ),
      child: done
          ? Center(
              child: StvIcon(StvGlyph.check, size: size - 6, color: Stv.onAccent(context), strokeWidth: 2.2),
            )
          : null,
    );
    return Semantics(
      checked: done,
      button: onTap != null,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox.square(dimension: 48, child: Center(child: box)),
      ),
    );
  }
}

/// Round selection mark in multi-select mode (paper = selected).
class SelectMark extends StatelessWidget {
  const SelectMark({super.key, required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: Motion.press,
    curve: Motion.easeOut,
    width: 24,
    height: 24,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: selected ? Stv.accent(context) : Colors.transparent,
      border: selected ? null : Border.all(color: Stv.grey300, width: Stv.outline),
    ),
    child: selected
        ? Center(child: StvIcon(StvGlyph.check, size: 16, color: Stv.onAccent(context), strokeWidth: 2.2))
        : null,
  );
}

// =============================================================================================== header

/// Screen header: 56 dp under the status bar, ending on a seam.
/// [leading] replaces the mark (e.g. a close button in multi-select).
class StvHeader extends StatelessWidget {
  const StvHeader({
    super.key,
    this.title,
    this.titleWidget,
    this.mark = true,
    this.sub,
    this.actions = const [],
    this.leading,
  });

  final String? title;
  final Widget? titleWidget;
  final bool mark;
  final String? sub;
  final List<Widget> actions;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 56,
          child: Row(
            children: [
              if (leading != null) ...[
                const SizedBox(width: 12),
                leading!,
                const SizedBox(width: 4),
              ] else ...[
                const SizedBox(width: Stv.x),
                if (mark) ...[
                  const Padding(padding: EdgeInsets.only(top: 1), child: TodozMark(size: 16)),
                  const SizedBox(width: 12),
                ],
              ],
              Expanded(
                child:
                    titleWidget ??
                    Row(
                      children: [
                        Flexible(child: Caps(title ?? '', size: 15)),
                        if (sub != null) ...[
                          const SizedBox(width: 10),
                          Text(Stv.caps(sub!), style: Stv.monoStyle(12, color: Stv.grey500, ls: 4)),
                        ],
                      ],
                    ),
              ),
              ...actions,
              const SizedBox(width: 12),
            ],
          ),
        ),
        const Seam(),
      ],
    );
  }
}

// =============================================================================================== tab bar

/// Bottom navigation: "01 TASKS · 02 SHOPPING" on a seam, the active label
/// paper with a 2 px accent underline (cross-fades in [Motion.tab]).
class StvTabBar extends StatelessWidget {
  const StvTabBar({super.key, required this.index, required this.onSelect, this.labels = const ['Tasks', 'Shopping']});

  final int index;
  final ValueChanged<int> onSelect;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final accent = Stv.accent(context);
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    return Material(
      color: Stv.ink,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Seam(),
            SizedBox(
              height: 54,
              child: Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: i == index,
                        button: true,
                        label: labels[i],
                        excludeSemantics: true,
                        child: GestureDetector(
                          key: ValueKey('tab-${labels[i].toLowerCase()}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (i != index) AppFeedback.selection();
                            onSelect(i);
                          },
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('0${i + 1} ', style: Stv.monoStyle(13, color: Stv.grey500)),
                                IntrinsicWidth(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      AnimatedDefaultTextStyle(
                                        duration: Motion.tab,
                                        curve: Motion.easeOut,
                                        style: Stv.capsStyle(
                                          13,
                                          color: i == index ? Stv.paper : Stv.grey300,
                                          bold: false,
                                        ),
                                        child: Text(Stv.caps(labels[i])),
                                      ),
                                      const SizedBox(height: 4),
                                      AnimatedOpacity(
                                        duration: Motion.tab,
                                        curve: Motion.easeOut,
                                        opacity: i == index ? 1 : 0,
                                        child: Container(height: 2, color: accent),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================================== sheets

/// Bottom sheet route: slides up in 280 ms on the drawer curve over a 0.62
/// scrim, leaves in 200 ms. The sheet follows a downward drag and closes
/// past a third of its height or on a flick (> 300 px/s), else settles back.
/// Reduced motion: a short fade.
class StvSheetRoute<T> extends PopupRoute<T> {
  StvSheetRoute({required this.builder, this.fullHeight = false, this.topGap, this.onFlingUp, super.settings});

  final WidgetBuilder builder;
  final bool fullHeight;

  /// Called on an upward flick (e.g. task details → fullscreen).
  final VoidCallback? onFlingUp;

  /// Space left above a [fullHeight] sheet (defaults to 24 below the status bar).
  final double? topGap;

  @override
  Color? get barrierColor => Stv.scrim;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Close';

  @override
  Duration get transitionDuration => Motion.sheetIn;

  @override
  Duration get reverseTransitionDuration => Motion.sheetOut;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final mq = MediaQuery.of(context);
    final top = mq.viewPadding.top + (topGap ?? 24);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(top: top),
        child: _SheetDrag(
          route: this,
          child: fullHeight
              ? SizedBox(
                  height: mq.size.height - top,
                  child: Builder(builder: builder),
                )
              : Builder(builder: builder),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (Motion.reduced(context)) return FadeTransition(opacity: animation, child: child);
    final curved = CurvedAnimation(parent: animation, curve: Motion.easeDrawer, reverseCurve: Curves.easeInCubic);
    return SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(curved),
      child: child,
    );
  }

  AnimationController? get sheetController => controller;
}

class _SheetDrag extends StatefulWidget {
  const _SheetDrag({required this.route, required this.child});
  final StvSheetRoute route;
  final Widget child;

  @override
  State<_SheetDrag> createState() => _SheetDragState();
}

class _SheetDragState extends State<_SheetDrag> {
  double _dy = 0;
  final _key = GlobalKey();

  double get _height => (_key.currentContext?.size?.height ?? 600).clamp(1, double.infinity);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onVerticalDragUpdate: (d) => setState(() => _dy = (_dy + d.delta.dy).clamp(0, _height)),
      onVerticalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -Motion.flingVelocity && _dy < 8 && widget.route.onFlingUp != null) {
          setState(() => _dy = 0);
          widget.route.onFlingUp!();
        } else if (v > Motion.flingVelocity || _dy > _height / 3) {
          Navigator.of(context).maybePop();
        } else {
          setState(() => _dy = 0);
        }
      },
      onVerticalDragCancel: () => setState(() => _dy = 0),
      child: AnimatedContainer(
        key: _key,
        duration: _dy == 0 ? Motion.sheetOut : Duration.zero,
        curve: Motion.easeOut,
        transform: Matrix4.translationValues(0, _dy, 0),
        child: widget.child,
      ),
    );
  }
}

/// Shows a SteviaSource bottom sheet. [fullHeight] fills the screen below
/// the status bar (task details, editors, add overlay); otherwise the sheet
/// takes its content height.
Future<T?> showStvSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool fullHeight = false,
  double? topGap,
  VoidCallback? onFlingUp,
}) {
  return Navigator.of(
    context,
    rootNavigator: true,
  ).push<T>(StvSheetRoute<T>(builder: builder, fullHeight: fullHeight, topGap: topGap, onFlingUp: onFlingUp));
}

/// The sheet surface: 2 px paper top edge, handle, caps title on a seam,
/// optional right-aligned [meta] or [trailing], optional close button.
class StvSheetFrame extends StatelessWidget {
  const StvSheetFrame({
    super.key,
    required this.title,
    required this.child,
    this.meta,
    this.trailing,
    this.close = true,
    this.expand = false,
    this.onClose,
  });

  final String title;
  final Widget child;
  final String? meta;
  final Widget? trailing;
  final bool close;

  /// true when the sheet has a fixed height (child is wrapped in Expanded).
  final bool expand;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final head = SizedBox(
      height: 64,
      child: Stack(
        children: [
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: Center(child: Container(width: 32, height: 4, color: Stv.grey500)),
          ),
          Positioned(
            left: Stv.x,
            right: close ? 12 : Stv.x,
            top: 18,
            height: 48,
            child: Row(
              children: [
                Expanded(child: Caps(title, size: 13)),
                if (meta != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(Stv.caps(meta!), style: Stv.monoStyle(12, color: Stv.grey500, ls: 6)),
                  ),
                ?trailing,
                if (close)
                  StvIconButton(
                    StvGlyph.x,
                    tooltip: 'Close',
                    size: 18,
                    color: Stv.grey300,
                    onPressed: onClose ?? () => Navigator.of(context).maybePop(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return Material(
      color: Stv.sheet,
      child: Column(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 2, child: ColoredBox(color: Stv.paper)),
          head,
          const Seam(),
          if (expand) Expanded(child: child) else Flexible(child: child),
        ],
      ),
    );
  }
}

// =============================================================================================== dialogs

enum StvActionKind { text, primary, danger }

class StvAction<T> {
  const StvAction(this.label, this.value, {this.kind = StvActionKind.text, this.onPressed});
  final String label;
  final T value;
  final StvActionKind kind;

  /// Replaces the default "pop with [value]" (e.g. a Create that validates first).
  final VoidCallback? onPressed;
}

/// Centred dialog: square raised box with a paper top edge, Hack title,
/// Fira body, actions bottom right.
class StvDialog<T> extends StatelessWidget {
  const StvDialog({super.key, required this.title, this.body, this.content, required this.actions});

  final String title;
  final String? body;
  final Widget? content;
  final List<StvAction<T>> actions;

  @override
  Widget build(BuildContext context) {
    final accent = Stv.accent(context);
    return Dialog(
      backgroundColor: Stv.raised,
      insetPadding: const EdgeInsets.symmetric(horizontal: Stv.x, vertical: 24),
      shape: const RoundedRectangleBorder(),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 2, child: ColoredBox(color: Stv.paper)),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(Stv.caps(title), style: Stv.capsStyle(14)),
                  if (body != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      body!,
                      style: Stv.sansStyle(15, color: Stv.grey300, height: 22 / 15),
                    ),
                  ],
                  if (content != null) ...[const SizedBox(height: 18), content!],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in actions)
                  Semantics(
                    button: true,
                    label: a.label,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: a.onPressed ?? () => Navigator.of(context).pop(a.value),
                      child: PressFeedback(
                        scale: a.kind == StvActionKind.primary,
                        child: Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          decoration: BoxDecoration(
                            color: a.kind == StvActionKind.primary ? accent : Colors.transparent,
                            border: a.kind == StvActionKind.danger
                                ? Border.all(color: Stv.signal, width: Stv.outline)
                                : null,
                          ),
                          child: Align(
                            widthFactor: 1,
                            child: Text(
                              Stv.caps(a.label),
                              style: Stv.capsStyle(
                                13,
                                color: switch (a.kind) {
                                  StvActionKind.text => Stv.grey300,
                                  StvActionKind.primary => Stv.onAccent(context),
                                  StvActionKind.danger => Stv.signal,
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<T?> showStvDialog<T>(
  BuildContext context, {
  required String title,
  String? body,
  Widget? content,
  required List<StvAction<T>> actions,
}) {
  return showDialog<T>(
    context: context,
    barrierColor: Stv.dialogScrim,
    builder: (_) => StvDialog<T>(title: title, body: body, content: content, actions: actions),
  );
}

/// "Delete …?" with Cancel / red Delete. Returns true on delete.
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String body,
  String action = 'Delete',
}) async {
  final ok = await showStvDialog<bool>(
    context,
    title: title,
    body: body,
    actions: [
      const StvAction('Cancel', false),
      StvAction(action, true, kind: StvActionKind.danger),
    ],
  );
  return ok == true;
}

// =============================================================================================== snackbar

/// Snackbar: selected-grey box with a 2 px paper left edge, Fira text and
/// an underlined caps action.
SnackBar stvSnackBar(
  String text, {
  String? action,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 3),
  Widget? leading,
}) {
  return SnackBar(
    duration: duration,
    backgroundColor: Colors.transparent,
    elevation: 0,
    padding: EdgeInsets.zero,
    behavior: SnackBarBehavior.floating,
    content: _SnackContent(text: text, action: action, onAction: onAction, leading: leading),
  );
}

class _SnackContent extends StatelessWidget {
  const _SnackContent({required this.text, this.action, this.onAction, this.leading});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      decoration: const BoxDecoration(
        color: Stv.selected,
        border: Border(left: BorderSide(color: Stv.paper, width: 2)),
      ),
      padding: const EdgeInsets.only(left: 16),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: Stv.sansStyle(15)),
            ),
          ),
          if (action != null)
            Semantics(
              button: true,
              label: action,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onAction,
                child: Container(
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  alignment: Alignment.center,
                  child: IntrinsicWidth(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(Stv.caps(action!), style: Stv.capsStyle(13)),
                        const SizedBox(height: 4),
                        Container(height: 2, color: Stv.paper),
                      ],
                    ),
                  ),
                ),
              ),
            )
          else
            const SizedBox(width: 16),
        ],
      ),
    );
  }
}

// =============================================================================================== misc

/// Emoji in a square cell (lists, icons).
class EmojiCell extends StatelessWidget {
  const EmojiCell({super.key, required this.emoji, this.size = 44, this.fill = Stv.raised, this.selected = false});

  final String emoji;
  final double size;
  final Color fill;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: fill,
      border: selected ? Border.all(color: Stv.paper, width: 2) : null,
    ),
    child: Text(emoji, style: TextStyle(fontSize: size * 0.45, height: 1.2)),
  );
}

/// Grey system-keyboard spacer is not drawn: the real keyboard takes it.
/// A loading state in the SteviaSource look (thin bar, Hack caption).
class StvLoading extends StatelessWidget {
  const StvLoading({super.key, this.label = 'Loading'});
  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(Stv.caps(label), style: Stv.monoStyle(11, color: Stv.grey500, ls: 8)),
        const SizedBox(height: 14),
        const SizedBox(width: 120, height: 2, child: LinearProgressIndicator(minHeight: 2)),
      ],
    ),
  );
}
