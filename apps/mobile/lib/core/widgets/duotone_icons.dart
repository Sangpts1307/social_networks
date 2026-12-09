import 'dart:math' as math;

import 'package:flutter/material.dart';

enum DuotoneIconType {
  comment,
  announcement,
  like,
  share,
  bookmark,
  profileBadge,
  mention,
  answer,
  approved,
  notification,
  myPosts,
  library,
  channels,
  info,
  logout,
  status,
  settings,
}

class DuotoneIcon extends StatelessWidget {
  final DuotoneIconType type;
  final double size;
  final Color? color;

  const DuotoneIcon(this.type, {super.key, this.size = 24, this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _MinimalBoldIconPainter(type, color)),
    );
  }
}

class _MinimalBoldIconPainter extends CustomPainter {
  final DuotoneIconType type;
  final Color? color;

  const _MinimalBoldIconPainter(this.type, this.color);

  static const Color _defaultStroke = Color(0xFF1E293B);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final strokeColor = color ?? _defaultStroke;
    final stroke = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.085).clamp(1.9, 2.7)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final dotFill = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.fill;

    switch (type) {
      case DuotoneIconType.comment:
        _paintComment(canvas, w, h, stroke);
      case DuotoneIconType.announcement:
        _paintAnnouncement(canvas, w, h, stroke);
      case DuotoneIconType.like:
        _paintLike(canvas, w, h, stroke);
      case DuotoneIconType.share:
        _paintShare(canvas, w, h, stroke);
      case DuotoneIconType.bookmark:
        _paintBookmark(canvas, w, h, stroke);
      case DuotoneIconType.profileBadge:
        _paintProfileBadge(canvas, w, h, stroke);
      case DuotoneIconType.mention:
        _paintMention(canvas, w, h, stroke);
      case DuotoneIconType.answer:
        _paintAnswer(canvas, w, h, stroke);
      case DuotoneIconType.approved:
        _paintApproved(canvas, w, h, stroke);
      case DuotoneIconType.notification:
        _paintNotification(canvas, w, h, stroke);
      case DuotoneIconType.myPosts:
        _paintMyPosts(canvas, w, h, stroke);
      case DuotoneIconType.library:
        _paintLibrary(canvas, w, h, stroke);
      case DuotoneIconType.channels:
        _paintChannels(canvas, w, h, stroke);
      case DuotoneIconType.info:
        _paintInfo(canvas, w, h, stroke, dotFill);
      case DuotoneIconType.logout:
        _paintLogout(canvas, w, h, stroke);
      case DuotoneIconType.status:
        _paintStatus(canvas, w, h, stroke, dotFill);
      case DuotoneIconType.settings:
        _paintSettings(canvas, w, h, stroke);
    }
  }

  void _paintComment(Canvas canvas, double w, double h, Paint stroke) {
    final path = Path()
      ..moveTo(w * 0.14, h * 0.24)
      ..quadraticBezierTo(w * 0.14, h * 0.16, w * 0.24, h * 0.16)
      ..lineTo(w * 0.76, h * 0.16)
      ..quadraticBezierTo(w * 0.86, h * 0.16, w * 0.86, h * 0.24)
      ..lineTo(w * 0.86, h * 0.64)
      ..quadraticBezierTo(w * 0.86, h * 0.72, w * 0.76, h * 0.72)
      ..lineTo(w * 0.42, h * 0.72)
      ..lineTo(w * 0.22, h * 0.86)
      ..lineTo(w * 0.25, h * 0.72)
      ..lineTo(w * 0.24, h * 0.72)
      ..quadraticBezierTo(w * 0.14, h * 0.72, w * 0.14, h * 0.64)
      ..close();
    canvas.drawPath(path, stroke);
    canvas.drawLine(
      Offset(w * 0.30, h * 0.38),
      Offset(w * 0.70, h * 0.38),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.30, h * 0.52),
      Offset(w * 0.56, h * 0.52),
      stroke,
    );
  }

  void _paintAnnouncement(Canvas canvas, double w, double h, Paint stroke) {
    final cone = Path()
      ..moveTo(w * 0.28, h * 0.38)
      ..lineTo(w * 0.76, h * 0.18)
      ..lineTo(w * 0.76, h * 0.74)
      ..lineTo(w * 0.28, h * 0.56)
      ..close();
    canvas.drawPath(cone, stroke);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.56, w * 0.13, h * 0.24),
        Radius.circular(w * 0.04),
      ),
      stroke,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.14, h * 0.36, w * 0.14, h * 0.20),
        Radius.circular(w * 0.05),
      ),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.84, h * 0.36),
      Offset(w * 0.90, h * 0.32),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.85, h * 0.48),
      Offset(w * 0.92, h * 0.48),
      stroke,
    );
  }

  void _paintLike(Canvas canvas, double w, double h, Paint stroke) {
    final hand = Path()
      ..moveTo(w * 0.36, h * 0.42)
      ..lineTo(w * 0.47, h * 0.18)
      ..quadraticBezierTo(w * 0.55, h * 0.12, w * 0.58, h * 0.22)
      ..lineTo(w * 0.56, h * 0.38)
      ..lineTo(w * 0.78, h * 0.38)
      ..quadraticBezierTo(w * 0.87, h * 0.38, w * 0.86, h * 0.48)
      ..lineTo(w * 0.80, h * 0.76)
      ..quadraticBezierTo(w * 0.78, h * 0.84, w * 0.68, h * 0.84)
      ..lineTo(w * 0.36, h * 0.84)
      ..close();
    canvas.drawPath(hand, stroke);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.14, h * 0.42, w * 0.22, h * 0.42),
        Radius.circular(w * 0.05),
      ),
      stroke,
    );
  }

  void _paintShare(Canvas canvas, double w, double h, Paint stroke) {
    final c1 = Offset(w * 0.24, h * 0.50);
    final c2 = Offset(w * 0.74, h * 0.22);
    final c3 = Offset(w * 0.74, h * 0.78);
    final r = w * 0.11;

    canvas.drawLine(
      Offset(w * 0.34, h * 0.44),
      Offset(w * 0.64, h * 0.27),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.34, h * 0.56),
      Offset(w * 0.64, h * 0.73),
      stroke,
    );
    canvas.drawCircle(c1, r, stroke);
    canvas.drawCircle(c2, r, stroke);
    canvas.drawCircle(c3, r, stroke);
  }

  void _paintBookmark(Canvas canvas, double w, double h, Paint stroke) {
    final path = Path()
      ..moveTo(w * 0.24, h * 0.18)
      ..quadraticBezierTo(w * 0.24, h * 0.12, w * 0.32, h * 0.12)
      ..lineTo(w * 0.68, h * 0.12)
      ..quadraticBezierTo(w * 0.76, h * 0.12, w * 0.76, h * 0.18)
      ..lineTo(w * 0.76, h * 0.86)
      ..lineTo(w * 0.50, h * 0.68)
      ..lineTo(w * 0.24, h * 0.86)
      ..close();
    canvas.drawPath(path, stroke);
  }

  void _paintProfileBadge(Canvas canvas, double w, double h, Paint stroke) {
    canvas.drawCircle(Offset(w * 0.50, h * 0.33), w * 0.16, stroke);
    final shoulders = Path()
      ..moveTo(w * 0.20, h * 0.84)
      ..quadraticBezierTo(w * 0.22, h * 0.58, w * 0.50, h * 0.58)
      ..quadraticBezierTo(w * 0.78, h * 0.58, w * 0.80, h * 0.84);
    canvas.drawPath(shoulders, stroke);
  }

  void _paintMention(Canvas canvas, double w, double h, Paint stroke) {
    canvas.drawCircle(Offset(w * 0.50, h * 0.50), w * 0.15, stroke);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(w * 0.50, h * 0.50), radius: w * 0.36),
      -0.3,
      5.5,
      false,
      stroke,
    );
  }

  void _paintAnswer(Canvas canvas, double w, double h, Paint stroke) {
    canvas.drawCircle(Offset(w * 0.50, h * 0.40), w * 0.24, stroke);
    canvas.drawLine(
      Offset(w * 0.40, h * 0.74),
      Offset(w * 0.60, h * 0.74),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.43, h * 0.84),
      Offset(w * 0.57, h * 0.84),
      stroke,
    );
  }

  void _paintApproved(Canvas canvas, double w, double h, Paint stroke) {
    final shield = Path()
      ..moveTo(w * 0.50, h * 0.12)
      ..lineTo(w * 0.82, h * 0.24)
      ..lineTo(w * 0.82, h * 0.50)
      ..quadraticBezierTo(w * 0.82, h * 0.76, w * 0.50, h * 0.88)
      ..quadraticBezierTo(w * 0.18, h * 0.76, w * 0.18, h * 0.50)
      ..lineTo(w * 0.18, h * 0.24)
      ..close();
    canvas.drawPath(shield, stroke);
    final check = Path()
      ..moveTo(w * 0.34, h * 0.50)
      ..lineTo(w * 0.45, h * 0.62)
      ..lineTo(w * 0.66, h * 0.38);
    canvas.drawPath(check, stroke);
  }

  void _paintNotification(Canvas canvas, double w, double h, Paint stroke) {
    final bell = Path()
      ..moveTo(w * 0.50, h * 0.16)
      ..quadraticBezierTo(w * 0.72, h * 0.16, w * 0.74, h * 0.44)
      ..lineTo(w * 0.80, h * 0.68)
      ..lineTo(w * 0.20, h * 0.68)
      ..lineTo(w * 0.26, h * 0.44)
      ..quadraticBezierTo(w * 0.28, h * 0.16, w * 0.50, h * 0.16)
      ..close();
    canvas.drawPath(bell, stroke);
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.70),
        width: w * 0.20,
        height: h * 0.18,
      ),
      0,
      math.pi,
      false,
      stroke,
    );
  }

  void _paintMyPosts(Canvas canvas, double w, double h, Paint stroke) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.20, h * 0.14, w * 0.60, h * 0.72),
        Radius.circular(w * 0.08),
      ),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.34, h * 0.34),
      Offset(w * 0.66, h * 0.34),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.34, h * 0.50),
      Offset(w * 0.66, h * 0.50),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.34, h * 0.66),
      Offset(w * 0.54, h * 0.66),
      stroke,
    );
  }

  void _paintLibrary(Canvas canvas, double w, double h, Paint stroke) {
    final leftPage = Path()
      ..moveTo(w * 0.50, h * 0.26)
      ..quadraticBezierTo(w * 0.32, h * 0.18, w * 0.14, h * 0.24)
      ..lineTo(w * 0.14, h * 0.76)
      ..quadraticBezierTo(w * 0.32, h * 0.70, w * 0.50, h * 0.78)
      ..close();
    canvas.drawPath(leftPage, stroke);

    final rightPage = Path()
      ..moveTo(w * 0.50, h * 0.26)
      ..quadraticBezierTo(w * 0.68, h * 0.18, w * 0.86, h * 0.24)
      ..lineTo(w * 0.86, h * 0.76)
      ..quadraticBezierTo(w * 0.68, h * 0.70, w * 0.50, h * 0.78)
      ..close();
    canvas.drawPath(rightPage, stroke);
  }

  void _paintChannels(Canvas canvas, double w, double h, Paint stroke) {
    canvas.drawLine(
      Offset(w * 0.38, h * 0.18),
      Offset(w * 0.32, h * 0.82),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.68, h * 0.18),
      Offset(w * 0.62, h * 0.82),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.18, h * 0.38),
      Offset(w * 0.82, h * 0.38),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.18, h * 0.64),
      Offset(w * 0.82, h * 0.64),
      stroke,
    );
  }

  void _paintInfo(
    Canvas canvas,
    double w,
    double h,
    Paint stroke,
    Paint dotFill,
  ) {
    canvas.drawCircle(Offset(w * 0.50, h * 0.50), w * 0.36, stroke);
    canvas.drawCircle(Offset(w * 0.50, h * 0.33), w * 0.045, dotFill);
    canvas.drawLine(
      Offset(w * 0.50, h * 0.46),
      Offset(w * 0.50, h * 0.68),
      stroke,
    );
  }

  void _paintLogout(Canvas canvas, double w, double h, Paint stroke) {
    final door = Path()
      ..moveTo(w * 0.54, h * 0.24)
      ..lineTo(w * 0.54, h * 0.16)
      ..lineTo(w * 0.20, h * 0.16)
      ..lineTo(w * 0.20, h * 0.84)
      ..lineTo(w * 0.54, h * 0.84)
      ..lineTo(w * 0.54, h * 0.76);
    canvas.drawPath(door, stroke);
    canvas.drawLine(
      Offset(w * 0.42, h * 0.50),
      Offset(w * 0.84, h * 0.50),
      stroke,
    );
    final arrow = Path()
      ..moveTo(w * 0.70, h * 0.36)
      ..lineTo(w * 0.84, h * 0.50)
      ..lineTo(w * 0.70, h * 0.64);
    canvas.drawPath(arrow, stroke);
  }

  void _paintStatus(
    Canvas canvas,
    double w,
    double h,
    Paint stroke,
    Paint dotFill,
  ) {
    canvas.drawCircle(Offset(w * 0.50, h * 0.50), w * 0.36, stroke);
    canvas.drawCircle(Offset(w * 0.38, h * 0.42), w * 0.045, dotFill);
    canvas.drawCircle(Offset(w * 0.62, h * 0.42), w * 0.045, dotFill);
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.52),
        width: w * 0.34,
        height: h * 0.26,
      ),
      0.2,
      math.pi - 0.4,
      false,
      stroke,
    );
  }

  void _paintSettings(Canvas canvas, double w, double h, Paint stroke) {
    final center = Offset(w * 0.50, h * 0.50);
    canvas.drawCircle(center, w * 0.14, stroke);
    canvas.drawCircle(center, w * 0.30, stroke);
    for (int i = 0; i < 6; i++) {
      final angle = i * (math.pi / 3);
      final p1 = Offset(
        center.dx + math.cos(angle) * w * 0.30,
        center.dy + math.sin(angle) * h * 0.30,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * w * 0.40,
        center.dy + math.sin(angle) * h * 0.40,
      );
      canvas.drawLine(p1, p2, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _MinimalBoldIconPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.color != color;
}
