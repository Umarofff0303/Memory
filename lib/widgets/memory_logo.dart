import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Custom painted brand emblem for the Memory vocabulary platform.
class MemoryLogo extends StatelessWidget {
  const MemoryLogo({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MemoryLogoPainter(),
      ),
    );
  }
}

class _MemoryLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(w * 0.28));

    // Deep teal studio gradient background
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF0F5C6E),
          Color(0xFF14748B),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, bgPaint);

    // Subtle secondary card layer edge on top-right
    final backCardPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.16);
    final backCard = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.22, h * 0.14, w * 0.62, h * 0.56),
      Radius.circular(w * 0.14),
    );
    canvas.drawRRect(backCard, backCardPaint);

    // Stylized geometric "M" monogram
    final mPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.115
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(w * 0.25, h * 0.72)
      ..lineTo(w * 0.25, h * 0.34)
      ..lineTo(w * 0.50, h * 0.56)
      ..lineTo(w * 0.75, h * 0.34)
      ..lineTo(w * 0.75, h * 0.72);
    canvas.drawPath(path, mPaint);

    // Warm coral spark dot on top-right corner of the card
    final dotPaint = Paint()..color = AppTheme.tertiary;
    canvas.drawCircle(Offset(w * 0.77, h * 0.22), w * 0.095, dotPaint);
    final dotRingPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.03;
    canvas.drawCircle(Offset(w * 0.77, h * 0.22), w * 0.095, dotRingPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
