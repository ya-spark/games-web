// Original flat art for the Year 7 maths topics: one rounded badge per topic, drawn in code (no image files, no
// people or animals): a bright gradient, white shapes and one yellow accent. The same colours on every site, in light
// and dark (the badge has its own background). Drawn on a 100 x 100 canvas and scaled.
import 'package:flutter/material.dart';

import 'topic_art_acts.dart';

class TopicArt extends StatelessWidget {
  const TopicArt(this.topicId, {super.key, this.size = 36});
  final String topicId;
  final double size;

  /// Whether this topic has its own art (others keep the plain icon).
  static bool has(String topicId) => _style.containsKey(topicId) || actStyle(topicId) != null;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          key: Key('web.art.$topicId'),
          width: size,
          height: size,
          child: CustomPaint(painter: _ArtPainter(actAlias[topicId] ?? topicId)),
        ),
      );
}

const _accent = Color(0xFFFFE066);
const _style = <String, (Color, Color)>{
  'number_properties': (Color(0xFF6C5CE7), Color(0xFF8E7CF3)),
  'decimals_percentages': (Color(0xFFFF7A59), Color(0xFFFFA25A)),
  'ratio_rates': (Color(0xFF00A99D), Color(0xFF3CD2B5)),
  'area_perimeter_time': (Color(0xFF2D9CDB), Color(0xFF56CCF2)),
  'probability_experiments': (Color(0xFFE84F8C), Color(0xFFF58AB5)),
  'plane_transformations': (Color(0xFF4C6EF5), Color(0xFF748FFC)),
  'data_displays': (Color(0xFF2FB36B), Color(0xFF69DB9B)),
  'money_best_buys': (Color(0xFFE8920F), Color(0xFFFFC94D)),
  'fractions_ratios': (Color(0xFFFF6B6B), Color(0xFFFF9E7A)),
  'algebra_intro': (Color(0xFF7950F2), Color(0xFFB197FC)),
  'integer_operations': (Color(0xFF1098AD), Color(0xFF3BC9DB)),
  'angles_triangles': (Color(0xFFF76707), Color(0xFFFFA94D)),
  'statistics_basics': (Color(0xFF37B24D), Color(0xFF8CE99A)),
};

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.id);
  final String id;

  Paint get _white => Paint()..color = Colors.white;
  Paint get _gold => Paint()..color = _accent;
  Paint _line(double w, [Color c = Colors.white]) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    final s = _style[id] ?? actStyle(id);
    if (s == null) return;
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final box = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 100, 100), const Radius.circular(26));
    canvas.drawRRect(
      box,
      Paint()
        ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [s.$2, s.$1])
            .createShader(const Rect.fromLTWH(0, 0, 100, 100)),
    );
    canvas.clipRRect(box);
    // A soft highlight in the top corner gives the flat badge some depth.
    canvas.drawCircle(const Offset(18, 12), 34, Paint()..color = Colors.white.withValues(alpha: 0.16));
    _glyph(canvas, s.$1);
    canvas.restore();
  }

  void _rr(Canvas c, double x, double y, double w, double h, Paint p, [double r = 6]) =>
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), p);

  void _glyph(Canvas c, Color dark) {
    if (id.startsWith('act_')) return paintActGlyph(c, id, dark);
    switch (id) {
      case 'number_properties': // building blocks: a 3 x 3 grid of tiles, one lit
        for (var r = 0; r < 3; r++) {
          for (var k = 0; k < 3; k++) {
            _rr(c, 20.0 + k * 22, 20.0 + r * 22, 18, 18, r == 1 && k == 1 ? _gold : _white, 5);
          }
        }
      case 'decimals_percentages': // the percent sign
        c.drawCircle(const Offset(33, 33), 11, _line(7));
        c.drawCircle(const Offset(67, 67), 11, _line(7));
        c.drawLine(const Offset(70, 26), const Offset(30, 74), _line(8, _accent));
      case 'ratio_rates': // two bars in the ratio 2 : 3, with a balance dot
        _rr(c, 18, 28, 40, 18, _white, 9);
        _rr(c, 18, 54, 60, 18, _gold, 9);
        c.drawCircle(const Offset(82, 37), 5, _white);
      case 'area_perimeter_time': // a rectangle with a unit grid
        _rr(c, 18, 24, 64, 52, _white, 8);
        final g = _line(3, const Color(0xFF2D9CDB));
        for (var i = 1; i < 4; i++) {
          c.drawLine(Offset(18.0 + i * 16, 24), Offset(18.0 + i * 16, 76), g);
        }
        c.drawLine(const Offset(18, 50), const Offset(82, 50), g);
        c.drawCircle(const Offset(74, 70), 11, _gold);
        c.drawLine(const Offset(74, 70), const Offset(74, 63), _line(3.5, const Color(0xFF8A5A00)));
        c.drawLine(const Offset(74, 70), const Offset(79, 72), _line(3.5, const Color(0xFF8A5A00)));
      case 'probability_experiments': // a die
        _rr(c, 20, 20, 60, 60, _white, 14);
        final pip = Paint()..color = const Color(0xFFE84F8C);
        for (final o in const [Offset(36, 36), Offset(64, 36), Offset(50, 50), Offset(36, 64), Offset(64, 64)]) {
          c.drawCircle(o, 6.5, pip);
        }
        c.drawCircle(const Offset(80, 22), 8, _gold);
      case 'plane_transformations': // axes with a triangle and its flip
        c.drawLine(const Offset(50, 14), const Offset(50, 86), _line(4, Colors.white70));
        c.drawLine(const Offset(14, 50), const Offset(86, 50), _line(4, Colors.white70));
        final t1 = Path()..moveTo(58, 44)..lineTo(80, 44)..lineTo(58, 22)..close();
        final t2 = Path()..moveTo(58, 56)..lineTo(80, 56)..lineTo(58, 78)..close();
        c.drawPath(t1, _white);
        c.drawPath(t2, _gold);
      case 'data_displays': // a bar chart
        _rr(c, 18, 50, 16, 30, _white, 5);
        _rr(c, 42, 30, 16, 50, _gold, 5);
        _rr(c, 66, 40, 16, 40, _white, 5);
        c.drawLine(const Offset(14, 82), const Offset(86, 82), _line(4, Colors.white70));
      case 'money_best_buys': // a stack of coins
        for (var i = 0; i < 3; i++) {
          final y = 66.0 - i * 15;
          c.drawOval(Rect.fromLTWH(22, y - 2, 56, 24), Paint()..color = const Color(0xFFB36B00));
          c.drawOval(Rect.fromLTWH(22, y - 8, 56, 24), i == 2 ? _gold : _white);
        }
        c.drawLine(const Offset(50, 24), const Offset(50, 34), _line(4, const Color(0xFFB36B00)));
      case 'fractions_ratios': // a pie with a slice taken out
        c.drawCircle(const Offset(48, 52), 32, _white);
        final slice = Path()
          ..moveTo(48, 52)
          ..lineTo(48, 20)
          ..arcTo(Rect.fromCircle(center: const Offset(48, 52), radius: 32), -1.5708, 1.5708, false)
          ..close();
        c.drawPath(slice.shift(const Offset(6, -6)), _gold);
      case 'algebra_intro': // x with a small equals sign
        c.drawLine(const Offset(24, 26), const Offset(60, 74), _line(11));
        c.drawLine(const Offset(60, 26), const Offset(24, 74), _line(11, _accent));
        c.drawLine(const Offset(70, 40), const Offset(86, 40), _line(5));
        c.drawLine(const Offset(70, 54), const Offset(86, 54), _line(5));
      case 'integer_operations': // plus and minus
        c.drawLine(const Offset(30, 34), const Offset(30, 66), _line(9));
        c.drawLine(const Offset(14, 50), const Offset(46, 50), _line(9));
        c.drawLine(const Offset(58, 50), const Offset(88, 50), _line(9, _accent));
      case 'angles_triangles': // a triangle with an angle arc
        final t = Path()..moveTo(18, 76)..lineTo(82, 76)..lineTo(34, 24)..close();
        c.drawPath(t, _white);
        c.drawArc(Rect.fromCircle(center: const Offset(18, 76), radius: 22), -0.9, 0.9, false, _line(6, _accent));
      case 'statistics_basics': // a dot plot
        c.drawLine(const Offset(14, 78), const Offset(86, 78), _line(4, Colors.white70));
        const cols = [2, 3, 5, 3, 1];
        for (var i = 0; i < cols.length; i++) {
          for (var j = 0; j < cols[i]; j++) {
            c.drawCircle(Offset(24.0 + i * 13, 68.0 - j * 13), 5.5, i == 2 ? _gold : _white);
          }
        }
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.id != id;
}
