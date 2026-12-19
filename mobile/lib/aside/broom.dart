import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A one-shot flourish on tap or a slow sweep while preparing a stream.
class Broom extends StatefulWidget {
  const Broom({super.key, this.onSweep});
  final VoidCallback? onSweep;
  @override
  State<Broom> createState() => _BroomState();
}

class _BroomState extends State<Broom> with SingleTickerProviderStateMixin {
  late final AnimationController controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.onSweep == null ? 1800 : 850),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      controller.stop();
      controller.value = 0;
    } else if (widget.onSweep == null && !controller.isAnimating) {
      controller.repeat();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.onSweep == null;
    final icon = AnimatedBuilder(
      animation: controller,
      builder: (_, child) {
        final t = controller.value;
        final curve = Curves.easeInOutBack.transform((t * 1.2).clamp(0, 1));
        final x = busy ? math.sin(2 * math.pi * t) : 0.0;
        return CustomPaint(
          size: Size.square(busy ? 64 : 32),
          painter: _BroomPainter(
            busy ? -.36 * x : curve * math.pi * 2,
            x,
            busy ? x.abs() : math.pow(math.sin(math.pi * t), 2).toDouble(),
          ),
        );
      },
    );
    if (busy) return ExcludeSemantics(child: icon);
    return IconButton(
      tooltip: 'Clean up ad',
      icon: icon,
      onPressed: () {
        HapticFeedback.lightImpact();
        if (!MediaQuery.disableAnimationsOf(context)) {
          controller.forward(from: 0);
        }
        widget.onSweep!();
      },
    );
  }
}

class _BroomPainter extends CustomPainter {
  _BroomPainter(this.angle, this.x, this.glow);
  final double angle, x, glow;
  @override
  void paint(Canvas c, Size size) {
    final s = size.width / 100;
    c.scale(s);
    c.translate(10 * x, 0);
    c.save();
    c.translate(50, 50);
    c.rotate(angle);
    c.translate(-50, -50);
    void line(
      double ax,
      double ay,
      double bx,
      double by,
      double width,
      int color,
    ) {
      c.drawLine(
        Offset(ax, ay),
        Offset(bx, by),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width
          ..color = Color(color),
      );
    }

    line(50, 54, 83, 10, 12, 0xffda6b34);
    line(50, 51, 81, 10, 6, 0xffffc37e);
    c.drawPath(
      Path()
        ..moveTo(35, 47)
        ..quadraticBezierTo(24, 57, 3, 54)
        ..quadraticBezierTo(15, 80, 44, 91)
        ..lineTo(50, 81)
        ..lineTo(49, 93)
        ..lineTo(62, 93)
        ..lineTo(66, 64)
        ..close(),
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xffffed83), Color(0xffffa128)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(const Rect.fromLTWH(8, 54, 54, 40)),
    );
    line(39, 59, 24, 69, 4, 0xffcf771e);
    line(48, 65, 37, 80, 4, 0xffcf771e);
    c.drawPath(
      Path()
        ..moveTo(29, 48)
        ..lineTo(39, 36)
        ..quadraticBezierTo(44, 30, 52, 36)
        ..lineTo(70, 49)
        ..quadraticBezierTo(76, 54, 71, 63)
        ..lineTo(65, 71)
        ..close(),
      Paint()..color = const Color(0xff24d6bc),
    );
    line(32, 48, 64, 68, 5, 0xff087e80);
    line(43, 39, 55, 46, 4, 0xffbffced);
    c.restore();
    void star(double x, double y, double r, int color) {
      c.save();
      c.translate(x, y);
      c.scale(r * (1 + glow * .65));
      c.drawPath(
        Path()
          ..moveTo(0, -1)
          ..quadraticBezierTo(.1, -.1, .8, 0)
          ..quadraticBezierTo(.1, .1, 0, 1)
          ..quadraticBezierTo(-.1, .1, -.8, 0)
          ..quadraticBezierTo(-.1, -.1, 0, -1),
        Paint()..color = Color(color),
      );
      c.restore();
    }

    star(25, 22, 12, 0xffffcf49);
    star(84, 74, 9, 0xff59dfc7);
  }

  @override
  bool shouldRepaint(_BroomPainter other) =>
      angle != other.angle || x != other.x || glow != other.glow;
}
