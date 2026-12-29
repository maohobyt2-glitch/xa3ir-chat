import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ميزة خاصة بحساب المالك: دفتر أسود بجانب الاسم وثيم للبروفايل (تصميم أصلي)
bool hasKira(Map<String, dynamic>? p) => p?['is_owner'] == true && p?['kira'] == true;

const kiraRed = Color(0xFFB3121B);
const kiraBlack = Color(0xFF0A0708);

class NotebookIcon extends StatelessWidget {
  const NotebookIcon({super.key});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'المذكرة السوداء',
        child: Container(
          width: 14,
          height: 18,
          decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(2),
              border: Border.all(color: kiraRed, width: 1.2)),
          child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox(width: 8, height: 1.5, child: ColoredBox(color: Colors.white)),
            SizedBox(height: 2),
            SizedBox(width: 5, height: 1, child: ColoredBox(color: Colors.white54)),
          ]),
        ),
      );
}

/// يلف صفحة البروفايل بالألوان الداكنة والورق المسطر والريش المتساقط
class KiraTheme extends StatefulWidget {
  final Widget child;
  const KiraTheme({super.key, required this.child});
  @override
  State<KiraTheme> createState() => _KiraThemeState();
}

class _KiraThemeState extends State<KiraTheme> with SingleTickerProviderStateMixin {
  late final AnimationController fall =
      AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();

  @override
  void dispose() {
    fall.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(seedColor: kiraRed, brightness: Brightness.dark),
        scaffoldBackgroundColor: kiraBlack,
        appBarTheme: const AppBarTheme(backgroundColor: kiraBlack, foregroundColor: Colors.white));
    return Theme(
      data: base.copyWith(textTheme: GoogleFonts.arefRuqaaTextTheme(base.textTheme)),
      child: Stack(children: [
        const Positioned.fill(child: ColoredBox(color: kiraBlack)),
        Positioned.fill(child: CustomPaint(painter: _Paper(fall))),
        // الخلفية شفافة حتى يظهر الورق خلف المحتوى
        Positioned.fill(
          child: Builder(
              builder: (c) => Theme(
                  data: Theme.of(c).copyWith(scaffoldBackgroundColor: Colors.transparent), child: widget.child)),
        ),
      ]),
    );
  }
}

class _Paper extends CustomPainter {
  final Animation<double> t;
  _Paper(this.t) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()..color = Colors.white.withValues(alpha: 0.05);
    for (var y = 90.0; y < size.height; y += 28) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), line);
    }
    final feather = Paint()..color = Colors.white.withValues(alpha: 0.13);
    final shaft = Paint()
      ..color = kiraRed.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (var i = 0; i < 9; i++) {
      final y = ((t.value + i * 0.37) % 1) * (size.height + 60) - 30;
      final x = (i * 0.618 % 1) * size.width + math.sin((t.value + i) * math.pi * 2) * 24;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(math.sin((t.value * 2 + i) * math.pi * 2) * 0.7);
      canvas.drawOval(const Rect.fromLTWH(-5, -17, 10, 34), feather);
      canvas.drawLine(const Offset(0, -15), const Offset(0, 23), shaft);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Paper old) => false;
}
