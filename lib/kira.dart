import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// --- Constants & Helpers ---

const kiraRed = Color(0xFFB3121B); // Red from Death Note aesthetic
const kiraBlack = Color(0xFF0A0708); // Deep black for the notebook cover
const paperWhite = Color(0xFFFDFBF7); // Slightly off-white for paper realism

bool hasKira(Map<String, dynamic>? p) => p?['is_owner'] == true && p?['kira'] == true;

/// الأيقونة الخاصة بالمذكرة (مطابقة للأنمي)
class NotebookIcon extends StatelessWidget {
  const NotebookIcon({super.key});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'دفتر الموت',
      child: Container(
        width: 16,
        height: 22,
        decoration: BoxDecoration(
          color: kiraBlack,
          borderRadius: BorderRadius.circular(1),
          border: Border.all(color: kiraRed, width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 2,
              offset: Offset(1, 1),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Lines representing pages/text
            SizedBox(height: 1),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  4,
                  (index) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 0.5),
                    child: Container(
                      width: 8,
                      height: 0.5,
                      color: Colors.white.withOpacity(0.6),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(height: 1),
          ],
        ),
      ),
    );
  }
}

/// ثيم الكيرا الذي يغطي الصفحة بخلفية الورق المسطر والريش المتساقط
class KiraTheme extends StatefulWidget {
  final Widget child;
  const KiraTheme({super.key, required this.child});

  @override
  State<KiraTheme> createState() => _KiraThemeState();
}

class _KiraThemeState extends State<KiraTheme> with SingleTickerProviderStateMixin {
  late final AnimationController fallController;
  late final Animation<double> fallAnimation;

  @override
  void initState() {
    super.initState();
    fallController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 15),
    )..repeat();
    
    // Animation to control the vertical movement
    fallAnimation = Tween<double>(begin: 0, end: 1).animate(fallController);
  }

  @override
  void dispose() {
    fallController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Base theme settings mimicking the notebook's vibe
    final base = ThemeData(
      brightness: Brightness.light, // Light mode for the paper look
      scaffoldBackgroundColor: Colors.transparent, // Let the custom painter show through
      primaryColor: kiraRed,
      textTheme: GoogleFonts.amiriTextTheme(ThemeData.light().textTheme),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
    );

    return Theme(
      data: base.copyWith(
        // Ensure text is readable on the paper background
        textTheme: base.textTheme.apply(
          fontFamilyFallback: ['Amiri'],
        ),
      ),
      child: Stack(
        children: [
          // 1. The Paper Background
          Positioned.fill(
            child: CustomPaint(
              painter: NotebookPaperPainter(fallAnimation),
            ),
          ),
          
          // 2. The actual content wrapped in a transparent theme to allow underlying colors
          Builder(
            builder: (context) {
              return widget.child;
            },
          ),
        ],
      ),
    );
  }
}

class NotebookPaperPainter extends CustomPainter {
  final Animation<double> animation;

  NotebookPaperPainter(this.animation) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    // --- Draw Lined Paper ---
    final linePaint = Paint()
      ..color = const Color(0xFFE0D9C9).withOpacity(0.3) // Faint lines
      ..strokeWidth = 1.0;

    // Vertical margin line
    final marginPaint = Paint()
      ..color = const Color(0xFFFF0000).withOpacity(0.2) // Very faint red margin
      ..strokeWidth = 1.0;

    // Horizontal lines
    for (double y = 40.0; y < size.height; y += 25) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }
    
    // Margin line
    canvas.drawLine(const Offset(40, 0), Offset(40, size.height), marginPaint);

    // --- Draw Falling Feathers ---
    final featherPaint = Paint()
      ..color = Colors.black.withOpacity(0.15) // Black ink look
      ..style = PaintingStyle.fill;

    final shaftPaint = Paint()
      ..color = Colors.black.withOpacity(0.2)
      ..strokeWidth = 1.0;

    // Generate feathers based on time and index
    for (int i = 0; i < 12; i++) {
      // Calculate position based on animation value
      double t = (animation.value + i * 0.15) % 1.0;
      
      // Y position moves from top (-50) to bottom (height + 50)
      double y = -50 + (t * (size.height + 100));
      
      // X position oscillates slightly to simulate drifting
      double xBase = (i / 12) * size.width;
      double x = xBase + math.sin(t * math.pi * 4 + i) * 30; 

      // Save canvas state to rotate and draw the feather
      canvas.save();
      canvas.translate(x, y);
      
      // Rotation varies by feather and time for natural look
      double rotation = math.sin(t * math.pi * 2 + i * 0.5) * 0.5; 
      canvas.rotate(rotation);

      // Draw Feather Shape (Simplified Quill)
      final path = Path();
      path.moveTo(0, -15);
      path.quadraticBezierTo(-4, -5, -1, 5);
      path.lineTo(0, 15);
      path.lineTo(1, 5);
      path.quadraticBezierTo(4, -5, 0, -15);
      path.close();

      canvas.drawPath(path, featherPaint);
      
      // Draw the shaft (quill tip)
      canvas.drawLine(const Offset(0, 15), const Offset(0, 20), shaftPaint);

      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant NotebookPaperPainter oldDelegate) {
    return animation.value != oldDelegate.animation.value;
  }
}
