import 'package:flutter/material.dart';

/// The design's line glyphs (SteviaSource Player / Todoz builder icon set):
/// SVG paths on a 20 × 20 grid, 1.6 px round strokes, no fill.
enum StvGlyph {
  plus('M 10 4 L 10 16 M 4 10 L 16 10'),
  sliders('M 3 6 L 17 6 M 3 14 L 17 14 M 7 3.5 L 7 8.5 M 13 11.5 L 13 16.5'),
  bell('M 5 14 L 5 9 A 5 5 0 0 1 15 9 L 15 14 L 16.5 15.5 L 3.5 15.5 Z M 8.5 17.8 L 11.5 17.8'),
  clock('M 10 2.5 A 7.5 7.5 0 1 0 10 17.5 A 7.5 7.5 0 1 0 10 2.5 M 10 6 L 10 10 L 13 12'),
  cal('M 3 5 L 17 5 L 17 17 L 3 17 Z M 3 9 L 17 9 M 7 3 L 7 6.5 M 13 3 L 13 6.5'),
  clip('M 13.5 6 L 7.5 12 A 1.8 1.8 0 0 0 10 14.5 L 16 8.5 A 3.5 3.5 0 0 0 11 3.5 L 5 9.5 '
      'A 5 5 0 0 0 12 16.5 L 16.5 12'),
  link('M 8.5 11.5 L 11.5 8.5 M 9 5.5 L 10.5 4 A 3.2 3.2 0 0 1 16 8.5 L 14.5 10 M 11 14.5 L 9.5 16 '
      'A 3.2 3.2 0 0 1 4 11.5 L 5.5 10'),
  trash('M 3.5 5.5 L 16.5 5.5 M 8 5.5 L 8 3.5 L 12 3.5 L 12 5.5 M 5 5.5 L 6 17 L 14 17 L 15 5.5 '
      'M 8.5 8.5 L 8.5 14 M 11.5 8.5 L 11.5 14'),
  edit('M 4 16 L 4.5 12.5 L 13 4 L 16 7 L 7.5 15.5 Z M 11 6 L 14 9'),
  copy('M 7 7 L 16 7 L 16 17 L 7 17 Z M 4 13 L 4 3 L 13 3'),
  folder('M 2.5 5 L 8 5 L 9.5 7 L 17.5 7 L 17.5 16 L 2.5 16 Z'),
  undo('M 4 8 L 13 8 A 4 4 0 0 1 13 16 L 8 16 M 7.5 4.5 L 4 8 L 7.5 11.5'),
  open('M 11 3 L 17 3 L 17 9 M 17 3 L 9.5 10.5 M 14 12 L 14 17 L 3 17 L 3 6 L 8 6'),
  lock('M 5 9 L 15 9 L 15 17 L 5 17 Z M 7 9 L 7 6.5 A 3 3 0 0 1 13 6.5 L 13 9'),
  basket('M 2.5 8 L 17.5 8 L 15.5 17 L 4.5 17 Z M 6.5 8 L 9 3 M 13.5 8 L 11 3'),
  image('M 3 4 L 17 4 L 17 16 L 3 16 Z M 3 13 L 7.5 9 L 11 12 L 13 10.5 L 17 14'),
  doc('M 5 2.5 L 12 2.5 L 15.5 6 L 15.5 17.5 L 5 17.5 Z M 12 2.5 L 12 6 L 15.5 6'),
  swatch('M 3 3 L 9 3 L 9 9 L 3 9 Z M 11 3 L 17 3 L 17 9 L 11 9 Z M 3 11 L 9 11 L 9 17 L 3 17 Z '
      'M 11 11 L 17 11 L 17 17 L 11 17 Z'),
  swap('M 3 7 L 16 7 M 12.5 3.5 L 16 7 L 12.5 10.5 M 17 13 L 4 13 M 7.5 9.5 L 4 13 L 7.5 16.5'),
  tag('M 3 3 L 10 3 L 17 10 L 10 17 L 3 10 Z M 6.5 6.5 L 7 6.5'),
  warn('M 10 3 L 18 17 L 2 17 Z M 10 8 L 10 12 M 10 14.5 L 10 15'),
  globe('M 10 2.5 A 7.5 7.5 0 1 0 10 17.5 A 7.5 7.5 0 1 0 10 2.5 M 2.5 10 L 17.5 10 '
      'M 10 2.5 A 4 7.5 0 0 0 10 17.5 A 4 7.5 0 0 0 10 2.5'),
  selectAll('M 3 3 L 17 3 L 17 17 L 3 17 Z M 6.5 10 L 9 12.5 L 13.5 7.5'),
  chevRight('M 7.5 5 L 12.5 10 L 7.5 15'),
  back('M 16 10 L 4 10 M 8.5 5.5 L 4 10 L 8.5 14.5'),
  search('M 8.5 3 A 5.5 5.5 0 1 0 8.5 14 A 5.5 5.5 0 1 0 8.5 3 M 12.6 12.6 L 17 17'),
  drag('M 4 7 L 16 7 M 4 10.5 L 16 10.5 M 4 14 L 16 14'),
  full('M 3 7.5 L 3 3 L 7.5 3 M 12.5 3 L 17 3 L 17 7.5 M 17 12.5 L 17 17 L 12.5 17 M 7.5 17 L 3 17 L 3 12.5'),
  x('M 5 5 L 15 15 M 15 5 L 5 15'),
  chev('M 5 7.5 L 10 12.5 L 15 7.5'),
  chevUp('M 5 12.5 L 10 7.5 L 15 12.5'),
  check('M 4 10.5 L 8 14.5 L 16 5.5'),
  arrow('M 3 10 L 16 10 M 11.5 5.5 L 16 10 L 11.5 14.5'),
  refresh('M 16 10 A 6 6 0 1 1 13.5 5.2 M 13.8 2 L 13.8 5.5 L 10.3 5.5');

