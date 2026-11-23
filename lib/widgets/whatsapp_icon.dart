import 'dart:math' as math;

import 'package:flutter/material.dart';

/// WhatsApp's brand green.
const Color whatsAppGreen = Color(0xFF25D366);

/// Darker WhatsApp green for text/icons on light tinted backgrounds.
const Color whatsAppGreenDark = Color(0xFF1DA851);

/// The WhatsApp mark — a round speech bubble with a tail at the lower left
/// and a phone handset inside — drawn in code so it needs no extra package
/// or asset. Use it wherever an action opens WhatsApp, so it isn't mistaken
/// for a generic chat/SMS icon.
class WhatsAppIcon extends StatelessWidget {
  const WhatsAppIcon({super.key, this.size = 20, this.color});

  final double size;

  /// Defaults to the ambient [IconTheme] colour (so it follows a button's
  /// foreground colour), else WhatsApp green.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? whatsAppGreenDark;
    return Semantics(
      label: 'WhatsApp',
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _BubblePainter(c),
          child: Center(
            child: Padding(
              // Nudge the handset towards the bubble's optical centre.
              padding: EdgeInsets.only(left: size * 0.02, bottom: size * 0.04),
              child: Icon(Icons.call_rounded, size: size * 0.46, color: c),
            ),
          ),
        ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.085;
    final center = Offset(s * 0.52, s * 0.48);
    final r = s * 0.40;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    // Ring, open at the lower left where the tail joins it.
    const gapStart = math.pi * 0.62; // ~112°
    const gapSweep = math.pi * 0.26;
    final rect = Rect.fromCircle(center: center, radius: r);
    final path = Path()
      ..addArc(rect, gapStart + gapSweep, 2 * math.pi - gapSweep);

    // Tail: from the end of the ring, out to a point, back to the start.
    Offset onRing(double a) =>
        Offset(center.dx + r * math.cos(a), center.dy + r * math.sin(a));
    final a = onRing(gapStart);
    final b = onRing(gapStart + gapSweep);
    final tip = Offset(s * 0.08, s * 0.92);
    path
      ..moveTo(a.dx, a.dy)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(b.dx, b.dy);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.color != color;
}
