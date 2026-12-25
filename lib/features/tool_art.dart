import 'package:flutter/material.dart';

class ToolArt extends StatelessWidget {
  const ToolArt(this.feature, {super.key, this.icon, this.size = 34});
  final String feature;
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: icon == null
            ? CustomPaint(painter: _PortraitArt(feature))
            : Icon(icon, size: size * .72, color: Colors.white70),
      );
}

class _PortraitArt extends CustomPainter {
  const _PortraitArt(this.key);
  final String key;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Lighter guide lines keep the edited area legible at toolbar scale.
    void draw(Path p, [bool guide = false]) {
      canvas.drawPath(
          p,
          pen
            ..color = guide ? Colors.white54 : Colors.white
            ..strokeWidth = guide ? 1.45 : 1.85);
    }

    void line(double x, double y, double u, double v, [bool guide = false]) =>
        draw(
            Path()
              ..moveTo(x, y)
              ..lineTo(u, v),
            guide);
    void arc(double x, double y, double a, double b, double u, double v,
            [bool guide = false]) =>
        draw(
            Path()
              ..moveTo(x, y)
              ..quadraticBezierTo(a, b, u, v),
            guide);
    void ring(double x, double y, double r, [bool guide = false]) => draw(
        Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r)),
        guide);
    void star(double x, double y) {
      line(x - 3, y, x + 3, y);
      line(x, y - 4, x, y + 4);
    }

    void arrow(double x, double y, double dx, double dy) {
      final d = Offset(dx, dy);
      final end = Offset(x, y) + d;
      final unit = d / d.distance;
      final wing = Offset(-unit.dy, unit.dx) * 2.5;
      final base = end - unit * 3;
      line(x, y, end.dx, end.dy);
      draw(Path()..addPolygon([base + wing, end, base - wing], false));
    }

    void sides(double y, {bool inward = false}) {
      arrow(inward ? 2 : 9, y, inward ? 7 : -7, 0);
      arrow(inward ? 38 : 31, y, inward ? -7 : 7, 0);
    }

    const signs = [-1.0, 1.0];
    if (key.startsWith('body.')) {
      ring(20, 6, 4, key != 'body.head');
      for (final s in signs) {
        double x(double n) => 20 + s * n;
        draw(
            Path()
              ..moveTo(x(2), 11)
              ..quadraticBezierTo(x(9), 11, x(9), 15)
              ..lineTo(x(10), 21),
            key != 'body.arms');
        draw(
            Path()
              ..moveTo(x(6), 15)
              ..cubicTo(x(3), 22, x(8), 21, x(6), 29)
              ..lineTo(x(4), 37),
            key != 'body.curve');
        line(x(1), 26, x(2), 37, true);
      }
      switch (key) {
        case 'body.head':
          sides(6, inward: true);
        case 'body.waist':
          sides(19, inward: true);
        case 'body.shoulders':
          sides(10);
        case 'body.legWidth':
          sides(30);
        case 'body.legs':
          arrow(32, 25, 0, 12);
        case 'body.height':
          arrow(34, 35, 0, -31);
        case 'body.waistPosition':
          line(9, 19, 31, 19);
        case 'body.legPosition':
          line(9, 25, 31, 25);
        case 'body.curve':
          arc(10, 15, 6, 21, 10, 27);
      }
      return;
    }
    if (key.startsWith('hair.')) {
      for (final s in signs) {
        double x(double n) => 20 + s * n;
        draw(Path()
          ..moveTo(20, 9)
          ..cubicTo(x(16), 9, x(10), 25, x(16), 33)
          ..quadraticBezierTo(x(10), 36, x(6), 33));
        arc(x(9), 20, x(9), 30, 20, 33, true);
        arc(20, 13, x(3), 18, x(9), 19, key != 'hair.line');
        if (key == 'hair.thickness' || key == 'hair.smooth') {
          arc(x(7), 14, x(12), 19, x(11), 30);
        }
      }
      switch (key) {
        case 'hair.volume':
          arrow(20, 7, 0, -6);
        case 'hair.line':
          arrow(20, 25, 0, -8);
        case 'hair.shine':
          star(32, 10);
        case 'hair.color':
          draw(Path()
            ..moveTo(31, 3)
            ..cubicTo(19, 20, 43, 20, 31, 3));
        case 'hair.flyaways':
          arc(5, 19, 1, 8, 13, 6);
        case 'hair.thickness':
          sides(6);
      }
      return;
    }
    if (key.startsWith('Mũi|') || key == 'face.noseWings') {
      arc(18, 5, 18, 15, 14, 22);
      arc(14, 22, 20, 27, 26, 22);
      for (final s in signs) {
        arc(20 + s * 8, 19, 20 + s * 13, 27, 20 + s * 5, 27,
            key != 'face.noseWings');
      }
      switch (key) {
        case 'Mũi|Thu nhỏ':
          sides(15, inward: true);
        case 'Mũi|Chiều dài':
          arrow(26, 5, 0, 12);
        case 'Mũi|Sống mũi':
          arrow(25, 17, 0, -12);
        default:
          sides(32, inward: true);
      }
      return;
    }
    if (key.startsWith('Môi|') ||
        const ['face.philtrum', 'skin.teeth', 'makeup.lips'].contains(key)) {
      final teeth = key == 'skin.teeth';
      for (final s in signs) {
        final x = 20 + 12 * s;
        arc(x, 21, 20 + 5 * s, 14, 20, 18);
        arc(x, 21, 20 + 8 * s, 29, 20, 29);
        arc(x, 21, 20 + 6 * s, 22, 20, 21);
        if (teeth) arc(x, 21, 20 + 6 * s, 26, 20, 25);
      }
      switch (key) {
        case 'Môi|Độ rộng':
          sides(14);
        case 'Môi|Kích cỡ':
          arrow(29, 13, 6, -6);
          arrow(11, 29, -6, 6);
        case 'Môi|Độ dày':
          arrow(20, 14, 0, -8);
          arrow(20, 31, 0, 7);
        case 'face.philtrum':
          arc(15, 4, 20, 8, 25, 4, true);
          arrow(20, 8, 0, 6);
        case 'skin.teeth':
          star(31, 10);
      }
      return;
    }
    if (key.startsWith('Lông mày') ||
        key == 'face.browGap' ||
        key == 'makeup.brows') {
      for (final s in signs) {
        arc(20 + s * 5, 20, 20 + s * 11, 14, 20 + s * 17, 19);
        arc(20 + s * 5, 25, 20 + s * 11, 29, 20 + s * 16, 24, true);
      }
      switch (key) {
        case 'face.browGap':
          arrow(18, 11, -7, 0);
          arrow(22, 11, 7, 0);
        case 'Lông mày|Độ cao':
          arrow(10, 13, 0, -8);
        case 'Lông mày|Độ cong':
          arc(4, 13, 10, 4, 16, 13);
      }
      return;
    }
    if (key.startsWith('Mắt|') ||
        const [
          'skin.circles',
          'skin.bags',
          'skin.eyes',
          'makeup.shadow',
          'makeup.liner',
          'makeup.lashes',
          'makeup.contacts',
          'skin.wrinkles'
        ].contains(key)) {
      if (key == 'Mắt|Khoảng cách') {
        for (final s in signs) {
          final x = 20 + s * 10;
          arc(x - 7, 23, x, 14, x + 7, 23);
          arc(x - 7, 23, x, 31, x + 7, 23);
          ring(x, 23, 3);
          arrow(20 + s * 2, 11, s * 9, 0);
        }
        return;
      }
      arc(7, 21, 20, 7, 33, 21);
      arc(7, 21, 20, 34, 33, 21, true);
      ring(20, 21, 5, key != 'makeup.contacts');
      switch (key) {
        case 'Mắt|Kích cỡ':
          arrow(28, 12, 6, -6);
          arrow(12, 29, -6, 6);
        case 'Mắt|Độ rộng':
          sides(13);
        case 'Mắt|Độ cao':
          arrow(20, 11, 0, -8);
          arrow(20, 30, 0, 7);
        case 'Mắt|Nâng đuôi':
          arrow(31, 16, 6, -7);
        case 'makeup.shadow':
          arc(8, 14, 20, 3, 32, 14);
        case 'makeup.liner':
          line(27, 16, 37, 15);
          line(37, 15, 33, 21);
        case 'makeup.lashes':
          for (final x in [14.0, 20.0, 26.0]) {
            line(x, 14, (x - 20) * 1.35 + 20, 9);
          }
        case 'makeup.contacts':
          ring(20, 21, 2);
        case 'skin.circles':
          arc(10, 28, 20, 36, 30, 28);
        case 'skin.bags':
          arc(15, 30, 24, 37, 32, 26);
        case 'skin.wrinkles':
          line(33, 24, 37, 26);
          line(31, 27, 34, 31);
        case 'skin.eyes':
          star(30, 9);
      }
      return;
    }
    // Face outline and location-specific marks.
    draw(
        Path()
          ..moveTo(9, 16)
          ..cubicTo(9, 0, 31, 0, 31, 16),
        true);
    for (final s in signs) {
      draw(
          Path()
            ..moveTo(20 + s * 11, 16)
            ..cubicTo(20 + s * 11, 27, 20 + s * 6, 33, 20, 35),
          key != 'face.jaw' && key != 'Khuôn mặt|V-line');
      arc(20 + s * 3, 18, 20 + s * 5, 20, 20 + s * 7, 18, true);
    }
    arc(17, 28, 20, 30, 23, 28, true);
    switch (key) {
      case 'Khuôn mặt|Thon thả':
        sides(20, inward: true);
      case 'Khuôn mặt|V-line':
        line(10, 31, 20, 38);
        line(20, 38, 30, 31);
      case 'Khuôn mặt|Mặt nhỏ':
        arrow(3, 4, 6, 6);
        arrow(37, 4, -6, 6);
        arrow(3, 35, 6, -6);
        arrow(37, 35, -6, -6);
      case 'Khuôn mặt|Độ rộng':
        sides(16);
      case 'face.balance':
        line(20, 3, 20, 36);
      case 'face.jaw':
        sides(29, inward: true);
      case 'face.jawAngle':
        line(8, 24, 9, 30);
        line(9, 30, 14, 34);
      case 'Khuôn mặt|Cằm dài':
        arrow(32, 27, 0, 10);
      case 'face.chinWidth':
        sides(34);
      case 'face.cheeks':
        sides(24, inward: true);
      case 'face.cheekLift':
        arrow(5, 27, 0, -9);
        arrow(35, 27, 0, -9);
      case 'face.foreheadHeight':
        arrow(20, 15, 0, -8);
      case 'face.foreheadWidth':
        sides(10);
      case 'Tỷ lệ|Phần trên khuôn mặt':
        line(10, 13, 30, 13);
        arrow(35, 13, 0, -9);
      case 'Tỷ lệ|Phần giữa khuôn mặt':
        line(10, 14, 30, 14);
        line(11, 24, 29, 24);
      case 'Tỷ lệ|Phần dưới khuôn mặt':
        line(11, 25, 29, 25);
        arrow(35, 25, 0, 9);
      case 'skin.smooth':
        star(31, 9);
        star(7, 27);
      case 'skin.bright':
        ring(31, 8, 4);
        line(31, 1, 31, 2);
        line(37, 8, 39, 8);
      case 'skin.even':
        line(14, 12, 26, 12);
        line(15, 15, 25, 15);
      case 'skin.shine':
        draw(Path()
          ..moveTo(20, 6)
          ..cubicTo(12, 18, 28, 18, 20, 6));
      case 'skin.acne':
        ring(26, 24, 2.5);
        ring(15, 12, 2);
      case 'skin.texture':
        for (final x in [15.0, 20.0, 25.0]) {
          line(x, 10, x, 11);
          line(x, 14, x, 15);
        }
      case 'skin.freckles':
        for (final x in [14.0, 18.0, 22.0, 26.0]) {
          line(x, 23, x, 23.5);
        }
      case 'skin.smileLines':
        arc(16, 23, 12, 25, 14, 29);
        arc(24, 23, 28, 25, 26, 29);
      case 'makeup.blush':
        ring(14, 24, 2.5);
        ring(26, 24, 2.5);
      case 'makeup.foundation':
        ring(30, 27, 6);
        line(26, 30, 34, 24);
      case 'makeup.highlight':
        star(25, 23);
        star(18, 12);
      case 'makeup.contour':
        arc(12, 21, 13, 27, 16, 28);
        arc(28, 21, 27, 27, 24, 28);
    }
  }

  @override
  bool shouldRepaint(_PortraitArt oldDelegate) => oldDelegate.key != key;
}