  const StvGlyph(this.d);

  /// SVG path data on the 20 × 20 grid.
  final String d;
}

/// One design glyph, scaled from 20 × 20 to [size]. The stroke stays at
/// [strokeWidth] (1.6 by default) for sizes up to 20 and scales above.
class StvIcon extends StatelessWidget {
  const StvIcon(
    this.glyph, {
    super.key,
    this.size = 20,
    this.color,
    this.strokeWidth = 1.6,
    this.semanticLabel,
  });

  final StvGlyph glyph;
  final double size;
  final Color? color;
  final double strokeWidth;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? Colors.white;
    final icon = SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _GlyphPainter(glyph, c, strokeWidth)),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: icon);
    return Semantics(label: semanticLabel, child: icon);
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color, this.strokeWidth);

  final StvGlyph glyph;
  final Color color;
  final double strokeWidth;

  static final _cache = <StvGlyph, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 20;
    final path = _cache.putIfAbsent(glyph, () => parseSvgPath(glyph.d));
    canvas.save();
    canvas.scale(s);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s > 1 ? strokeWidth : strokeWidth / s)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color || old.strokeWidth != strokeWidth;
}

/// Minimal SVG path parser for the glyph set: absolute `M`, `L`, `A`, `Z`
/// with space-separated numbers.
Path parseSvgPath(String d) {
  final t = d.trim().split(RegExp(r'\s+'));
  final path = Path();
  var i = 0;
  String cmd = 'M';
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    final tok = t[i];
    if (RegExp(r'^[MLAZ]$').hasMatch(tok)) {
      cmd = tok;
      i++;
      if (cmd == 'Z') {
        path.close();
        continue;
      }
    }
    switch (cmd) {
      case 'M':
        path.moveTo(n(), n());
        cmd = 'L';
      case 'L':
        path.lineTo(n(), n());
      case 'A':
        final rx = n(), ry = n(), rot = n(), large = n(), sweep = n(), x = n(), y = n();
        path.arcToPoint(
          Offset(x, y),
          radius: Radius.elliptical(rx, ry),
          rotation: rot,
          largeArc: large != 0,
          clockwise: sweep != 0,
        );
      default:
        i++;
    }
  }
  return path;
}
