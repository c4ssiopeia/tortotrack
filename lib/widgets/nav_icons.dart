// Tab bar icons of the app shell, ported 1:1 from inline SVGs (24×24 viewBox,
// stroke 2, round caps/joins). List, Graph and Settings come from
// docs/v0.6/mockup/*.dc.html, Today from the v0.7 icon choice.
//
// Drawn with a CustomPainter instead of Material icons so the shapes match the
// mockup exactly and no icon font or SVG package is needed.
import 'package:flutter/widgets.dart';

/// Which of the four shell icons to draw.
enum NavIconKind { today, list, graph, settings }

/// A 24×24 outline icon for the shell tab bar.
class NavIcon extends StatelessWidget {
  const NavIcon(this.kind, {super.key, required this.color, this.size = 24});

  final NavIconKind kind;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _NavIconPainter(kind, color)),
    );
  }
}

class _NavIconPainter extends CustomPainter {
  _NavIconPainter(this.kind, this.color);

  final NavIconKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // All coordinates below are in the SVG's 24×24 user space.
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(_path(kind), paint);
  }

  static Path _path(NavIconKind kind) {
    switch (kind) {
      case NavIconKind.today:
        // Sunrise (v0.7, owner's choice; replaces the mockup's turtle):
        // <path d="M3 19h18M7 19a5 5 0 0 1 10 0M12 6v4M4.5 11l2 2M19.5 11l-2 2"/>
        return Path()
          ..moveTo(3, 19)
          ..lineTo(21, 19)
          ..moveTo(7, 19)
          ..arcToPoint(const Offset(17, 19), radius: const Radius.circular(5))
          ..moveTo(12, 6)
          ..lineTo(12, 10)
          ..moveTo(4.5, 11)
          ..lineTo(6.5, 13)
          ..moveTo(19.5, 11)
          ..lineTo(17.5, 13);
      case NavIconKind.list:
        // <rect x="4" y="5" width="16" height="14" rx="2"/>
        // <path d="M4 10h16M4 14.5h16M10 10v9"/>
        return Path()
          ..addRRect(RRect.fromRectAndRadius(
              const Rect.fromLTWH(4, 5, 16, 14), const Radius.circular(2)))
          ..moveTo(4, 10)
          ..lineTo(20, 10)
          ..moveTo(4, 14.5)
          ..lineTo(20, 14.5)
          ..moveTo(10, 10)
          ..lineTo(10, 19);
      case NavIconKind.graph:
        // <path d="M4 6l5 5 4-3 7 9"/><path d="M4 20h16"/>
        return Path()
          ..moveTo(4, 6)
          ..lineTo(9, 11)
          ..lineTo(13, 8)
          ..lineTo(20, 17)
          ..moveTo(4, 20)
          ..lineTo(20, 20);
      case NavIconKind.settings:
        // <path d="M4 7h9M17 7h3M4 17h3M11 17h9"/>
        // <circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>
        return Path()
          ..moveTo(4, 7)
          ..lineTo(13, 7)
          ..moveTo(17, 7)
          ..lineTo(20, 7)
          ..moveTo(4, 17)
          ..lineTo(7, 17)
          ..moveTo(11, 17)
          ..lineTo(20, 17)
          ..addOval(Rect.fromCircle(center: const Offset(15, 7), radius: 2))
          ..addOval(Rect.fromCircle(center: const Offset(9, 17), radius: 2));
    }
  }

  @override
  bool shouldRepaint(_NavIconPainter old) =>
      old.kind != kind || old.color != color;
}
