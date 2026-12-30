import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'i18n.dart';
import 'kira.dart';
import 'main.dart';

// مكتبة ثيمات البروفايل (رسوم أصلية بألوان مستوحاة من شخصيات الأنمي)
class ProfileTheme {
  final String key, ar, en, motif;
  final Color main, second, back;
  final bool adminOnly;
  const ProfileTheme(this.key, this.ar, this.en, this.motif, this.main, this.second, this.back, {this.adminOnly = false});
  String get name => lang == 'ar' ? ar : en;
}

const themes = [
  ProfileTheme('aizen', 'آيزن', 'Aizen', 'crystals', Color(0xFF9D4EDD), Color(0xFFE0AAFF), Color(0xFF0E0718)),
  ProfileTheme('gojo', 'غوجو', 'Gojo', 'rings', Color(0xFF38BDF8), Color(0xFFE0F2FE), Color(0xFF04101F)),
  ProfileTheme('itachi', 'إيتاتشي', 'Itachi', 'petals', Color(0xFFDC2626), Color(0xFFFCA5A5), Color(0xFF0D0506)),
  ProfileTheme('luffy', 'لوفي', 'Luffy', 'embers', Color(0xFFF97316), Color(0xFFFDE047), Color(0xFF180A04)),
  ProfileTheme('levi', 'ليفاي', 'Levi', 'streaks', Color(0xFF4D7C5A), Color(0xFFD1D5DB), Color(0xFF080D0A)),
  ProfileTheme('tanjiro', 'تانجيرو', 'Tanjiro', 'waves', Color(0xFF10B981), Color(0xFF67E8F9), Color(0xFF03110F)),
  ProfileTheme('kira', 'كيرا', 'Kira', 'kira', kiraRed, Colors.white, kiraBlack, adminOnly: true),
];

bool isAdmin(Map p) => p['is_developer'] == true || p['is_owner'] == true;
bool canUse(Map p, ProfileTheme t) => t.adminOnly ? isAdmin(p) : perks(p);

/// الثيم الفعّال، أو null إن لم يُختر أو انتهى التوثيق
ProfileTheme? themeOf(Map<String, dynamic>? p) {
  if (p == null) return null;
  final key = hasKira(p) ? 'kira' : p['theme'];
  for (final t in themes) {
    if (t.key == key && canUse(p, t)) return t;
  }
  return null;
}

Widget themed(Map<String, dynamic>? p, Widget child) {
  final t = themeOf(p);
  if (t == null) return child;
  if (t.key == 'kira') return KiraTheme(child: child);
  return MotifTheme(theme: t, child: child);
}

class MotifTheme extends StatefulWidget {
  final ProfileTheme theme;
  final Widget child;
  const MotifTheme({super.key, required this.theme, required this.child});
  @override
  State<MotifTheme> createState() => _MotifThemeState();
}

class _MotifThemeState extends State<MotifTheme> with SingleTickerProviderStateMixin {
  late final AnimationController time = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();

  @override
  void dispose() {
    time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    final data = ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(seedColor: t.main, brightness: Brightness.dark),
        scaffoldBackgroundColor: Colors.transparent,
        appBarTheme: AppBarTheme(backgroundColor: t.back, foregroundColor: t.second));
    return Theme(
      data: data,
      child: Stack(children: [
        Positioned.fill(child: ColoredBox(color: t.back)),
        Positioned.fill(child: CustomPaint(painter: MotifPainter(t, time))),
        Positioned.fill(child: widget.child),
      ]),
    );
  }
}

