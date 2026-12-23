import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';

const ink = Color(0xff142738);
const muted = Color(0xff607284);
const line = Color(0xffdfe6ea);
const accent = Color(0xff007d73);
const mint = Color(0xffe6f6f2);
const pale = Color(0xfff3f6f8);
const errorColor = Color(0xffb4322f);
const heading = TextStyle(
  fontSize: 17,
  fontWeight: FontWeight.w700,
  color: ink,
);
const note = TextStyle(fontSize: 13, color: muted, height: 1.5);
const gap = SizedBox(height: 16);

ThemeData get appTheme {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  return ThemeData(
    useMaterial3: true,
    fontFamily: Platform.isWindows
        ? 'Microsoft YaHei UI'
        : '.AppleSystemUIFont',
    scaffoldBackgroundColor: pale,
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      primary: accent,
      surface: Colors.white,
      onSurface: ink,
      error: errorColor,
    ),
    dividerColor: line,
    dividerTheme: const DividerThemeData(color: line, space: 1),
    splashFactory: NoSplash.splashFactory,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        shape: shape,
        minimumSize: const Size(64, 44),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        side: const BorderSide(color: line),
        minimumSize: const Size(64, 42),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: shape),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xffcbd5dc)),
      ),
      hintStyle: const TextStyle(color: Color(0xff8395a3), fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    ),
  );
}

Widget panel(Widget child, {EdgeInsets padding = const EdgeInsets.all(22)}) =>
    Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: line),
        boxShadow: const [
          BoxShadow(
            color: Color(0x070f2938),
            offset: Offset(0, 3),
            blurRadius: 10,
          ),
        ],
      ),
      child: child,
    );

Widget label(String text, {TextStyle? style}) => Tooltip(
  message: text,
  child: Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
);

Widget dot(Color color) => Container(
  width: 7,
  height: 7,
  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
);

class DashBorder extends CustomPainter {
  const DashBorder(this.active);
  final bool active;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12)),
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..color = active ? accent : const Color(0xffaec8c9);
    for (final contour in path.computeMetrics()) {
      for (double i = 0; i < contour.length; i += 10) {
        canvas.drawPath(contour.extractPath(i, i + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(DashBorder oldDelegate) => active != oldDelegate.active;
}

// The illustration uses the device form factor returned by Android.
class DeviceArt extends CustomPainter {
  const DeviceArt(this.watch, this.online, {this.tablet = false});
  final bool watch, online, tablet;
  @override
  void paint(Canvas c, Size size) {
    c.translate(size.width / 2, size.height / 2);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (double r in [53, 72, 91, 110, 129, 148]) {
      c.drawCircle(
        Offset.zero,
        r,
        stroke
          ..strokeWidth = 1
          ..color = const Color(0x1c6dedcf),
      );
    }
    for (final point in [
      const Offset(47, -28),
      const Offset(-65, -31),
      const Offset(-43, 31),
    ]) {
      c.drawCircle(point, 2.4, Paint()..color = const Color(0xff53dfc4));
    }
    c.rotate(0.17);
    final edge = online ? const Color(0xff8cf6d6) : const Color(0xff89b7bd);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..color = edge
      ..strokeCap = StrokeCap.round;
    final fill = Paint()..color = const Color(0xff113444);
    void rect(double w, double h, double r, Paint paint) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: w, height: h),
          Radius.circular(r),
        ),
        paint,
      );
    }

    if (watch) {
      rect(32, 86, 8, fill);
      rect(32, 86, 8, pen);
      c.drawLine(
        const Offset(34, -9),
        const Offset(34, -3),
        pen..strokeWidth = 4,
      );
      c.drawCircle(Offset.zero, 30, fill);
      c.drawCircle(Offset.zero, 30, pen..strokeWidth = 2.2);
      c.drawCircle(Offset.zero, 25, stroke..color = const Color(0x8059b4a4));
    } else {
      final w = tablet ? 60.0 : 44.0;
      rect(w, 78, 9, fill);
      rect(w, 78, 9, pen);
      c.drawLine(const Offset(-6, 33), const Offset(6, 33), pen);
      c.drawCircle(const Offset(0, -32), 1.6, Paint()..color = edge);
    }
    for (double r in [10, 17]) {
      c.drawArc(
        Rect.fromCircle(center: const Offset(0, 8), radius: r),
        math.pi * 1.25,
        math.pi / 2,
        false,
        pen..strokeWidth = 2.8,
      );
    }
    c.drawCircle(const Offset(0, 8), 2.6, Paint()..color = edge);
  }

  @override
  bool shouldRepaint(DeviceArt oldDelegate) =>
      oldDelegate.watch != watch ||
      oldDelegate.online != online ||
      oldDelegate.tablet != tablet;
}
