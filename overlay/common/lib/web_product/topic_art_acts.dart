// Art for the Year 7 maths activities (act_0001 to act_0069), in the same style as topic_art.dart: a rounded badge with a
// gradient, white shapes and one yellow accent, drawn in code on a 100 x 100 canvas (no image files, no people or animals,
// no text). An activity that sits beside an older topic of the same subject shares that topic's badge (_actAlias).
import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Activities that are the same topic as an older (legacy) topic: they use its badge.
const Map<String, String> actAlias = {
  'act_0012': 'integer_operations',
  'act_0014': 'plane_transformations',
  'act_0015': 'fractions_ratios',
  'act_0018': 'decimals_percentages',
  'act_0020': 'probability_experiments',
  'act_0035': 'algebra_intro',
  'act_0044': 'area_perimeter_time',
  'act_0050': 'number_properties',
  'act_0056': 'ratio_rates',
  'act_0060': 'money_best_buys',
  'act_0063': 'data_displays',
  'act_0067': 'statistics_basics',
};

// One colour pair per outcome group (first act, last act, dark colour, light colour).
const List<(int, int, Color, Color)> _groups = [
  (1, 5, Color(0xFF5F3DC4), Color(0xFF9775FA)),
  (6, 10, Color(0xFFF76707), Color(0xFFFFA94D)),
  (11, 14, Color(0xFF1098AD), Color(0xFF3BC9DB)),
  (15, 19, Color(0xFFFF6B6B), Color(0xFFFF9E7A)),
  (20, 23, Color(0xFFE84F8C), Color(0xFFF58AB5)),
  (24, 28, Color(0xFFC2255C), Color(0xFFF783AC)),
  (29, 32, Color(0xFF2D9CDB), Color(0xFF56CCF2)),
  (33, 37, Color(0xFF7950F2), Color(0xFFB197FC)),
  (38, 42, Color(0xFF4C6EF5), Color(0xFF748FFC)),
  (43, 49, Color(0xFF0CA678), Color(0xFF38D9A9)),
  (50, 55, Color(0xFF6C5CE7), Color(0xFF8E7CF3)),
  (56, 59, Color(0xFF00A99D), Color(0xFF3CD2B5)),
  (60, 62, Color(0xFFE8920F), Color(0xFFFFC94D)),
  (63, 66, Color(0xFF2FB36B), Color(0xFF69DB9B)),
  (67, 69, Color(0xFF37B24D), Color(0xFF8CE99A)),
];

int? _num(String id) {
  if (!id.startsWith('act_')) return null;
  final n = int.tryParse(id.substring(4));
  return (n != null && n >= 1 && n <= 69) ? n : null;
}

/// Colours (dark, light) of an activity's badge, or null when [id] is not an activity.
(Color, Color)? actStyle(String id) {
  final n = _num(id);
  if (n == null) return null;
  for (final g in _groups) {
    if (n >= g.$1 && n <= g.$2) return (g.$3, g.$4);
  }
  return null;
}

const _gold = Color(0xFFFFE066);
Paint get _w => Paint()..color = Colors.white;
Paint get _g => Paint()..color = _gold;
Paint _ln(double w, [Color c = Colors.white]) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

void _rr(Canvas c, double x, double y, double w, double h, Paint p, [double r = 6]) =>
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), p);
void _l(Canvas c, double x1, double y1, double x2, double y2, Paint p) => c.drawLine(Offset(x1, y1), Offset(x2, y2), p);
void _dot(Canvas c, double x, double y, double r, Paint p) => c.drawCircle(Offset(x, y), r, p);
Path _poly(List<double> p) {
  final path = Path()..moveTo(p[0], p[1]);
  for (var i = 2; i < p.length; i += 2) {
    path.lineTo(p[i], p[i + 1]);
  }
  return path..close();
}

void _plus(Canvas c, double x, double y, double r, double w, [Color col = Colors.white]) {
  _l(c, x - r, y, x + r, y, _ln(w, col));
  _l(c, x, y - r, x, y + r, _ln(w, col));
}