class MotifPainter extends CustomPainter {
  final ProfileTheme theme;
  final Animation<double>? time;
  MotifPainter(this.theme, [this.time]) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final v = time?.value ?? .3;
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = RadialGradient(
              center: Alignment.topCenter,
              radius: 1.2,
              colors: [theme.main.withValues(alpha: .28), Colors.transparent]).createShader(Offset.zero & size));
    final fill = Paint()..color = theme.main.withValues(alpha: .38);
    final line = Paint()
      ..color = theme.second.withValues(alpha: .28)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final count = size.width < 250 ? 9 : 22;
    for (var i = 0; i < count; i++) {
      final up = theme.motif == 'embers' || theme.motif == 'crystals';
      var phase = (v + i * .377) % 1;
      if (up) phase = 1 - phase;
      final x = (i * .618 % 1) * size.width + math.sin((v + i) * math.pi * 2) * 18;
      final y = phase * (size.height + 60) - 30;
      final r = 5.0 + i % 4 * 3;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(math.sin((v + i * .2) * math.pi * 2));
      switch (theme.motif) {
        case 'crystals':
          final path = Path()
            ..moveTo(0, -r * 2)
            ..lineTo(r * .8, 0)
            ..lineTo(0, r * 2)
            ..lineTo(-r * .8, 0)
            ..close();
          canvas.drawPath(path, fill);
          canvas.drawPath(path, line);
        case 'rings':
          canvas.drawCircle(Offset.zero, r * 2, line);
          canvas.drawCircle(Offset.zero, r * .6, fill);
        case 'petals':
          canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: r, height: r * 2.4), fill);
        case 'embers':
          canvas.drawCircle(Offset.zero, r * .55, fill);
          canvas.drawCircle(Offset.zero, r, line);
        case 'streaks':
          canvas.drawLine(Offset(-r * 3, r * 2), Offset(r * 3, -r * 2), line);
        default:
          canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: r * 2), math.pi, math.pi, false, line);
          canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: r), math.pi, math.pi, false, line);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(MotifPainter old) => old.theme != theme;
}

/// علامة صغيرة بجانب الاسم
class ThemeBadge extends StatelessWidget {
  final ProfileTheme theme;
  const ThemeBadge(this.theme, {super.key});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: theme.name,
        child: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
              gradient: LinearGradient(colors: [theme.main, theme.second]),
              borderRadius: BorderRadius.circular(4)),
        ),
      );
}

/// مكتبة الثيمات داخل صفحة تعديل البروفايل
class ThemeLibrary extends StatelessWidget {
  final Map<String, dynamic> p;
  final ValueChanged<String> onPick;
  const ThemeLibrary(this.p, {super.key, required this.onPick});

  String get title => lang == 'ar' ? 'مكتبة الثيمات' : lang == 'fr' ? 'Bibliothèque de thèmes' : 'Theme library';
  String get none => lang == 'ar' ? 'بدون' : lang == 'fr' ? 'Aucun' : 'None';
  String lock(ProfileTheme t) => t.adminOnly
      ? (lang == 'ar' ? 'للإدمن فقط' : lang == 'fr' ? 'Admins seulement' : 'Admins only')
      : (lang == 'ar' ? 'للموثقين' : lang == 'fr' ? 'Comptes vérifiés' : 'Verified only');

  Widget card(BuildContext context, String key, String name, ProfileTheme? t) {
    final open = t == null || canUse(p, t);
    final selected = (themeOf(p)?.key ?? 'none') == key;
    return InkWell(
      onTap: () => open ? onPick(key) : toast(context, lock(t!)),
      child: Container(
        width: 104,
        height: 132,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
            color: t?.back ?? Colors.black26,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? Colors.white : t?.main ?? Colors.grey, width: selected ? 3 : 1)),
        child: CustomPaint(
          painter: t == null ? null : MotifPainter(t),
          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            if (!open) const Icon(Icons.lock, color: Colors.white70),
            if (selected) const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(height: 16),
            Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            Text(open ? '' : lock(t!), style: const TextStyle(color: Colors.white70, fontSize: 10)),
            const SizedBox(height: 6),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 16),
        Text(title),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          card(context, 'none', none, null),
          for (final t in themes) card(context, t.key, t.name, t),
        ]),
      ]);
}
