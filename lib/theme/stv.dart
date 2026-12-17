import 'package:flutter/material.dart';

/// SteviaSource dark design tokens for Todoz ("SteviaSource dark",
/// `Todoz_SteviaSource.figcraft`, page "Components").
///
/// Ink screens, greys, paper; 2 px [line] seams only between zones, 1 px
/// [hair] lines between rows. Square shapes everywhere (pill tags are the
/// one exception). [signal] red is only for overdue and destructive actions.
///
/// The user's theme colour (Settings → Theme color) is the *accent*: it
/// replaces paper on checkboxes, the active tab and the primary button and
/// lives in `Theme.of(context).colorScheme.primary` / `onPrimary`
/// (see [Stv.accent]). Everything else uses these fixed tokens.
abstract final class Stv {
  static const ink = Color(0xFF0A0A0A); // screens
  static const sheet = Color(0xFF0F0F0F); // sheets
  static const raised = Color(0xFF151515); // fields, tiles off, cells
  static const selected = Color(0xFF1F1F1F); // selected row, snackbar
  static const hair = Color(0xFF262626); // 1 px between rows
  static const line = Color(0xFF4A4A4A); // 2 px seams, outlines
  static const grey700 = Color(0xFF474747); // meta on paper
  static const grey500 = Color(0xFF686868); // labels, counts
  static const grey300 = Color(0xFFA3A3A3); // meta, secondary
  static const paper = Color(0xFFFFFFFF); // text, primary, active
  static const signal = Color(0xFFFF5C5C); // overdue + delete only
  static const signalTint = Color(0xFF170B0B); // overdue row
  static const keyboard = Color(0xFF141414);
  static const scrim = Color(0x9E000000); // 0.62
  static const dialogScrim = Color(0xB3000000); // 0.7

  static const seam = 2.0;
  static const hairline = 1.0;
  static const outline = 1.5;

  /// Side margin and content width basis of the 412 dp frames.
  static const x = 24.0;

  /// Default accent (Paper = SteviaSource mono).
  static const defaultAccent = paper;

  static const mono = 'Hack';
  static const sans = 'Fira Sans';

  /// The accent fill (checkbox, active tab, primary button).
  static Color accent(BuildContext context) => Theme.of(context).colorScheme.primary;

  /// Ink/paper that reads on [accent].
  static Color onAccent(BuildContext context) => Theme.of(context).colorScheme.onPrimary;

  // ---- type ---------------------------------------------------------------------------------------------

  /// Hack, for labels, meta, dates and counts. [ls] is letter spacing in
  /// percent of the font size (the design's `letterSpacing: 8%`).
  static TextStyle monoStyle(
    double size, {
    Color color = grey300,
    FontWeight weight = FontWeight.w400,
    double ls = 0,
    double height = 1.3,
    TextDecoration? decoration,
  }) =>
      TextStyle(
        fontFamily: mono,
        fontSize: size,
        color: color,
        fontWeight: weight,
        letterSpacing: size * ls / 100,
        height: height,
        decoration: decoration,
        decorationColor: color,
      );

  /// Hack caps label (the design's `CAPS`: 8 % spacing, bold by default).
  /// The text itself must already be upper case (see [caps]).
  static TextStyle capsStyle(double size, {Color color = paper, bool bold = true, double ls = 8}) =>
      monoStyle(size, color: color, weight: bold ? FontWeight.w700 : FontWeight.w400, ls: ls);

  /// Fira Sans, for titles and running text.
  static TextStyle sansStyle(
    double size, {
    Color color = paper,
    FontWeight weight = FontWeight.w400,
    double height = 1.3,
    TextDecoration? decoration,
    FontStyle? fontStyle,
  }) =>
      TextStyle(
        fontFamily: sans,
        fontSize: size,
        color: color,
        fontWeight: weight,
        height: height,
        decoration: decoration,
        decorationColor: color,
        fontStyle: fontStyle,
      );

  /// Upper-cases UI copy for Hack labels.
  static String caps(String s) => s.toUpperCase();
}

/// Motion tokens (the `animate` decision order applied to Todoz):
///
/// * Animate only what answers the user or explains a change of place:
///   press feedback, sheets entering/leaving, the swipe reveal, the undo
///   snackbar, the tab underline and the splash heartbeat. Lists, rows and
///   text never animate in.
/// * Curves: strong ease-out for anything that answers or enters, the
///   drawer curve for sheets; no bounce, no overshoot (square, quiet look).
/// * Durations stay short (120–280 ms) so repeated actions never wait.
/// * Everything is interruptible: implicit animations retarget from the
///   current value; sheets follow the finger and resume from where it let go.
/// * Exits are faster than entrances. Reduced motion (system setting):
///   slides become short fades, nothing scales or pulses.
abstract final class Motion {
  /// Strong ease-out for UI that enters or answers.
  static const easeOut = Cubic(0.23, 1, 0.32, 1);

  /// Drawer curve for sheets.
  static const easeDrawer = Cubic(0.32, 0.72, 0, 1);

  static const press = Duration(milliseconds: 120);
  static const sheetIn = Duration(milliseconds: 280);
  static const sheetOut = Duration(milliseconds: 200);
  static const tab = Duration(milliseconds: 200);
  static const snack = Duration(milliseconds: 220);
  static const reducedFade = Duration(milliseconds: 120);

  /// Swipe-down velocity (px/s) that closes a sheet (project rule: 300).
  static const flingVelocity = 300.0;

  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}