/// Draws the white and yellow shapes of activity [id] (already resolved through [actAlias]).
void paintActGlyph(Canvas c, String id, Color dark) {
  switch (id) {
    case 'act_0001': // place value: columns of blocks, tallest on the left
      for (var col = 0; col < 3; col++) {
        for (var k = 0; k <= 2 - col; k++) {
          _rr(c, 18.0 + col * 26, 62.0 - k * 22, 22, 18, (col == 2) ? _g : _w, 5);
        }
      }
    case 'act_0002': // add and take away: a plus above a minus
      _plus(c, 50, 34, 17, 9);
      _l(c, 33, 70, 67, 70, _ln(9, _gold));
    case 'act_0003': // times and divide
      _l(c, 18, 34, 42, 58, _ln(9));
      _l(c, 42, 34, 18, 58, _ln(9));
      _l(c, 58, 46, 84, 46, _ln(8, _gold));
      _dot(c, 71, 33, 5, _g);
      _dot(c, 71, 59, 5, _g);
      _l(c, 22, 78, 78, 78, _ln(4, Colors.white70));
    case 'act_0004': // rounding: a number line and a jump to the nearest mark
      _l(c, 14, 62, 86, 62, _ln(5));
      for (final x in const [22.0, 50.0, 78.0]) {
        _l(c, x, 54, x, 70, _ln(5));
      }
      _dot(c, 36, 62, 7, _w);
      final p = Path()..moveTo(36, 50)..quadraticBezierTo(43, 24, 50, 48);
      c.drawPath(p, _ln(5, _gold));
      c.drawPath(_poly([44, 46, 56, 46, 50, 56]), _g);
    case 'act_0005': // order of operations: brackets round a lit dot
      final left = Path()..moveTo(34, 20)..quadraticBezierTo(14, 50, 34, 80);
      final right = Path()..moveTo(66, 20)..quadraticBezierTo(86, 50, 66, 80);
      c.drawPath(left, _ln(9));
      c.drawPath(right, _ln(9));
      _dot(c, 50, 50, 11, _g);
    case 'act_0006': // naming and measuring angles: a protractor
      c.drawArc(Rect.fromCircle(center: const Offset(50, 70), radius: 38), 3.1416, 3.1416, true, _w);
      c.drawArc(Rect.fromCircle(center: const Offset(50, 70), radius: 22), 3.1416, 3.1416, true, Paint()..color = dark);
      for (var i = 1; i < 6; i++) {
        final a = 3.1416 + i * 3.1416 / 6;
        _l(c, 50 + 28 * _cos(a), 70 + 28 * _sin(a), 50 + 36 * _cos(a), 70 + 36 * _sin(a), _ln(3, dark));
      }
      _l(c, 50, 70, 78, 40, _ln(5, _gold));
      _l(c, 10, 74, 90, 74, _ln(5));
    case 'act_0007': // angles on a line and at a point: a straight line with a ray and two arcs
      _l(c, 12, 70, 88, 70, _ln(6));
      _l(c, 50, 70, 70, 26, _ln(6));
      c.drawArc(Rect.fromCircle(center: const Offset(50, 70), radius: 22), -1.1, -2.0, false, _ln(5, _gold));
      c.drawArc(Rect.fromCircle(center: const Offset(50, 70), radius: 22), -1.1, 1.1, false, _ln(5, Colors.white70));
    case 'act_0008': // parallel lines cut by a transversal
      _l(c, 12, 36, 88, 36, _ln(6));
      _l(c, 12, 66, 88, 66, _ln(6));
      _l(c, 28, 84, 64, 18, _ln(6, _gold));
      c.drawArc(Rect.fromCircle(center: const Offset(54, 36), radius: 13), -1.07, 1.07, false, _ln(5));
      c.drawArc(Rect.fromCircle(center: const Offset(38, 66), radius: 13), -1.07, 1.07, false, _ln(5));
    case 'act_0010': // drawing shapes and circles
      c.drawCircle(const Offset(40, 56), 26, _ln(7));
      c.drawRect(const Rect.fromLTWH(48, 22, 34, 34), _ln(7, _gold));
      _dot(c, 40, 56, 4.5, _g);
    case 'act_0011': // negative numbers: a number line crossing zero
      _l(c, 12, 56, 88, 56, _ln(5));
      for (final x in const [24.0, 37.0, 63.0, 76.0]) {
        _l(c, x, 49, x, 63, _ln(4));
      }
      _dot(c, 50, 56, 8, _g);
      _l(c, 20, 28, 36, 28, _ln(7, _gold));
      _dot(c, 26, 78, 5, _w);
      _dot(c, 74, 78, 5, _w);
      _l(c, 68, 78, 80, 78, _ln(4, _gold));
    case 'act_0013': // plotting points: axes with a grid and one point lit
      _l(c, 20, 14, 20, 82, _ln(4, Colors.white70));
      _l(c, 14, 76, 86, 76, _ln(4, Colors.white70));
      for (final x in const [38.0, 56.0, 74.0]) {
        for (final y in const [58.0, 40.0, 22.0]) {
          _dot(c, x, y, 3.5, Paint()..color = Colors.white54);
        }
      }
      _dot(c, 56, 40, 8, _g);
      _l(c, 56, 40, 56, 76, _ln(3, _gold));
      _l(c, 56, 40, 20, 40, _ln(3, _gold));
    case 'act_0016': // mixed numbers: a whole circle and a half
      _dot(c, 32, 50, 22, _w);
      c.drawArc(Rect.fromCircle(center: const Offset(72, 50), radius: 17), -1.5708, 3.1416, true, _g);
      c.drawArc(Rect.fromCircle(center: const Offset(72, 50), radius: 17), 1.5708, 3.1416, true, _ln(3.5));
    case 'act_0017': // decimals: place-value blocks either side of the point
      _rr(c, 14, 30, 28, 40, _w, 7);
      _dot(c, 50, 66, 6, _g);
      _rr(c, 60, 38, 12, 32, _w, 4);
      _rr(c, 76, 52, 12, 18, _w, 4);
    case 'act_0019': // percentage of an amount: a bar, part of it lit
      _rr(c, 14, 40, 72, 24, _w, 8);
      c.save();
      c.clipRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(14, 40, 72, 24), const Radius.circular(8)));
      c.drawRect(const Rect.fromLTWH(14, 40, 30, 24), _g);
      c.restore();
      _l(c, 44, 32, 44, 72, _ln(3.5, dark));
      _dot(c, 28, 24, 6, _w);
      _dot(c, 60, 82, 6, _w);
      _l(c, 62, 22, 30, 84, _ln(4, Colors.white70));
    case 'act_0021': // listing outcomes: a tree of two steps
      _dot(c, 20, 50, 7, _w);
      for (final y in const [30.0, 70.0]) {
        _l(c, 20, 50, 48, y, _ln(4));
        _dot(c, 48, y, 6, _w);
        for (final y2 in [y - 11, y + 11]) {
          _l(c, 48, y, 78, y2, _ln(4));
          _dot(c, 80, y2, 6, y2 == 41 ? _g : _w);
        }
      }
    case 'act_0022': // experiments: tally marks
      for (var i = 0; i < 4; i++) {
        _l(c, 24.0 + i * 12, 24, 24.0 + i * 12, 58, _ln(6));
      }
      _l(c, 16, 52, 72, 30, _ln(6, _gold));
      for (var i = 0; i < 3; i++) {
        _l(c, 30.0 + i * 12, 70, 30.0 + i * 12, 84, _ln(6));
      }
    case 'act_0023': // Venn diagram: two circles overlapping
      _dot(c, 38, 50, 26, _ln(6));
      _dot(c, 62, 50, 26, _ln(6));
      c.save();
      c.clipPath(Path()..addOval(Rect.fromCircle(center: const Offset(38, 50), radius: 26)));
      _dot(c, 62, 50, 26, _g);
      c.restore();
    case 'act_0024': // add and take away fractions: a bar in quarters, plus sign
      for (var i = 0; i < 4; i++) {
        _rr(c, 14.0 + i * 18, 52, 16, 28, i < 3 ? (i == 2 ? _g : _w) : Paint()..color = Colors.white30, 4);
      }
      _plus(c, 50, 30, 11, 6);
    case 'act_0025': // multiply and divide fractions: an area grid with a lit block
      _rr(c, 18, 18, 64, 64, Paint()..color = Colors.white38, 6);
      _rr(c, 18, 18, 42, 42, _g, 6);
      final g = _ln(3, dark);
      for (final v in const [39.0, 60.0]) {
        _l(c, v, 18, v, 82, g);
      }
      for (final v in const [39.0, 60.0]) {
        _l(c, 18, v, 82, v, g);
      }
    case 'act_0026': // add and subtract decimals: two aligned rows with points
      for (var k = 0; k < 2; k++) {
        final y = 26.0 + k * 30;
        _rr(c, 20, y, 16, 20, _w, 4);
        _dot(c, 44, y + 17, 3.5, _g);
        _rr(c, 52, y, 16, 20, _w, 4);
        _rr(c, 72, y, 12, 20, _w, 4);
      }
      _l(c, 18, 82, 86, 82, _ln(5, _gold));
    case 'act_0027': // multiply and divide decimals: a times sign and a point
      _l(c, 18, 28, 46, 56, _ln(9));
      _l(c, 46, 28, 18, 56, _ln(9));
      _dot(c, 66, 70, 8, _g);
      _rr(c, 56, 24, 24, 34, _w, 6);
    case 'act_0028': // times ten, hundred, thousand: a one followed by zeros
      _rr(c, 14, 28, 10, 44, _w, 4);
      for (var i = 0; i < 3; i++) {
        c.drawOval(Rect.fromLTWH(32.0 + i * 20, 28, 16, 44), _ln(6, _gold));
      }
      _l(c, 18, 84, 82, 84, _ln(4, Colors.white70));
    case 'act_0029': // clocks and 24-hour time: a clock face
      _dot(c, 50, 50, 34, _w);
      for (var i = 0; i < 12; i++) {
        final a = i * 3.1416 / 6;
        _l(c, 50 + 26 * _sin(a), 50 - 26 * _cos(a), 50 + 30 * _sin(a), 50 - 30 * _cos(a), _ln(3, dark));
      }
      _l(c, 50, 50, 50, 28, _ln(5, dark));
      _l(c, 50, 50, 66, 58, _ln(5, const Color(0xFFE8920F)));
      _dot(c, 50, 50, 4, _g);
    case 'act_0030': // units of time: an hourglass
      c.drawPath(_poly([28, 16, 72, 16, 54, 50, 72, 84, 28, 84, 46, 50]), _w);
      c.drawPath(_poly([36, 24, 64, 24, 50, 44]), _g);
      c.drawPath(_poly([38, 78, 62, 78, 50, 62]), _g);
      _l(c, 24, 16, 76, 16, _ln(6));
      _l(c, 24, 84, 76, 84, _ln(6));
    case 'act_0031': // durations and timetables: rows with a lit one and an arrow
      for (var i = 0; i < 4; i++) {
        _rr(c, 16, 18.0 + i * 17, 68, 12, i == 1 ? _g : _w, 5);
      }
      _l(c, 24, 84, 76, 84, _ln(5));
      c.drawPath(_poly([72, 76, 86, 84, 72, 92]), _w);
    case 'act_0032': // time zones: a globe with meridians
      _dot(c, 50, 50, 34, _ln(6));
      c.drawOval(const Rect.fromLTWH(34, 16, 32, 68), _ln(4));
      _l(c, 50, 16, 50, 84, _ln(4));
      _l(c, 16, 50, 84, 50, _ln(4));
      _dot(c, 66, 36, 7, _g);
    case 'act_0033': // number patterns: stairs of dots
      for (var col = 0; col < 4; col++) {
        for (var k = 0; k <= col; k++) {
          _dot(c, 22.0 + col * 18, 76.0 - k * 16, 6, (k == col) ? _g : _w);
        }
      }
    case 'act_0034': // tables of values and graphs: a rising line on axes
      _l(c, 18, 16, 18, 82, _ln(4, Colors.white70));
      _l(c, 12, 76, 86, 76, _ln(4, Colors.white70));
      _l(c, 24, 66, 80, 22, _ln(6, _gold));
      for (final p in const [Offset(34, 58), Offset(52, 44), Offset(70, 30)]) {
        _dot(c, p.dx, p.dy, 6, _w);
      }
    case 'act_0036': // expressions from words: a letter n, a plus and a number tile
      _l(c, 18, 70, 18, 38, _ln(8));
      final n = Path()..moveTo(18, 48)..quadraticBezierTo(24, 34, 34, 34)..quadraticBezierTo(44, 34, 44, 48)..lineTo(44, 70);
      c.drawPath(n, _ln(8));
      _plus(c, 58, 52, 8, 6, _gold);
      _rr(c, 70, 38, 18, 28, _w, 6);
    case 'act_0037': // expanding brackets: a bracket with two arrows out
      final b = Path()..moveTo(34, 18)..quadraticBezierTo(14, 50, 34, 82);
      c.drawPath(b, _ln(9));
      _l(c, 42, 50, 78, 30, _ln(6, _gold));
      _l(c, 42, 50, 78, 70, _ln(6, _gold));
      _dot(c, 82, 28, 7, _w);
      _dot(c, 82, 72, 7, _w);
    case 'act_0038': // one-step equations: a balance
      _l(c, 50, 24, 50, 76, _ln(6));
      _l(c, 20, 30, 80, 30, _ln(6));
      c.drawPath(_poly([36, 84, 64, 84, 50, 70]), _w);
      _l(c, 28, 30, 20, 56, _ln(3.5));
      _l(c, 28, 30, 36, 56, _ln(3.5));
      _l(c, 72, 30, 64, 56, _ln(3.5));
      _l(c, 72, 30, 80, 56, _ln(3.5));
      c.drawArc(Rect.fromCenter(center: const Offset(28, 56), width: 24, height: 12), 0, 3.1416, true, _g);
      c.drawArc(Rect.fromCenter(center: const Offset(72, 56), width: 24, height: 12), 0, 3.1416, true, _w);
    case 'act_0039': // two-step equations: two steps up
      c.drawPath(_poly([16, 82, 16, 62, 38, 62, 38, 42, 60, 42, 60, 22, 84, 22, 84, 82]), _w);
      _dot(c, 27, 52, 6, _g);
      _dot(c, 49, 32, 6, _g);
    case 'act_0040': // trial and checking: a tick next to an open ring
      _dot(c, 28, 50, 15, _ln(7));
      _l(c, 50, 52, 64, 68, _ln(10, _gold));
      _l(c, 64, 68, 88, 28, _ln(10, _gold));
    case 'act_0041': // equations from word problems: a page of lines and an equals sign
      _rr(c, 18, 12, 64, 76, _w, 8);
      for (var i = 0; i < 3; i++) {
        _l(c, 28, 26.0 + i * 10, 28 + (i == 2 ? 20 : 40), 26.0 + i * 10, _ln(3.5, dark));
      }
      _l(c, 32, 62, 68, 62, _ln(6, _gold));
      _l(c, 32, 74, 68, 74, _ln(6, _gold));
    case 'act_0042': // using formulas: a cog
      c.save();
      c.translate(50, 50);
      for (var i = 0; i < 8; i++) {
        c.rotate(3.1416 / 4);
        _rr(c, -7, -42, 14, 16, _w, 3);
      }
      c.restore();
      _dot(c, 50, 50, 29, _w);
      _dot(c, 50, 50, 12, Paint()..color = dark);
      _dot(c, 50, 50, 6, _g);
    case 'act_0043': // metric lengths: a ruler
      _rr(c, 10, 34, 80, 32, _w, 7);
      for (var i = 0; i <= 8; i++) {
        _l(c, 18.0 + i * 8, 34, 18.0 + i * 8, i.isEven ? 52 : 46, _ln(3, dark));
      }
      _rr(c, 70, 34, 8, 32, _g, 2);
    case 'act_0045': // triangle and parallelogram area: a parallelogram holding a lit triangle
      c.drawPath(_poly([30, 24, 86, 24, 70, 76, 14, 76]), _w);
      c.drawPath(_poly([30, 24, 14, 76, 46, 76]), _g);
      _l(c, 30, 24, 30, 76, _ln(3, dark));
    case 'act_0046': // composite shapes: an L made of two blocks
      _rr(c, 16, 16, 30, 68, _w, 6);
      _rr(c, 46, 54, 38, 30, _g, 6);
      _l(c, 46, 54, 46, 84, _ln(3, dark));
    case 'act_0047': // circles, circumference and pi: a circle with a diameter
      _dot(c, 50, 50, 32, _ln(8));
      _l(c, 18, 50, 82, 50, _ln(6, _gold));
      _dot(c, 18, 50, 5, _g);
      _dot(c, 82, 50, 5, _g);
    case 'act_0048': // volume of prisms: a box
      c.drawPath(_poly([14, 38, 58, 38, 58, 84, 14, 84]), _w);
      c.drawPath(_poly([14, 38, 34, 18, 78, 18, 58, 38]), _g);
      c.drawPath(_poly([58, 38, 78, 18, 78, 64, 58, 84]), Paint()..color = Colors.white70);
    case 'act_0049': // mass, capacity and temperature: a thermometer
      _rr(c, 40, 12, 20, 56, _w, 10);
      _dot(c, 50, 74, 17, _w);
      _rr(c, 46, 34, 8, 40, _g, 3);
      _dot(c, 50, 74, 10, _g);
      for (final y in const [22.0, 34.0, 46.0]) {
        _l(c, 68, y, 80, y, _ln(4));
      }
    case 'act_0051': // divisibility tests: a divide sign and a tick
      _l(c, 14, 40, 56, 40, _ln(8));
      _dot(c, 35, 22, 6, _w);
      _dot(c, 35, 58, 6, _w);
      _l(c, 56, 62, 68, 76, _ln(9, _gold));
      _l(c, 68, 76, 88, 44, _ln(9, _gold));
    case 'act_0052': // primes and prime factors: a factor tree with lit leaves
      _l(c, 50, 24, 30, 54, _ln(5));
      _l(c, 50, 24, 70, 54, _ln(5));
      _l(c, 30, 54, 18, 80, _ln(5));
      _l(c, 30, 54, 42, 80, _ln(5));
      _dot(c, 50, 22, 9, _w);
      _dot(c, 30, 54, 8, _w);
      _dot(c, 70, 54, 9, _g);
      _dot(c, 18, 80, 8, _g);
      _dot(c, 42, 80, 8, _g);
    case 'act_0053': // squares and roots: a square and a root sign
      _rr(c, 12, 38, 40, 40, _w, 6);
      final r = Path()..moveTo(58, 60)..lineTo(66, 76)..lineTo(78, 24)..lineTo(92, 24);
      c.drawPath(r, _ln(7, _gold));
    case 'act_0054': // powers: squares growing
      _rr(c, 12, 62, 14, 14, _w, 3);
      _rr(c, 32, 48, 28, 28, _w, 5);
      _rr(c, 66, 20, 24, 24, _g, 4);
      _rr(c, 66, 50, 24, 24, _w, 4);
      _l(c, 14, 84, 88, 84, _ln(4, Colors.white70));
    case 'act_0055': // index laws and the zero power: a base with a small ring above
      _dot(c, 38, 60, 20, _ln(9));
      _dot(c, 72, 28, 10, _ln(6, _gold));
      _l(c, 62, 76, 86, 76, _ln(6, _gold));
      _l(c, 62, 86, 86, 86, _ln(6, _gold));
    case 'act_0057': // sharing in a ratio: a row of tiles split two to three
      for (var i = 0; i < 5; i++) {
        _rr(c, 10.0 + i * 16, 36, 14, 28, i < 2 ? _g : _w, 4);
      }
      _l(c, 42, 24, 42, 76, _ln(3.5, Colors.white70));
      _l(c, 14, 84, 86, 84, _ln(4, Colors.white70));
    case 'act_0058': // rates and speed: a gauge
      c.drawArc(Rect.fromCircle(center: const Offset(50, 64), radius: 36), 3.1416, 3.1416, false, _ln(9));
      c.drawArc(Rect.fromCircle(center: const Offset(50, 64), radius: 36), 4.7, 1.5, false, _ln(9, _gold));
      _l(c, 50, 64, 68, 40, _ln(6));
      _dot(c, 50, 64, 7, _w);
    case 'act_0059': // ratios in real situations: a measuring jug
      c.drawPath(_poly([24, 20, 76, 20, 68, 84, 32, 84]), _ln(6));
      c.drawPath(_poly([29, 52, 72, 52, 68, 84, 32, 84]), _g);
      for (final y in const [32.0, 42.0]) {
        _l(c, 76, y, 88, y, _ln(4));
      }
    case 'act_0061': // discounts and mark-ups: a price tag with a hole
      c.drawPath(_poly([14, 50, 36, 22, 82, 22, 82, 78, 36, 78]), _w);
      _dot(c, 38, 50, 7, Paint()..color = dark);
      _l(c, 56, 40, 56, 62, _ln(7, _gold));
      c.drawPath(_poly([46, 58, 66, 58, 56, 72]), _g);
    case 'act_0062': // budgets and change: a note and a coin
      _rr(c, 10, 22, 56, 36, _w, 7);
      _dot(c, 38, 40, 9, Paint()..color = dark);
      _dot(c, 62, 68, 18, _g);
      _dot(c, 62, 68, 10, _ln(4, const Color(0xFFB36B00)));
    case 'act_0064': // choosing a display: three small displays
      _rr(c, 12, 14, 34, 34, _w, 6);
      _rr(c, 54, 14, 34, 34, _w, 6);
      _rr(c, 12, 54, 76, 32, _w, 6);
      _rr(c, 18, 32, 6, 10, Paint()..color = dark, 2);
      _rr(c, 28, 24, 6, 18, _g, 2);
      c.drawArc(Rect.fromCircle(center: const Offset(71, 31), radius: 11), -1.5708, 3.9, true, Paint()..color = dark);
      c.drawArc(Rect.fromCircle(center: const Offset(71, 31), radius: 11), -1.5708, 1.5, true, _g);
      final ln = Path()..moveTo(20, 78)..lineTo(36, 66)..lineTo(52, 74)..lineTo(80, 60);
      c.drawPath(ln, _ln(4, dark));
    case 'act_0065': // dot plots and stem-and-leaf: a stem with leaves
      _l(c, 40, 16, 40, 84, _ln(5));
      for (var i = 0; i < 4; i++) {
        final y = 24.0 + i * 18;
        _l(c, 20, y, 32, y, _ln(5, Colors.white70));
        for (var k = 0; k < (i == 1 ? 4 : 2 + (i % 2)); k++) {
          _dot(c, 52.0 + k * 11, y, 4.5, i == 1 ? _g : _w);
        }
      }
    case 'act_0066': // samples and bias: a crowd of dots with a few picked
      for (var i = 0; i < 4; i++) {
        for (var j = 0; j < 4; j++) {
          final pick = (i == 1 && j == 1) || (i == 2 && j == 3) || (i == 3 && j == 0);
          _dot(c, 24.0 + i * 17, 24.0 + j * 17, pick ? 7 : 5, pick ? _g : Paint()..color = Colors.white70);
        }
      }
    case 'act_0068': // range and spread: a row of dots with the span marked
      _l(c, 16, 38, 84, 38, _ln(4, _gold));
      _l(c, 16, 28, 16, 48, _ln(4, _gold));
      _l(c, 84, 28, 84, 48, _ln(4, _gold));
      for (final x in const [16.0, 30.0, 44.0, 52.0, 66.0, 84.0]) {
        _dot(c, x, 68, 6, _w);
      }
      _l(c, 12, 82, 88, 82, _ln(4, Colors.white70));
    case 'act_0069': // comparing data sets: two box plots
      for (var k = 0; k < 2; k++) {
        final y = 24.0 + k * 34;
        final off = k * 14.0;
        _l(c, 14 + off, y + 10, 86, y + 10, _ln(4));
        _rr(c, 30 + off, y, 34, 20, k == 0 ? _w : _g, 5);
        _l(c, 48 + off, y - 2, 48 + off, y + 22, _ln(4, dark));
      }
  }
}

double _sin(double a) => math.sin(a);
double _cos(double a) => math.cos(a);
