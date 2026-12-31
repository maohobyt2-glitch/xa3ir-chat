import 'google.dart';
import 'likes.dart';
import 'i18n.dart';
import 'quiz.dart';
import 'sound.dart';
import 'chess_page.dart';
import 'push.dart';
import 'dart:math' as math;
import 'call.dart';
import 'extra.dart';
import 'dart:io';
import 'dart:convert';import 'push.dart';
import 'dart:math' as math;
import 'call.dart';
import 'extra.dart';
import 'ui.dart';
import 'kira.dart';
import 'themes.dart';
import 'chat_extras.dart';
import 'check.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import 'package:file_picker/file_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';

// ضع هنا بيانات مشروعك من Supabase
const supabaseUrl = 'https://lzrocesonykqnppqkedn.supabase.co';
const supabaseKey = 'sb_publishable_btBz8sWEu7oEeI6ukeNJ4A_EGuLEUgf'; // المفتاح العام
final prefs = ValueNotifier<Map<String, dynamic>>({});
const secretMark = '\u2063';

SupabaseClient get db => Supabase.instance.client;
String get me => db.auth.currentUser!.id;
const colors = [0xFF6750A4, 0xFF00796B, 0xFFC62828, 0xFF1565C0, 0xFFEF6C00, 0xFF37474F];

// اسم المستخدم يُحوَّل داخلياً إلى بريد، لأن Supabase يطلب بريداً
const userDomain = '@users.xa3ir.app';

const violet = Color(0xFF3D5AFE), mint = Color(0xFF00C2A8);
const brand = LinearGradient(colors: [violet, mint], begin: Alignment.topRight, end: Alignment.bottomLeft);
// أكبر من صفر أثناء مشاهدة الريلز، لتملأ نافذة الحاسوب
final wide = ValueNotifier<int>(0);
// المتصلون الآن
final online = ValueNotifier<Set<String>>({});
bool get isLight => prefs.value['light'] == true;
Color get night => isLight ? const Color(0xFFF2F5FB) : const Color(0xFF080D18);
Color get panel => isLight ? Colors.white : const Color(0xFF111A2E);

ThemeData theme(Brightness b) {
  final light = b == Brightness.light;
  final back = light ? const Color(0xFFF2F5FB) : const Color(0xFF080D18);
  final card = light ? Colors.white : const Color(0xFF111A2E);
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: violet, brightness: b)
        .copyWith(surface: back, surfaceContainerLowest: light ? const Color(0xFFE3E9F4) : const Color(0xFF050912)),
    scaffoldBackgroundColor: back,
    appBarTheme: AppBarTheme(backgroundColor: card, scrolledUnderElevation: 0, centerTitle: true),
    navigationBarTheme: NavigationBarThemeData(height: 62, indicatorColor: violet.withOpacity(0.22)),
    dialogTheme: DialogThemeData(backgroundColor: card, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: card, showDragHandle: true),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(backgroundColor: violet, foregroundColor: Colors.white)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
    ),
  );
  return base.copyWith(textTheme: GoogleFonts.cairoTextTheme(base.textTheme));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  await loadLang();
  runApp(ListenableBuilder(
    listenable: Listenable.merge([prefs, wide]),
    builder: (_, __) => MaterialApp(
    key: ValueKey(lang),
    title: 'zone chat',
    debugShowCheckedModeBanner: false,
    theme: theme(isLight ? Brightness.light : Brightness.dark),
    builder: (context, child) => ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(),
          child: Directionality(
            textDirection: langDir,
            child: ValueListenableBuilder(
              valueListenable: prefs,
              builder: (context, v, _) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear((v['font'] as num? ?? 1).toDouble())),
                child: child!,
              ),
            ),
          ),
        ),
      ),
    ),
    home: StreamBuilder(
      stream: db.auth.onAuthStateChange,
      builder: (_, __) => db.auth.currentSession == null ? const Login() : Door(key: ValueKey(me)),
    ),
  ),
  ));
}

void toast(BuildContext c, String text) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(text)));

Future<String?> pickAndUpload(BuildContext context, {bool gif = false}) async {
  try {
    XFile? f;
    // GIF يُختار كملف حتى لا يضغطه الهاتف فيفقد الحركة
    if (Platform.isWindows || gif) {
      final r = await FilePicker.platform.pickFiles(
          type: gif ? FileType.custom : FileType.image, allowedExtensions: gif ? ['gif'] : null);
      if (r != null) f = XFile(r.files.single.path!);
    } else {
      f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 70);
    }
    if (f == null) return null;
    final bytes = await f.readAsBytes();
    final ext = f.name.split('.').last.toLowerCase();
    final type = const {'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'webp': 'image/webp', 'gif': 'image/gif'}[ext];
    if (type == null || bytes.length > 2 * 1024 * 1024) {
      if (context.mounted) toast(context, tr('اختر صورة (jpg, png, webp, gif) أصغر من 2 ميغابايت'));
      return null;
    }
    final path = '${me}/${DateTime.now().millisecondsSinceEpoch}.${ext}';
    await db.storage.from('media').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
    return db.storage.from('media').getPublicUrl(path);
  } catch (_) {
    if (context.mounted) toast(context, tr('تعذر رفع الصورة'));
    return null;
  }
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final user = TextEditingController(), pass = TextEditingController();
  final full = TextEditingController(), gmail = TextEditingController();
  bool signUp = false, hide = true, busy = false;

  Future<void> submit() async {
    final u = user.text.trim().toLowerCase();
    final mail = gmail.text.trim().toLowerCase();
    final isEmail = !signUp && u.contains('@');
    if (!isEmail && !RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(u)) {
      return toast(context, signUp
          ? tr('اليوزر من 3 إلى 20 حرفاً لاتينياً أو رقماً أو _')
          : tr('اكتب بريداً، أو يوزر من 3 إلى 20 حرفاً لاتينياً أو رقماً أو _'));
    }
    if (signUp && !RegExp(r'^[a-z0-9.+]+@gmail\.com$').hasMatch(mail)) {
      return toast(context, tr('اكتب بريد Gmail صحيحاً'));
    }
    if (pass.text.length < 6) return toast(context, tr('كلمة المرور 6 أحرف على الأقل'));
    setState(() => busy = true);
    var email = mail;
    try {
      if (signUp) {
        final name = full.text.trim().isEmpty ? u : full.text.trim();
        if (!await allowed(text: '$u ${full.text.trim()}')) throw AuthException(blocked);
        final res = await db.auth.signUp(email: email, password: pass.text, data: {'name': name, 'username': u});
        // دون جلسة يعني أن Supabase أرسل رمز تأكيد إلى البريد
        if (res.session == null && mounted) {
          if (res.user?.identities?.isEmpty ?? false) {
            toast(context, tr('هذا البريد مسجل من قبل'));
          } else {
            go(context, ConfirmEmail(email));
          }
        }
      } else {
        email = isEmail
            ? u
            : await db.rpc('email_for_login', params: {'uname': u, 'pw': pass.text}) as String? ?? '$u$userDomain';
        await db.auth.signInWithPassword(email: email, password: pass.text);
      }
    } catch (e) {
      if (!mounted) return;
      if (e is AuthException && e.message.contains('Email not confirmed')) {
        try {
          await db.auth.resend(type: OtpType.signup, email: email);
        } catch (_) {}
        if (mounted) go(context, ConfirmEmail(email));
      } else {
        toast(context, authError(e));
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> google() async {
    try {
      await signInWithGoogle();
    } catch (e) {
      if (mounted) toast(context, authError(e));
    }
  }

  InputDecoration field(String label, IconData icon, {String? hint, Widget? suffix}) {
    OutlineInputBorder line(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffix,
      fillColor: night,
      enabledBorder: line(violet.withOpacity(0.18)),
      focusedBorder: line(violet, 1.6),
    );
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(children: [
                const LanguagePicker(),
                const SizedBox(height: 20),
                const ZoneMark(84),
                const SizedBox(height: 8),
                Text('zone chat', textDirection: TextDirection.ltr, style: GoogleFonts.righteous(fontSize: 30)),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                      color: panel,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: violet.withOpacity(0.25))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: false, label: Text(tr('دخول'))),
                        ButtonSegment(value: true, label: Text(tr('حساب جديد'))),
                      ],
                      selected: {signUp},
                      onSelectionChanged: (v) => setState(() => signUp = v.first),
                    ),
                    const SizedBox(height: 20),
                    if (signUp) ...[
                      TextField(
                          controller: full,
                          textInputAction: TextInputAction.next,
                          decoration: field(tr('الاسم'), Icons.badge_outlined)),
                      gap,
                    ],
                    TextField(
                      controller: user,
                      textDirection: TextDirection.ltr,
                      textInputAction: TextInputAction.next,
                      decoration: field(signUp ? tr('اليوزر') : tr('اليوزر أو البريد'), Icons.alternate_email),
                    ),
                    gap,
                    if (signUp) ...[
                      TextField(
                        controller: gmail,
                        textDirection: TextDirection.ltr,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        decoration: field('Gmail', Icons.email_outlined, hint: 'name@gmail.com'),
                      ),
                      gap,
                    ],
                    TextField(
                      controller: pass,
                      obscureText: hide,
                      textDirection: TextDirection.ltr,
                      onSubmitted: (_) => submit(),
                      decoration: field(
                        tr('كلمة المرور'),
                        Icons.lock_outline,
                        suffix: IconButton(
                          tooltip: tr('إظهار كلمة المرور'),
                          icon: Icon(hide ? Icons.visibility : Icons.visibility_off),
                          onPressed: () => setState(() => hide = !hide),
                        ),
                      ),
                    ),
                    if (!signUp)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                            onPressed: () => go(context, ResetPassword(user.text.trim())),
                            child: Text(tr('نسيت كلمة المرور؟'))),
                      ),
                    SizedBox(height: signUp ? 20 : 8),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50), shape: shape),
                      onPressed: busy ? null : submit,
                      child: Text(busy ? tr('لحظة...') : signUp ? tr('إنشاء الحساب') : tr('دخول')),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(children: [
                        const Expanded(child: Divider()),
                        Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(tr('أو'))),
                        const Expanded(child: Divider()),
                      ]),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(50),
                          shape: shape,
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF1F1F1F),
                          side: const BorderSide(color: Color(0xFF747775))),
                      onPressed: busy ? null : google,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        // الشعار الرسمي من Google يوضع في assets/google.png
                        Image.asset('assets/google.png',
                            width: 20, height: 20, errorBuilder: (_, __, ___) => const SizedBox()),
                        const SizedBox(width: 10),
                        Flexible(child: Text(tr('المتابعة باستخدام Google'))),
                      ]),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// رسالة مفهومة بدل نص الخطأ القادم من الخادم
String authError(Object e) {
  final m = e is AuthException ? e.message : e is PostgrestException ? e.message : '$e';
  if (m.contains('Invalid login')) return tr('اسم المستخدم أو كلمة المرور غير صحيحة');
  if (m.contains('already registered')) return tr('هذا البريد مسجل من قبل');
  if (m.contains('Database error')) return tr('اسم المستخدم محجوز');
  if (m.contains('rate limit') || m.contains('security purposes') || m.contains('too many tries')) {
    return tr('محاولات كثيرة، انتظر قليلاً ثم أعد المحاولة');
  }
  if (m.contains('Token has expired')) return tr('الرمز خاطئ أو منتهي الصلاحية');
  return m;
}

/// إدخال الرمز المرسل إلى Gmail لتأكيد الحساب الجديد
class ConfirmEmail extends StatefulWidget {
  final String email;
  const ConfirmEmail(this.email, {super.key});
  @override
  State<ConfirmEmail> createState() => _ConfirmEmailState();
}

class _ConfirmEmailState extends State<ConfirmEmail> {
  final code = TextEditingController();

  Future<void> confirm() async {
    try {
      await db.auth.verifyOTP(type: OtpType.signup, email: widget.email, token: code.text.trim());
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, authError(e));
    }
  }

  Future<void> resend() async {
    try {
      await db.auth.resend(type: OtpType.signup, email: widget.email);
      if (mounted) toast(context, tr('أرسلنا رمزاً جديداً'));
    } catch (e) {
      if (mounted) toast(context, authError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('تأكيد البريد'))),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          Text(tr('أرسلنا رمزاً إلى {0}، تحقق أيضاً من البريد غير المرغوب', [widget.email])),
          const SizedBox(height: 16),
          TextField(
              controller: code,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: tr('الرمز'))),
          const SizedBox(height: 20),
          Busy(action: confirm, builder: (tap, busy) => FilledButton(onPressed: tap, child: busy ? spinner : Text(tr('تأكيد')))),
          Busy(action: resend, builder: (tap, busy) => TextButton(onPressed: tap, child: Text(tr('إعادة إرسال الرمز')))),
        ]),
      );
}

/// سحب قصير محدود للرد، ثم تعود الرسالة إلى مكانها
class SwipeReply extends StatefulWidget {
  final Widget child;
  final VoidCallback onReply;
  const SwipeReply({super.key, required this.child, required this.onReply});
  @override
  State<SwipeReply> createState() => _SwipeReplyState();
}

class _SwipeReplyState extends State<SwipeReply> {
  static const limit = 64.0, trigger = 44.0;
  double dx = 0;
  bool dragging = false;

  void update(DragUpdateDetails d) {
    final before = dx.abs();
    setState(() {
      dragging = true;
      dx = (dx + d.delta.dx * 0.6).clamp(-limit, limit).toDouble();
    });
    // اهتزاز خفيف عند بلوغ مسافة الرد
    if (before < trigger && dx.abs() >= trigger) HapticFeedback.selectionClick();
  }

  void release({bool reply = true}) {
    if (reply && dx.abs() >= trigger) widget.onReply();
    setState(() {
      dragging = false;
      dx = 0;
    });
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragUpdate: update,
        onHorizontalDragEnd: (_) => release(),
        onHorizontalDragCancel: () => release(reply: false),
        child: Stack(children: [
          if (dx != 0)
            Positioned.fill(
              child: Align(
                alignment: dx > 0 ? Alignment.centerLeft : Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Opacity(
                      opacity: (dx.abs() / trigger).clamp(0, 1).toDouble(),
                      child: const Icon(Icons.reply, color: mint)),
                ),
              ),
            ),
          AnimatedContainer(
            duration: Duration(milliseconds: dragging ? 0 : 180),
            curve: Curves.easeOut,
            transform: Matrix4.translationValues(dx, 0, 0),
            child: widget.child,
          ),
        ]),
      );
}

class ResetPassword extends StatefulWidget {
  final String start;
  const ResetPassword(this.start, {super.key});
  @override
  State<ResetPassword> createState() => _ResetPasswordState();
}

class _ResetPasswordState extends State<ResetPassword> {
  late final email = TextEditingController(text: widget.start.contains('@') ? widget.start : '');
  final code = TextEditingController(), pass = TextEditingController();
  bool sent = false, verified = false;

  Future<void> submit() async {
    final e = email.text.trim().toLowerCase();
    try {
      if (!sent) {
        if (!e.contains('@')) throw tr('اكتب البريد الذي سجّلت به');
        await db.auth.resetPasswordForEmail(e);
        if (mounted) setState(() => sent = true);
        return;
      }
      if (pass.text.length < 6) throw tr('كلمة المرور 6 أحرف على الأقل');
      if (!verified) {
        await db.auth.verifyOTP(type: OtpType.recovery, email: e, token: code.text.trim());
        verified = true;
      }
      await db.auth.updateUser(UserAttributes(password: pass.text));
      if (!mounted) return;
      toast(context, tr('تم تغيير كلمة المرور'));
      Navigator.pop(context);
    } catch (err) {
      if (mounted) toast(context, authError(err));
    }
  }

  Future<void> resend() async {
    try {
      await db.auth.resetPasswordForEmail(email.text.trim().toLowerCase());
      if (mounted) toast(context, tr('أرسلنا رمزاً جديداً'));
    } catch (e) {
      if (mounted) toast(context, authError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('استعادة كلمة المرور'))),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          Text(sent ? tr('إن كان البريد مسجلاً فسيصلك رمز') : tr('حسابات اليوزر دون بريد يراسل أصحابها المطور')),
          const SizedBox(height: 16),
          TextField(controller: email, enabled: !sent, decoration: InputDecoration(labelText: tr('البريد'))),
          if (sent) ...[
            const SizedBox(height: 12),
            TextField(controller: code, decoration: InputDecoration(labelText: tr('الرمز'))),
            const SizedBox(height: 12),
            TextField(controller: pass, obscureText: true, decoration: InputDecoration(labelText: tr('كلمة المرور الجديدة'))),
          ],
          const SizedBox(height: 20),
          Busy(
              action: submit,
              builder: (tap, busy) =>
                  FilledButton(onPressed: tap, child: busy ? spinner : Text(sent ? tr('تغيير') : tr('إرسال الرمز')))),
          if (sent && !verified)
            Busy(action: resend, builder: (tap, busy) => TextButton(onPressed: tap, child: Text(tr('إعادة إرسال الرمز')))),
        ]),
      );
}

// صورة البروفايل، مع إطار متحرك للمطور فقط
/// المطور أو صاحب توثيق ساري
bool perks(Map p) =>
    p['is_developer'] == true ||
    (p['badge'] != null && (DateTime.tryParse('${p['badge_until']}')?.isAfter(DateTime.now()) ?? false));

class Avatar extends StatefulWidget {
  final Map<String, dynamic> p;
  const Avatar(this.p, {super.key});
  @override
  State<Avatar> createState() => _AvatarState();
}

class _AvatarState extends State<Avatar> with SingleTickerProviderStateMixin {
  late final AnimationController spin;
  @override
  void initState() {
    super.initState();
    spin = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  }

  @override
  void dispose() {
    spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: online,
        builder: (context, ids, _) => Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          _face(),
          if (ids.contains(widget.p['id']) && widget.p['id'] != me)
            Positioned(
              bottom: 0,
              right: 0,
              child: Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                    color: const Color(0xFF23C55E),
                    shape: BoxShape.circle,
                    border: Border.all(color: night, width: 2)),
              ),
            ),
        ]),
      );

  Widget _face() {
    String? photo = widget.p['avatar_url'];
    if (photo != null && photo.toLowerCase().endsWith('.gif') && !perks(widget.p)) photo = null;
    final circle = CircleAvatar(
      backgroundColor: Color(widget.p['color']),
      foregroundColor: Colors.white,
      // صورة GIF تظهر فقط ما دامت الميزة سارية
      backgroundImage: photo == null ? null : NetworkImage(photo),
      child: photo == null ? Text((widget.p['name'] as String).characters.first) : null,
    );
    if (widget.p['is_developer'] != true || widget.p['ring'] == false) return circle;
    return Stack(alignment: Alignment.center, children: [
      RotationTransition(
        turns: spin,
        child: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(
                colors: widget.p['ring_color'] == null
                    ? const [Colors.amber, Colors.pink, Colors.cyan, Colors.amber]
                    : [
                        Color(widget.p['ring_color']),
                        Color(widget.p['ring_color']).withValues(alpha: 0.15),
                        Color(widget.p['ring_color'])
                      ]),
          ),
        ),
      ),
      circle,
    ]);
  }
}

class _StarburstBadge extends StatelessWidget {
  final double size;
  const _StarburstBadge({this.size = 20});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _StarburstPainter()),
      );
}

class _StarburstPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final rOuter = size.width * 0.49;
    final rInner = size.width * 0.37;
    const teeth = 14;

    final path = Path();
    for (var i = 0; i < teeth * 2; i++) {
      final r = i.isEven ? rOuter : rInner;
      final a = (i * math.pi) / teeth - (math.pi / 2);
      final x = c.dx + r * math.cos(a);
      final y = c.dy + r * math.sin(a);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFF59E0B), Color(0xFFEC4899), Color(0xFF06B6D4)],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    final check = Path()
      ..moveTo(size.width * 0.30, size.height * 0.52)
      ..lineTo(size.width * 0.45, size.height * 0.67)
      ..lineTo(size.width * 0.72, size.height * 0.37);

    canvas.drawPath(
      check,
      Paint()
        ..color = const Color(0xFF14111F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.11
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Widget nameOf(Map<String, dynamic> p) => Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: Text(p['name'],
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p['name_color'] == null ? null : Color(p['name_color']))),
      ),
      if (p['is_developer'] == true)
        const Padding(
          padding: EdgeInsetsDirectional.only(start: 6),
          child: _StarburstBadge(size: 20),
        )
      else if (p['badge'] != null && DateTime.parse(p['badge_until']).isAfter(DateTime.now()))
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4),
          child: Icon(Icons.verified, size: 17, color: p['badge'] == 'pink' ? const Color(0xFFEC4899) : Colors.lightBlue),
        ),
      if (hasKira(p)) const Padding(padding: EdgeInsetsDirectional.only(start: 5), child: NotebookIcon()),
      if (!hasKira(p) && themeOf(p.cast()) != null)
        Padding(padding: const EdgeInsetsDirectional.only(start: 5), child: ThemeBadge(themeOf(p.cast())!)),
    ]);

Future<List<String>?> pickUsers(BuildContext context, {TextEditingController? title}) async {
  final people = await db.from('profiles').select('id,name').neq('id', me).order('name');
  if (!context.mounted) return null;
  final chosen = <String>{};
  return showDialog<List<String>>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: title == null
            ? Text(tr('إضافة أعضاء'))
            : TextField(controller: title, maxLength: 30, decoration: InputDecoration(hintText: tr('اسم المجموعة'))),
        content: SizedBox(
          width: 320,
          child: ListView(shrinkWrap: true, children: [
            for (final p in people)
              CheckboxListTile(
                title: Text(p['name']),
                value: chosen.contains(p['id']),
                onChanged: (v) => set(() => v == true ? chosen.add(p['id']) : chosen.remove(p['id'])),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(c, chosen.toList()), child: Text(tr('تم'))),
        ],
      ),
    ),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String query = '';
  late Future<List<Map<String, dynamic>>> users = load();
  Future<List<Map<String, dynamic>>> load() async {
    final joined = await db.from('members').select('group_id').eq('user_id', me);
    final groups = await db
        .from('groups')
        .select()
        .eq('is_channel', true)
        .inFilter('id', [for (final j in joined) j['group_id']]).order('name');
    final people = await db.from('profiles').select().order('name');
    final f = await db.from('follows').select().or('follower.eq.${me},followed.eq.${me}');
    final out = {for (final x in f) if (x['follower'] == me) x['followed']};
    for (final p in people) {
      p['friend'] = out.contains(p['id']) && f.any((x) => x['follower'] == p['id']);
    }
    return [
      for (final g in groups) {...g, 'group': true, 'color': 0xFF3D5AFE, 'bio': tr('📢 قناة')},
      ...people,
    ];
  }

  Future<void> newGroup() async {
    final title = TextEditingController();
    final ids = await pickUsers(context, title: title);
    if (ids == null) return;
    try {
      await db.rpc('create_group', params: {'title': title.text.trim(), 'users': ids});
      if (mounted) setState(() => users = load());
    } catch (e) {
      if (mounted) toast(context, tr('تعذر إنشاء المجموعة: {0}', [e]));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const Channels()));
              setState(() {
                users = load();
              });
            },
            icon: const Icon(Icons.campaign),
            label: Text(tr('القنوات'))),
        appBar: AppBar(title: const Logo(), actions: [
          IconButton(tooltip: tr('الإعدادات'), icon: const Icon(Icons.menu), onPressed: () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => const Settings()))),
        ]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              decoration: InputDecoration(hintText: tr('ابحث عن مستخدم'), prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => query = v.toLowerCase()),
            ),
          ),
          const Stories(),
          Expanded(
            child: FutureBuilder(
              future: users,
              builder: (context, s) {
                if (s.hasError) return Center(child: Text(tr('تعذر التحميل، تحقق من الاتصال')));
                if (!s.hasData) return const Center(child: CircularProgressIndicator());
                final mine = s.data!.firstWhere((p) => p['id'] == me);
                if (mine['banned'] == true) return Center(child: Text(tr('تم حظر حسابك')));
                final list = s.data!
                    .where((p) => (p['group'] == true || p['friend'] == true) && p['name'].toLowerCase().contains(query))
                    .toList();
                return ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) => Card(
                      color: panel,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: ListTile(
                    leading: Avatar(list[i]),
                    title: nameOf(list[i]),
                    subtitle: Text(
                        list[i]['friend'] == false ? tr('ليس صديقاً بعد') : list[i]['bio'], maxLines: 1),
                    trailing: list[i]['banned'] == true ? const Icon(Icons.block, color: Colors.red) : null,
                    onTap: () async {
                      await Navigator.push(context,
                          MaterialPageRoute(
                              builder: (_) => list[i]['friend'] == false
                                  ? ViewProfile(list[i]['id'])
                                  : Chat(list[i], mine['is_developer'] == true)));
                      setState(() => users = load());
                    },
                  )),
                );
              },
            ),
          ),
        ]),
      );
}

class Chat extends StatefulWidget {
  final Map<String, dynamic> other;
  final bool admin;
  const Chat(this.other, this.admin, {super.key});
  @override
  State<Chat> createState() => _ChatState();
}

class _ChatState extends State<Chat> {
  final input = TextEditingController();
  final inputFocus = FocusNode();
  ProfileTheme? wall;
  Map<String, dynamic>? replyTo;
  List<Map<String, dynamic>> loaded = [];

  void startReply(Map<String, dynamic> m) {
    setState(() => replyTo = m);
    inputFocus.requestFocus();
  }

  // نص مختصر للرسالة المقتبسة، دون كشف الرسائل السرية
  String snippet(Map<String, dynamic>? m) {
    if (m == null) return l3('رسالة سابقة', 'Earlier message', 'Message précédent');
    final String body = m['body'];
    if (body.startsWith(secretMark)) return '🤫';
    if (isGif(body)) return 'GIF';
    if (body.isNotEmpty) return body;
    return m['audio'] != null ? '🎤' : '📷';
  }

  Widget quote(String text) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(10)),
        child: Text('↩ $text', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
      );

  Future<void> changeWall() async {
    final picked = await pickChatTheme(context, widget.other['id'], wall);
    if (mounted) setState(() => wall = picked);
  }

  Future<void> sendGif() async {
    final gif = await pickGif(context);
    if (gif == null) return;
    try {
      if (!await gifAllowed(gif)) {
        if (mounted) toast(context, blocked);
        return;
      }
      // GIF من المكتبة يُرسل كرابط، ومن الجهاز كصورة
      await db.from('messages').insert({...target, 'body': isGif(gif) ? gif : '', if (!isGif(gif)) 'image': gif});
    } catch (_) {
      if (mounted) toast(context, tr('لم تُرسل الصورة'));
    }
  }

  bool get isGroup => widget.other['group'] == true;
  Map<String, dynamic> get target => {isGroup ? 'group_id' : 'receiver': widget.other['id']};
  Map<String, String> names = {};

  static const quickEmojis = ['👍', '❤️', '😂', '😮', '😢', '🔥'];
  Map<int, List<Map<String, dynamic>>> reactionsByMsg = {};
  RealtimeChannel? reactionsChannel;

  // مؤشر "يكتب الآن" في المحادثات الفردية
  RealtimeChannel? typingChannel;
  bool typing = false;
  Timer? typingTimer;
  DateTime lastTyping = DateTime(0);

  void listenTyping() {
    if (isGroup) return;
    final ids = [me, widget.other['id'] as String]..sort();
    typingChannel = db.channel('typing-${ids.join('-')}')
      ..onBroadcast(
        event: 'typing',
        callback: (p) {
          if (!mounted) return;
          typingTimer?.cancel();
          setState(() => typing = true);
          typingTimer = Timer(const Duration(seconds: 3), () {
            if (mounted) setState(() => typing = false);
          });
        },
      )
      ..subscribe();
  }

  void sendTyping(String text) {
    // من يخفي اتصاله لا يرسل المؤشر
    if (text.isEmpty || prefs.value['hide_online'] == true) return;
    if (DateTime.now().difference(lastTyping) < const Duration(seconds: 2)) return;
    lastTyping = DateTime.now();
    typingChannel?.sendBroadcastMessage(event: 'typing', payload: {});
  }

  @override
  void initState() {
    super.initState();
    db.from('profiles').select('id,name').then((list) {
      if (mounted) setState(() => names = {for (final p in list) p['id']: p['name']});
    });
    loadReactions();
    listenTyping();
    loadChatTheme(widget.other['id']).then((t) {
      if (mounted) setState(() => wall = t);
    });
    reactionsChannel = db.channel('reactions-${widget.other['id']}')
      ..onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'message_reactions',
        callback: (_) => loadReactions(),
      )
      ..subscribe();
  }

  Future<void> loadReactions() async {
    try {
      final rows = await db.from('message_reactions').select('message_id,user_id,emoji');
      final grouped = <int, List<Map<String, dynamic>>>{};
      for (final r in rows) {
        final mid = (r['message_id'] as num).toInt();
        grouped.putIfAbsent(mid, () => []).add(Map<String, dynamic>.from(r));
      }
      if (mounted) setState(() => reactionsByMsg = grouped);
    } catch (_) {}
  }

  Future<void> toggleReaction(int messageId, String emoji) async {
    final list = reactionsByMsg[messageId] ?? [];
    final exists = list.any((r) => r['user_id'] == me && r['emoji'] == emoji);
    try {
      if (exists) {
        await db
            .from('message_reactions')
            .delete()
            .eq('message_id', messageId)
            .eq('user_id', me)
            .eq('emoji', emoji);
      } else {
        await db.from('message_reactions').insert({
          'message_id': messageId,
          'user_id': me,
          'emoji': emoji,
        });
      }
      await loadReactions();
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  Widget reactionsRow(int messageId) {
    final list = reactionsByMsg[messageId] ?? [];
    if (list.isEmpty) return const SizedBox.shrink();
    final counts = <String, int>{};
    for (final r in list) {
      counts[r['emoji']] = (counts[r['emoji']] ?? 0) + 1;
    }
    final mine = {for (final r in list) if (r['user_id'] == me) r['emoji']};
    return Wrap(spacing: 4, children: [
      for (final e in counts.entries)
        GestureDetector(
          onTap: () => toggleReaction(messageId, e.key),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: mine.contains(e.key) ? mint.withOpacity(0.3) : Colors.white10,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text('${e.key} ${e.value}', style: const TextStyle(fontSize: 12)),
          ),
        ),
    ]);
  }

  Future<void> addMembers() async {
    final ids = await pickUsers(context);
    if (ids == null) return;
    try {
      await db.rpc('add_members', params: {'g': widget.other['id'], 'users': ids});
      if (mounted) toast(context, tr('تمت الإضافة'));
    } catch (_) {
      if (mounted) toast(context, tr('تعذرت الإضافة'));
    }
  }

  late final stream = db
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq(isGroup ? 'group_id' : 'chat_id',
          isGroup ? widget.other['id'] as String : ([me, widget.other['id'] as String]..sort()).join('_'))
      .order('created_at')
      .limit(200);

  Widget bubble(Map<String, dynamic> m) {
    final mine = m['sender'] == me;
    final t = DateTime.parse(m['created_at']).toLocal();
    const r = Radius.circular(18), tail = Radius.circular(4);
    final hidden = (m['body'] as String).startsWith(secretMark);
    return GestureDetector(
     onLongPress: hidden ? null : () => menu(m),
     onDoubleTap: hidden ? () => menu(m) : null,
     child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      padding: const EdgeInsets.all(10),
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(
        gradient: mine ? brand : null,
        color: mine ? null : wall == null ? panel : Color.lerp(wall!.back, wall!.main, .3),
        borderRadius: BorderRadiusDirectional.only(
            topStart: r, topEnd: r, bottomStart: mine ? tail : r, bottomEnd: mine ? r : tail),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
        if (isGroup && !mine)
          Text(names[m['sender']] ?? '', style: const TextStyle(color: mint, fontWeight: FontWeight.bold)),
        if (m['reply_to'] != null) quote(snippet(loaded.where((x) => x['id'] == m['reply_to']).firstOrNull)),
        Theme(
          data: Theme.of(context).copyWith(
              textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Colors.white))),
          child: DefaultTextStyle.merge(style: TextStyle(color: mine || wall != null ? Colors.white : null), child: content(m)),
        ),
        reactionsRow((m['id'] as num).toInt()),
        if (prefs.value['time'] != false)
          Text('${t.hour}:${t.minute.toString().padLeft(2, '0')}${m['edited'] == true ? tr(' · معدلة') : ''}',
              style: Theme.of(context).textTheme.labelSmall),
      ]),
    ));
  }

  Future<void> menu(Map<String, dynamic> m) async {
    final body = (m['body'] as String).replaceFirst(secretMark, '');
    final mine = m['sender'] == me;
    final a = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 8, children: [
              for (final e in quickEmojis)
                InkWell(
                  onTap: () {
                    Navigator.pop(c);
                    toggleReaction((m['id'] as num).toInt(), e);
                  },
                  child: Text(e, style: const TextStyle(fontSize: 26)),
                ),
            ]),
          ),
          ListTile(title: Text(l3('↩ رد', '↩ Reply', '↩ Répondre')), onTap: () => Navigator.pop(c, 'reply')),
          if (body.isNotEmpty) ListTile(title: Text(tr('نسخ')), onTap: () => Navigator.pop(c, 'copy')),
          if (mine && body.isNotEmpty) ListTile(title: Text(tr('تعديل')), onTap: () => Navigator.pop(c, 'edit')),
          if (mine) ListTile(title: Text(tr('حذف للجميع')), onTap: () => Navigator.pop(c, 'delete')),
        ]),
      ),
    );
    if (!mounted || a == null) return;
    if (a == 'reply') return startReply(m);
    if (a == 'copy') {
      await Clipboard.setData(ClipboardData(text: body));
      return;
    }
    var change = <String, dynamic>{'body': 'تم حذف هذه الرسالة', 'image': null, 'audio': null};
    if (a == 'edit') {
      final text = await ask(context, tr('تعديل الرسالة'), body);
      if (text == null || text.isEmpty) return;
      final mark = (m['body'] as String).startsWith(secretMark) ? secretMark : '';
      change = {'body': '${mark}${text}', 'edited': true};
    } else if (!await confirmDelete(context, tr('ستُحذف هذه الرسالة عند الجميع، ولا يمكن استرجاعها.'))) {
      return;
    }
    try {
      await db.from('messages').update(change).eq('id', m['id']);
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  Future<void> toggleBan() async {
    final days = await choose(context, {'1': tr('يوم'), '7': tr('أسبوع'), '30': tr('شهر'), '-1': tr('إلى الأبد'), '0': tr('رفع الحظر')});
    if (days == null) return;
    try {
      await db.rpc('set_ban_for', params: {'target': widget.other['id'], 'days': int.parse(days)});
      if (mounted) setState(() => widget.other['banned'] = days != '0');
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  final rec = AudioRecorder();
  bool recording = false, secret = false;
  int? revealed;

  @override
  void dispose() {
    rec.dispose();
    input.dispose();
    inputFocus.dispose();
    typingTimer?.cancel();
    if (typingChannel != null) db.removeChannel(typingChannel!);
    reactionsChannel?.unsubscribe();
    if (reactionsChannel != null) db.removeChannel(reactionsChannel!);
    super.dispose();
  }

  bool recordBusy = false, imageBusy = false;

  Future<void> record() async {
    if (recordBusy) return;
    recordBusy = true;
    try {
      await recordStep();
    } finally {
      recordBusy = false;
    }
  }

  Future<void> recordStep() async {
    try {
      if (!recording) {
        if (!await rec.hasPermission()) return;
        await rec.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
            path: '${Directory.systemTemp.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a');
        if (mounted) setState(() => recording = true);
        return;
      }
      final file = await rec.stop();
      if (mounted) setState(() => recording = false);
      if (file == null) return;
      final path = '${me}/${DateTime.now().millisecondsSinceEpoch}.m4a';
      await db.storage.from('media').upload(path, File(file), fileOptions: const FileOptions(contentType: 'audio/mp4'));
      await db.from('messages').insert({...target, 'body': '', 'audio': db.storage.from('media').getPublicUrl(path)});
    } catch (e) {
      if (mounted) {
        setState(() => recording = false);
        toast(context, tr('تعذر إرسال التسجيل: {0}', [e]));
      }
    }
  }

  Future<void> cancelRecord() async {
    await rec.cancel();
    if (mounted) setState(() => recording = false);
  }

  Widget content(Map<String, dynamic> m) {
    if (m['audio'] != null) return Voice(m['audio'], key: ValueKey(m['id']));
    if (m['image'] != null) {
      return InkWell(
          onTap: () => zoom(context, m['image']),
          child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(m['image'], width: 220)));
    }
    final String body = m['body'];
    if (isGif(body)) return gifImage(body, 220);
    if (!body.startsWith(secretMark)) return linkText(context, body);
    return Listener(
      onPointerDown: (_) => setState(() => revealed = m['id']),
      onPointerUp: (_) => setState(() => revealed = null),
      onPointerCancel: (_) => setState(() => revealed = null),
      child: Text(revealed == m['id'] ? body.substring(1) : tr('🕶 حبر سري: اضغط مطولاً')),
    );
  }

  Future<void> sendImage() async {
    if (imageBusy) return;
    setState(() => imageBusy = true);
    try {
      final url = await pickAndUpload(context);
      if (url != null) await db.from('messages').insert({...target, 'body': '', 'image': url});
    } catch (_) {
      if (mounted) toast(context, tr('لم تُرسل الصورة'));
    } finally {
      if (mounted) setState(() => imageBusy = false);
    }
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty) return;
    input.clear();
    inputFocus.requestFocus(); // يبقى في وضع الكتابة
    final replied = replyTo;
    if (replied != null) setState(() => replyTo = null);
    try {
      await db.from('messages').insert({
        ...target,
        'body': secret ? '${secretMark}${text}' : text,
        if (replied != null) 'reply_to': replied['id'],
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => replyTo = replied);
      input.text = input.text.isEmpty ? text : '${text} ${input.text}';
      input.selection = TextSelection.collapsed(offset: input.text.length);
      toast(context, tr('لم تُرسل الرسالة، حاول مجدداً'));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: InkWell(
            onTap: isGroup
                ? null
                : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ViewProfile(widget.other['id']))),
            child: Row(children: [
            Avatar(widget.other),
            const SizedBox(width: 10),
            Flexible(child: nameOf(widget.other)),
          ])),
          actions: [
            if (!isGroup)
              IconButton(
                  icon: const Icon(Icons.call),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CallPage(widget.other)))),
            if (isGroup && widget.other['owner'] == me)
              IconButton(tooltip: tr('إضافة أعضاء'), icon: const Icon(Icons.person_add), onPressed: addMembers),
            if (!isGroup)
              IconButton(icon: const Icon(Icons.sports_esports), onPressed: () => go(context, Quiz(widget.other['id']))),
            if (!isGroup)
              IconButton(tooltip: 'Chess', icon: const Icon(Icons.grid_on), onPressed: () => go(context, ChessPage(widget.other['id']))),
            if (!isGroup && widget.admin && widget.other['is_developer'] != true)
              IconButton(
                tooltip: widget.other['banned'] == true ? tr('رفع الحظر') : tr('حظر'),
                icon: Icon(widget.other['banned'] == true ? Icons.lock_open : Icons.block),
                onPressed: toggleBan,
              ),
          ]),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              // ضغطة مطولة على الخلفية لتغيير ثيم المحادثة
              child: GestureDetector(
               behavior: HitTestBehavior.opaque,
               onLongPress: () {
                 if (revealed == null) changeWall();
               },
               child: ChatWallpaper(
               theme: wall,
               child: StreamBuilder(
                stream: stream,
                builder: (_, s) {
                  if (s.hasError) return Center(child: Text(tr('انقطع الاتصال، أعد فتح المحادثة')));
                  final m = s.data ?? [];
                  loaded = m;
                  if (s.hasData && m.isEmpty) return Center(child: Text(tr('ابدأ المحادثة 👋')));
                  return ListView.builder(
                    reverse: true,
                    itemCount: m.length,
                    // اسحب الرسالة للرد عليها
                    itemBuilder: (_, i) => SwipeReply(
                      key: ValueKey('reply-${m[i]['id']}'),
                      onReply: () => startReply(m[i]),
                      child: Align(
                        alignment: m[i]['sender'] == me
                            ? AlignmentDirectional.centerStart
                            : AlignmentDirectional.centerEnd,
                        child: bubble(m[i]),
                      ),
                    ),
                  );
                },
              ),
              ),
              ),
            ),
            if (imageBusy) const LinearProgressIndicator(),
            if (typing) const TypingDots(),
            if (replyTo != null)
              ListTile(
                dense: true,
                leading: const Icon(Icons.reply, color: mint),
                title: Text(snippet(replyTo), maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => replyTo = null)),
              ),
            if (!isGroup || widget.other['is_channel'] != true || widget.other['owner'] == me)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                PopupMenuButton<String>(
                  icon: Icon(secret ? Icons.visibility_off : Icons.add_circle, color: mint, size: 30),
                  onSelected: (v) => v == 'letter'
                      ? writeLetter(context, widget.other['id'])
                      : v == 'image' ? sendImage() : v == 'gif' ? sendGif() : setState(() => secret = !secret),
                  itemBuilder: (_) => [
                    if (!isGroup) PopupMenuItem(value: 'letter', child: Text(tr('⏳ رسالة مؤجلة'))),
                    PopupMenuItem(value: 'image', child: Text(tr('🖼️ إرسال صورة'))),
                    const PopupMenuItem(value: 'gif', child: Text('🎞️ GIF')),
                    PopupMenuItem(value: 'secret', child: Text(secret ? tr('🕶 إيقاف الحبر السري') : tr('🕶 الحبر السري'))),
                  ],
                ),
                if (recording) IconButton(tooltip: tr('إلغاء'), icon: const Icon(Icons.delete), onPressed: cancelRecord),
                Expanded(
                  child: TextField(
                    controller: input,
                    focusNode: inputFocus,
                    textInputAction: TextInputAction.send,
                    onChanged: sendTyping,
                    onEditingComplete: () {},
                    onSubmitted: (_) => send(),
                    decoration: InputDecoration(
                        hintText: recording ? tr('جارٍ التسجيل...') : secret ? tr('رسالة سرية') : tr('اكتب رسالة')),
                  ),
                ),
                IconButton(
                  tooltip: recording ? tr('إرسال التسجيل') : tr('تسجيل صوتي'),
                  icon: Icon(recording ? Icons.stop_circle : Icons.mic, color: recording ? Colors.red : null),
                  onPressed: record,
                ),
                DecoratedBox(
                  decoration: const BoxDecoration(gradient: brand, shape: BoxShape.circle),
                  child: IconButton(
                      tooltip: tr('إرسال'), icon: const Icon(Icons.send, color: Colors.white), onPressed: send),
                ),
              ]),
            ),
          ]),
        ),
      );
}

class Profile extends StatefulWidget {
  const Profile({super.key});
  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  final name = TextEditingController(), bio = TextEditingController();
  Map<String, dynamic>? p;

  @override
  void initState() {
    super.initState();
    db.from('profiles').select().eq('id', me).single().then((v) {
      if (!mounted) return;
      name.text = v['name'];
      bio.text = v['bio'];
      setState(() => p = v);
    });
  }

  Widget picker(String key) => Wrap(spacing: 8, children: [
        for (final c in colors)
          InkWell(
            onTap: () => setState(() => p![key] = c),
            child: CircleAvatar(
              backgroundColor: Color(c),
              child: p![key] == c ? const Icon(Icons.check, color: Colors.white) : null,
            ),
          ),
      ]);

  Future<void> save() async {
    try {
      await db.from('profiles').update({
        'name': name.text.trim(),
        'bio': bio.text.trim(),
        'color': p!['color'],
        'avatar_url': p!['avatar_url'],
        'cover_url': p!['cover_url'],
        'name_color': p!['name_color'],
        if (p!['theme'] != null) 'theme': p!['theme'],
        if (p!['is_developer'] == true) 'ring_color': p!['ring_color'],
      }).eq('id', me);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) toast(context, tr('تعذر الحفظ: الاسم مطلوب (30 حرفاً) والنبذة حتى 150'));
    }
  }

  Future<void> change(String key, {bool gif = false}) async {
    final url = await pickAndUpload(context, gif: gif);
    if (url != null && mounted) setState(() => p![key] = url);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('ملفي'))),
        body: p == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(24), children: [
                if (p!['cover_url'] != null)
                  Image.network(p!['cover_url'], height: 120, fit: BoxFit.cover),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: Transform.scale(scale: 2.2, child: Avatar(p!))),
                ),
                Wrap(alignment: WrapAlignment.center, children: [
                  TextButton(onPressed: () => change('avatar_url'), child: Text(tr('تغيير الصورة'))),
                  TextButton(onPressed: () => change('cover_url'), child: Text(tr('تغيير الغلاف'))),
                ]),
                Center(child: nameOf(p!)),
                TextField(controller: name, maxLength: 30, decoration: InputDecoration(labelText: tr('الاسم'))),
                const SizedBox(height: 8),
                TextField(controller: bio, maxLength: 150, decoration: InputDecoration(labelText: tr('النبذة'))),
                ListTile(
                  leading: const Icon(Icons.alternate_email),
                  title: Text('${p!['username']}', textDirection: TextDirection.ltr),
                  subtitle: Text(tr('تغيير اليوزر: مرتان كل 5 أيام')),
                  onTap: () async {
                    final u = await ask(context, tr('اليوزر الجديد'), '${p!['username']}');
                    if (u == null || u.isEmpty) return;
                    try {
                      if (!await allowed(text: u)) throw blocked;
                      await db.rpc('change_username', params: {'new_name': u.toLowerCase()});
                      await db.auth.refreshSession();
                      if (mounted) setState(() => p!['username'] = u.toLowerCase());
                    } on PostgrestException catch (e) {
                      if (context.mounted) toast(context, e.message);
                    }
                  },
                ),
                Text(tr('لون البروفايل')),
                picker('color'),
                ThemeLibrary(p!, onPick: (key) => setState(() => p!['theme'] = key)),
                if (p!['is_developer'] == true) ...[
                  const SizedBox(height: 16),
                  Text(tr('لون الاسم (للمطور)')),
                  picker('name_color'),
                  const SizedBox(height: 16),
                  Text(tr('لون الدائرة المضيئة')),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final c in <int?>[null, 0xFFFFC107, 0xFFFF2D75, 0xFF00E5FF, 0xFF39FF14, 0xFFB026FF, 0xFFFF1744, 0xFF2979FF, 0xFFFFFFFF])
                      InkWell(
                        onTap: () => setState(() => p!['ring_color'] = c),
                        child: CircleAvatar(
                          backgroundColor: c == null ? Colors.grey : Color(c),
                          child: p!['ring_color'] == c
                              ? const Icon(Icons.check, color: Colors.black)
                              : c == null
                                  ? const Icon(Icons.auto_awesome, color: Colors.white)
                                  : null,
                        ),
                      ),
                  ]),
                ],
                if (perks(p!)) ...[
                  TextButton.icon(
                      onPressed: () => change('avatar_url', gif: true),
                      icon: const Icon(Icons.gif_box),
                      label: Text(tr('صورة GIF متحركة'))),
                ],
                const SizedBox(height: 24),
                FilledButton(onPressed: save, child: Text(tr('حفظ'))),
              ]),
      );
}

class ViewProfile extends StatefulWidget {
  final String id;
  const ViewProfile(this.id, {super.key});
  @override
  State<ViewProfile> createState() => _ViewProfileState();
}

class _ViewProfileState extends State<ViewProfile> {
  Map<String, dynamic>? p;
  bool following = false, followsMe = false, admin = false;
  int followers = 0;
  List<String> fans = [], subs = [];
  List<Map<String, dynamic>> posts = [];
  List<Map<String, dynamic>> myReels = [];
  int postsLikes = 0, followingCount = 0;
  bool canSee = false, blocked = false;

  @override
  void initState() {
    super.initState();
    load();
  }

  String? error;

  Future<void> load() async {
    try {
      await fetch();
    } catch (e) {
      if (mounted) setState(() => error = '${e}');
    }
  }

  Future<void> fetch() async {
    final v = await db.from('profiles').select().eq('id', widget.id).single();
    final mine = await db.from('profiles').select('is_developer').eq('id', me).single();
    final f = await db.from('follows').select().or('follower.eq.${widget.id},followed.eq.${widget.id}');
    final mineposts = await db.from('posts').select('*, likes(user_id)').eq('author', widget.id).order('created_at');
    final minereels = await db
        .from('reels')
        .select('id,url,title,views_count,status,reel_likes(user_id)')
        .eq('author', widget.id)
        .order('created_at');
    final counts = (await db.rpc('follow_counts', params: {'u': widget.id}) as List).first;
    final block = await db.from('blocks').select().eq('blocker', me).eq('blocked', widget.id).maybeSingle();
    if (!mounted) return;
    setState(() {
      blocked = block != null;
      posts = mineposts;
      // مجموع إعجابات التغريدات والريلز معاً
      postsLikes = mineposts.fold<int>(0, (sum, p) => sum + (p['likes'] as List).length) +
          minereels.fold<int>(0, (sum, r) => sum + (r['reel_likes'] as List).length);
      myReels = minereels;
      fans = [for (final x in f) if (x['followed'] == widget.id) x['follower']];
      subs = [for (final x in f) if (x['follower'] == widget.id) x['followed']];
      p = v;
      admin = mine['is_developer'] == true;
      following = f.any((x) => x['follower'] == me && x['followed'] == widget.id);
      followsMe = f.any((x) => x['follower'] == widget.id && x['followed'] == me);
      followers = counts['followers'];
      followingCount = counts['following'];
      canSee = widget.id == me || v['is_private'] != true || admin || following && followsMe;
    });
  }

  Future<void> toggle() async {
    try {
      following
          ? await db.from('follows').delete().eq('follower', me).eq('followed', widget.id)
          : await db.from('follows').insert({'followed': widget.id});
      await load();
    } catch (_) {
      if (mounted) toast(context, tr('تعذرت العملية'));
    }
  }

  @override
  Widget build(BuildContext context) => themed(p, profile());

  Widget profile() => Scaffold(
        appBar: AppBar(title: Text(p?['name'] ?? ''), actions: [
          if (widget.id == me)
            IconButton(icon: const Icon(Icons.menu), onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const Settings()));
              load();
            }),
        ]),
        body: p == null
            ? Center(child: error == null ? const CircularProgressIndicator() : SelectableText(error!))
            : ListView(children: [
                SizedBox(
                  height: 250,
                  child: Stack(children: [
                    Container(
                      height: 200,
                      width: double.infinity,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                          gradient: themeOf(p) != null
                              ? LinearGradient(colors: [themeOf(p)!.back, themeOf(p)!.main, themeOf(p)!.back])
                              : brand,
                          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28))),
                      child: p!['cover_url'] == null ? null : Image.network(p!['cover_url'], fit: BoxFit.cover),
                    ),
                    Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(color: themeOf(p)?.back ?? night, shape: BoxShape.circle),
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                                color: themeOf(p)?.main,
                                gradient: themeOf(p) == null ? brand : null,
                                shape: BoxShape.circle),
                            child: CircleAvatar(
                              radius: 44,
                              backgroundColor: themeOf(p)?.back ?? night,
                              child: Transform.scale(scale: 1.8, child: Avatar(p!)),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
                Center(child: nameOf(p!)),
                Center(child: Text('@${p!['username'] ?? ''}', textDirection: TextDirection.ltr)),
                if (admin && widget.id != me && p!['is_developer'] != true)
                  Center(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.block, color: Colors.red),
                      label: Text(p!['banned'] == true ? tr('مبند: تغيير المدة') : tr('بند الحساب')),
                      onPressed: () async {
                        final d = await choose(
                            context, {'1': tr('يوم'), '7': tr('أسبوع'), '30': tr('شهر'), '-1': tr('إلى الأبد'), '0': tr('رفع الحظر')});
                        if (d == null) return;
                        try {
                          await db.rpc('set_ban_for', params: {'target': widget.id, 'days': int.parse(d)});
                          await load();
                        } catch (e) {
                          if (context.mounted) toast(context, '${e}');
                        }
                      },
                    ),
                  ),
                if (admin && widget.id != me)
                  Wrap(alignment: WrapAlignment.center, children: [
                    for (final b in {'blue': tr('توثيق أزرق لشهر'), 'pink': tr('توثيق وردي لشهر')}.entries)
                      TextButton(
                          onPressed: () async {
                            await db.rpc('set_badge', params: {'target': widget.id, 'kind': b.key});
                            load();
                          },
                          child: Text(b.value)),
                    if (p!['badge'] != null)
                      TextButton(
                          onPressed: () async {
                            try {
                              await db.rpc('set_badge', params: {'target': widget.id, 'kind': null});
                              await load();
                            } catch (e) {
                              if (context.mounted) toast(context, '${e}');
                            }
                          },
                          child: Text(tr('نزع التوثيق'), style: TextStyle(color: Colors.red))),
                  ]),
                if (p!['bio'] != '') Center(child: Text(p!['bio'])),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                    stat(tr('الإعجابات'), postsLikes, null),
                    stat(tr('المتابعون'), followers, canSee ? fans : null),
                    stat(tr('يتابعهم'), followingCount, canSee ? subs : null),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: widget.id == me
                      ? OutlinedButton.icon(
                          icon: const Icon(Icons.edit),
                          label: Text(tr('تعديل الملف')),
                          onPressed: () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => const Profile()));
                            load();
                          })
                      : Column(children: [
                          Busy(
                              action: toggle,
                              builder: (tap, busy) => FilledButton(
                                  onPressed: tap,
                                  child: busy
                                      ? spinner
                                      : Text(following ? tr('إلغاء المتابعة') : followsMe ? tr('رد المتابعة') : tr('متابعة')))),
                          if (following && followsMe)
                            TextButton(
                                onPressed: () => Navigator.push(
                                    context, MaterialPageRoute(builder: (_) => Chat(p!, admin))),
                                child: Text(tr('مراسلة'))),
                          TextButton.icon(
                              icon: const Icon(Icons.block, color: Colors.red),
                              label: Text(blocked ? tr('إلغاء البلوك') : tr('بلوك')),
                              onPressed: () async {
                                if (await choose(context, {'yes': tr('تأكيد')}) != 'yes') return;
                                try {
                                  blocked
                                      ? await db.from('blocks').delete().eq('blocker', me).eq('blocked', widget.id)
                                      : await db.from('blocks').insert({'blocked': widget.id});
                                  await load();
                                } catch (e) {
                                  if (context.mounted) toast(context, '${e}');
                                }
                              }),
                        ]),
                ),
                DefaultTabController(
                  length: 2,
                  child: Column(children: [
                    const TabBar(tabs: [Tab(icon: Icon(Icons.grid_on)), Tab(icon: Icon(Icons.movie))]),
                    SizedBox(
                      height: 300,
                      child: TabBarView(children: [
                        GridView.count(
                          crossAxisCount: 3,
                          mainAxisSpacing: 2,
                          crossAxisSpacing: 2,
                          children: [
                            for (final x in posts)
                              InkWell(
                                onTap: () async {
                                  await Navigator.push(
                                      context, MaterialPageRoute(builder: (_) => PostPage(x['id'], admin)));
                                  load();
                                },
                                child: x['image'] != null
                                    ? Image.network(x['image'], fit: BoxFit.cover)
                                    : Container(color: panel, padding: const EdgeInsets.all(8), child: Text(x['body'])),
                              ),
                          ],
                        ),
                        GridView.count(
                          crossAxisCount: 3,
                          mainAxisSpacing: 2,
                          crossAxisSpacing: 2,
                          children: [
                            for (final x in myReels)
                              InkWell(
                                onTap: () => go(context, Watch(open: x['url'])),
                                child: Stack(fit: StackFit.expand, children: [
                                  ReelThumb(x['url']),
                                  Positioned(
                                    right: 4,
                                    bottom: 4,
                                    child: Text('👁 ${x['views_count'] ?? 0}',
                                        style: const TextStyle(color: Colors.white, fontSize: 11, shadows: [Shadow(blurRadius: 4)])),
                                  ),
                                ]),
                              ),
                          ],
                        ),
                      ]),
                    ),
                  ]),
                ),
              ]),
      );

  Widget stat(String label, int n, List<String>? ids) => InkWell(
        onTap: ids == null ? null : () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => People(title: label, ids: ids))),
        child: Column(children: [Text('${n}', style: Theme.of(context).textTheme.titleLarge), Text(label)]),
      );
}

class Settings extends StatefulWidget {
  const Settings({super.key});
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  Map<String, dynamic>? p;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final v = await db.from('profiles').select().eq('id', me).single();
    if (mounted) setState(() => p = v);
  }

  Future<void> run(Future<dynamic> Function() action, String done) async {
    try {
      await action();
      await load();
      if (mounted) toast(context, done);
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  void save(String key, Object value) {
    setState(() => prefs.value = {...prefs.value, key: value});
    db.auth.updateUser(UserAttributes(data: {key: value}));
  }

  Widget head(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Text(t, style: const TextStyle(color: mint, fontWeight: FontWeight.bold)));

  Widget item(IconData i, String t, VoidCallback f) => ListTile(leading: Icon(i), title: Text(t), onTap: f);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('الإعدادات'))),
        body: ListView(children: [
          head(tr('الحساب')),
          item(Icons.edit, tr('تعديل الملف'), () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Profile()))),
          item(Icons.key, tr('تغيير كلمة المرور'), () async {
            final v = await ask(context, tr('كلمة مرور جديدة'), '', secret: true);
            if (v != null && v.isNotEmpty) run(() => db.auth.updateUser(UserAttributes(password: v)), tr('تم التغيير'));
          }),
          SwitchListTile(
              secondary: const Icon(Icons.lock),
              title: Text(tr('حساب خاص')),
              subtitle: Text(tr('لا يرى متابعيك ومن تتابعهم إلا أصدقاؤك')),
              value: p?['is_private'] == true,
              onChanged: p == null
                  ? null
                  : (v) => run(() => db.from('profiles').update({'is_private': v}).eq('id', me), tr('تم'))),
          SwitchListTile(
              secondary: const Icon(Icons.visibility_off),
              title: Text(tr('إخفاء اتصالي')),
              subtitle: Text(tr('يطبق عند إعادة فتح التطبيق')),
              value: prefs.value['hide_online'] == true,
              onChanged: (v) => save('hide_online', v)),
          head('Language · اللغة'),
          const LanguagePicker(),
          head(tr('المظهر')),
          SwitchListTile(
              secondary: Icon(isLight ? Icons.light_mode : Icons.dark_mode),
              title: Text(tr('الوضع الساطع')),
              value: isLight,
              onChanged: (v) => save('light', v)),
          ListTile(
            leading: const Icon(Icons.text_fields),
            title: Text(tr('حجم الخط')),
            subtitle: Slider(
              min: 0.8,
              max: 1.4,
              divisions: 6,
              value: (prefs.value['font'] as num? ?? 1).toDouble(),
              onChanged: (v) => setState(() => prefs.value = {...prefs.value, 'font': v}),
              onChangeEnd: (v) => save('font', v),
            ),
          ),
          SwitchListTile(
              secondary: const Icon(Icons.schedule),
              title: Text(tr('إظهار وقت الرسائل')),
              value: prefs.value['time'] != false,
              onChanged: (v) => save('time', v)),
          head(tr('التوثيق')),
          item(Icons.verified, tr('المطالبة بالتوثيق (100 متابع)'),
              () => run(() => db.rpc('claim_badge'), tr('تم توثيقك لمدة 30 يوماً'))),
          item(Icons.shopping_bag, tr('شراء التوثيق'), () => go(context, const BuyBadge())),
          if (p?['is_developer'] == true)
            SwitchListTile(
                secondary: const Icon(Icons.auto_awesome),
                title: Text(tr('الدائرة المضيئة')),
                value: p!['ring'] != false,
                onChanged: (v) => run(() => db.from('profiles').update({'ring': v}).eq('id', me), tr('تم'))),
          if (p?['is_developer'] == true) ...[
            head(tr('المطور')),
            item(Icons.block, tr('الحسابات المحظورة'), () async {
              final b = await db.from('profiles').select('id').eq('banned', true);
              if (context.mounted) {
                Navigator.push(context, MaterialPageRoute(
                    builder: (_) => People(title: tr('المحظورون'), ids: [for (final x in b) x['id']])));
              }
            }),
          ],
          if (p?['is_developer'] == true)
            item(Icons.gavel, tr('الطعون'),
                () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Pleas()))),
          item(Icons.lock_clock, tr('الرسائل المؤجلة'),
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Letters()))),
          item(Icons.person_off, tr('قائمة البلوك'), () async {
            final b = await db.from('blocks').select('blocked').eq('blocker', me);
            if (context.mounted) {
              go(context, People(title: tr('قائمة البلوك'), ids: [for (final x in b) x['blocked']]));
            }
          }),
          head(tr('الجلسة')),
          item(Icons.logout, tr('تسجيل الخروج'), () {
            Navigator.pop(context);
            db.auth.signOut();
          }),
        ]),
      );
}

class Posts extends StatefulWidget {
  const Posts({super.key});
  @override
  State<Posts> createState() => _PostsState();
}

class _PostsState extends State<Posts> {
  late Future<List<Map<String, dynamic>>> posts = load();
  bool admin = false;

  Future<List<Map<String, dynamic>>> load() async {
    final mine = await db.from('profiles').select('is_developer').eq('id', me).single();
    admin = mine['is_developer'] == true;
    return db.from('posts').select(postFields).order('created_at').limit(50);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('التغريدات'))),
        body: Column(children: [
          Expanded(
            child: FutureBuilder(
              future: posts,
              builder: (_, s) {
                if (s.hasError) return Center(child: Text(tr('تعذر التحميل')));
                if (!s.hasData) return const Center(child: CircularProgressIndicator());
                return ListView(children: [
                  for (final x in s.data!)
                    PostCard(x, admin, key: ValueKey(x['id']), changed: () => setState(() => posts = load())),
                ]);
              },
            ),
          ),
        ]),
      );
}

class Logo extends StatelessWidget {
  const Logo({super.key});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.ltr, children: [
        const ZoneMark(34),
        const SizedBox(width: 8),
        Text('zone chat', textDirection: TextDirection.ltr, style: GoogleFonts.righteous(fontSize: 22)),
      ]);
}

// شعار zone chat من ملف icon.png
class ZoneMark extends StatelessWidget {
  final double size;
  const ZoneMark(this.size, {super.key});
  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: Image.asset('icon.png', width: size, height: size));
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 3, version = 0;
  late final RealtimeChannel presence = db.channel('online');

  @override
  void dispose() {
    db.removeChannel(presence);
    stopSounds();
    online.value = {};
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    prefs.value = {...?db.auth.currentUser?.userMetadata, 'lang': deviceLang};
    initPush();
    db.rpc('lift_ban').then((_) {}, onError: (_) {});
    listenCalls(context);
    listenSounds();
    presence.onPresenceSync((_) {
      online.value = {for (final s in presence.presenceState()) for (final p in s.presences) p.payload['id'] as String};
    }).subscribe((status, _) async {
      if (status == RealtimeSubscribeStatus.subscribed && prefs.value['hide_online'] != true) {
        await presence.track({'id': me});
      }
    });
  }

  Future<void> pick(int i) async {
    if (i != 2) {
      setState(() => tab = i);
      return;
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const Compose()));
    if (mounted) setState(() => version++);
  }

  static List<(Icon, String)> get items => [
    (const Icon(Icons.chat_bubble_rounded), tr('الرسائل')),
    (const Icon(Icons.search), tr('البحث')),
    (const Icon(Icons.add_box, color: mint, size: 36), tr('نشر')),
    (const Icon(Icons.home_rounded), tr('الرئيسية')),
    (const Icon(Icons.account_circle), tr('ملفي')),
    (const Icon(Icons.movie_rounded), tr('ريلز')),
  ];

  @override
  Widget build(BuildContext context) {
    final page = KeyedSubtree(
      key: ValueKey('${tab}-${version}'),
      child: [const Messages(), People(title: tr('البحث')), const SizedBox(), const Feed(), ViewProfile(me), const Watch()][tab],
    );
    // الشاشة العريضة (الحاسوب): القائمة على الجانب والمحتوى بعرض مريح في الوسط
    if (MediaQuery.of(context).size.width >= 800) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            backgroundColor: panel,
            groupAlignment: 0,
            labelType: NavigationRailLabelType.all,
            selectedIndex: tab,
            onDestinationSelected: pick,
            destinations: [for (final d in items) NavigationRailDestination(icon: d.$1, label: Text(d.$2))],
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 960), child: page),
            ),
          ),
        ]),
      );
    }
    return Scaffold(
      body: page,
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: NavigationBar(
              backgroundColor: panel,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
              selectedIndex: tab,
              onDestinationSelected: pick,
              destinations: [for (final d in items) NavigationDestination(icon: d.$1, label: d.$2)],
            ),
          ),
        ),
      ),
    );
  }
}

// البحث، وقوائم المتابعين
class People extends StatefulWidget {
  final String title;
  final List<String>? ids;
  const People({super.key, required this.title, this.ids});
  @override
  State<People> createState() => _PeopleState();
}

class _PeopleState extends State<People> {
  String q = '';
  late final all = db.from('profiles').select().neq('id', widget.ids == null ? me : '00000000-0000-0000-0000-000000000000').order('name', ascending: true);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: InputDecoration(hintText: tr('بحث'), prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => q = v.toLowerCase()),
            ),
          ),
          Expanded(
            child: FutureBuilder(
              future: all,
              builder: (_, s) => !s.hasData
                  ? Center(child: s.hasError ? Text('${s.error}') : const CircularProgressIndicator())
                  : ListView(children: [
                      for (final p in s.data!)
                        if ((widget.ids?.contains(p['id']) ?? p['banned'] != true) && '${p['name']} ${p['username']}'.toLowerCase().contains(q))
                          ListTile(
                            leading: Avatar(p),
                            title: nameOf(p),
                            subtitle: Text('@${p['username'] ?? ''}', textDirection: TextDirection.ltr),
                            onTap: () => Navigator.push(
                                context, MaterialPageRoute(builder: (_) => ViewProfile(p['id']))),
                          ),
                    ]),
            ),
          ),
        ]),
      );
}

class Compose extends StatefulWidget {
  const Compose({super.key});
  @override
  State<Compose> createState() => _ComposeState();
}

class _ComposeState extends State<Compose> {
  final input = TextEditingController();
  String? image;
  bool uploading = false, posting = false;

  Future<void> addImage() async {
    setState(() => uploading = true);
    final url = await pickAndUpload(context);
    if (!mounted) return;
    setState(() {
      uploading = false;
      if (url != null) image = url;
    });
  }

  Future<void> publish() async {
    if (posting || uploading) return;
    if (input.text.trim().isEmpty && image == null) return toast(context, tr('اكتب شيئاً أو أضف صورة'));
    setState(() => posting = true);
    try {
      await db.from('posts').insert({'body': input.text.trim(), 'image': image});
      // posting تبقى true بعد النجاح حتى لا يُرسل المنشور مرتين
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => posting = false);
      toast(context, tr('تعذر النشر، تحقق من الاتصال وحاول مجدداً'));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('منشور جديد'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: input, maxLength: 280, maxLines: 4,
              decoration: InputDecoration(hintText: tr('ماذا يحدث؟'))),
          if (image != null) Image.network(image!, height: 220),
          TextButton.icon(
            icon: uploading ? spinner : const Icon(Icons.image),
            label: Text(uploading ? tr('جارٍ رفع الصورة...') : tr('إضافة صورة')),
            onPressed: uploading || posting ? null : addImage,
          ),
          FilledButton(
            onPressed: uploading || posting ? null : publish,
            child: posting ? spinner : Text(tr('نشر')),
          ),
        ]),
      );
}

class Messages extends StatelessWidget {
  const Messages({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: SafeArea(
          child: Column(children: [
            Material(color: panel, child: TabBar(tabs: [Tab(text: tr('المحادثات')), Tab(text: tr('الطلبات')), Tab(text: tr('السيرفرات'))])),
            const Expanded(child: TabBarView(children: [Home(), Requests(), Servers()])),
          ]),
        ),
      );
}

class Requests extends StatefulWidget {
  const Requests({super.key});
  @override
  State<Requests> createState() => _RequestsState();
}

class _RequestsState extends State<Requests> {
  late Future<List<Map<String, dynamic>>> list = load();

  Future<List<Map<String, dynamic>>> load() async {
    final f = await db.from('follows').select().or('follower.eq.${me},followed.eq.${me}');
    final mine = {for (final x in f) if (x['follower'] == me) x['followed']};
    final ids = [for (final x in f) if (x['followed'] == me && !mine.contains(x['follower'])) x['follower']];
    return db.from('profiles').select().inFilter('id', ids);
  }

  Future<void> answer(String id, bool accept) async {
    try {
      accept
          ? await db.from('follows').insert({'followed': id})
          : await db.from('follows').delete().eq('follower', id).eq('followed', me);
      if (mounted) setState(() => list = load());
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: FutureBuilder(
          future: list,
          builder: (_, s) {
            if (!s.hasData) {
              return Center(child: s.hasError ? Text('${s.error}') : const CircularProgressIndicator());
            }
            if (s.data!.isEmpty) return Center(child: Text(tr('لا توجد طلبات')));
            return ListView(children: [
              for (final p in s.data!)
                ListTile(
                  leading: Avatar(p),
                  title: nameOf(p),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    Busy(
                        key: ValueKey('yes-${p['id']}'),
                        action: () => answer(p['id'], true),
                        builder: (tap, busy) => IconButton(
                            icon: busy ? spinner : const Icon(Icons.check_circle, color: Colors.green), onPressed: tap)),
                    Busy(
                        key: ValueKey('no-${p['id']}'),
                        action: () => answer(p['id'], false),
                        builder: (tap, busy) => IconButton(
                            icon: busy ? spinner : const Icon(Icons.cancel, color: Colors.red), onPressed: tap)),
                  ]),
                ),
            ]);
          },
        ),
      );
}

class Voice extends StatefulWidget {
  final String url;
  const Voice(this.url, {super.key});
  @override
  State<Voice> createState() => _VoiceState();
}

class _VoiceState extends State<Voice> {
  final player = AudioPlayer();
  Duration at = Duration.zero, total = Duration.zero;
  bool playing = false;

  @override
  void initState() {
    super.initState();
    player.onPositionChanged.listen((d) {
      if (mounted) setState(() => at = d);
    });
    player.onDurationChanged.listen((d) {
      if (mounted) setState(() => total = d);
    });
    player.onPlayerStateChanged.listen((x) {
      if (mounted) setState(() => playing = x == PlayerState.playing);
    });
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 240,
        child: Row(textDirection: TextDirection.ltr, children: [
          IconButton.filled(
            style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: violet),
            icon: Icon(playing ? Icons.pause : Icons.play_arrow),
            onPressed: () => playing ? player.pause() : player.play(UrlSource(widget.url)),
          ),
          Expanded(
            child: LinearProgressIndicator(
              value: total.inMilliseconds == 0 ? 0 : (at.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0),
              color: Colors.white,
              backgroundColor: Colors.white24,
            ),
          ),
          const SizedBox(width: 8),
          Text('${at.inMinutes}:${(at.inSeconds % 60).toString().padLeft(2, '0')}'),
        ]),
      );
}

const postFields = '*, profiles!posts_author_fkey(*), likes(user_id), comments(id)';

void zoom(BuildContext context, String url) => Navigator.push(
    context,
    MaterialPageRoute(
        builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(),
            body: Center(child: InteractiveViewer(maxScale: 5, child: Image.network(url))))));

Future<String?> choose(BuildContext context, Map<String, String> options) => showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final o in options.entries)
              ListTile(title: Text(o.value), onTap: () => Navigator.pop(c, o.key)),
          ]),
        ));

Future<String?> ask(BuildContext context, String title, String start, {bool secret = false}) {
  final t = TextEditingController(text: start);
  return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
            title: Text(title),
            content: TextField(controller: t, obscureText: secret, autofocus: true),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('إلغاء'))),
              FilledButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: Text(tr('تم'))),
            ],
          ));
}

class PostCard extends StatelessWidget {
  final Map<String, dynamic> x;
  final bool admin;
  final VoidCallback changed;
  const PostCard(this.x, this.admin, {super.key, required this.changed});

  Future<void> run(BuildContext context, Future<dynamic> Function() action) async {
    try {
      await action();
      changed();
    } catch (e) {
      if (context.mounted) toast(context, '${e}');
    }
  }

  Widget act(IconData icon, String label, VoidCallback? tap, [Color? color]) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 18, color: color ?? Colors.grey),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(color: color ?? Colors.grey, fontSize: 13)),
          ]),
        ),
      );

  String get age {
    final d = DateTime.now().difference(DateTime.parse(x['created_at']));
    if (d.inMinutes < 60) return tr('{0}د', [d.inMinutes]);
    if (d.inHours < 24) return tr('{0}س', [d.inHours]);
    return tr('{0}ي', [d.inDays]);
  }

  // عرض مريح على الحاسوب
  @override
  Widget build(BuildContext context) =>
      Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: card(context)));

  Widget card(BuildContext context) {
    final liked = (x['likes'] as List).any((l) => l['user_id'] == me);
    Future<void> open() async {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => PostPage(x['id'], admin)));
      changed();
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ViewProfile(x['author']))),
            child: Avatar(x['profiles'])),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: nameOf(x['profiles'])),
              const SizedBox(width: 6),
              Flexible(
                child: Text('@${x['profiles']['username'] ?? ''} · ${age}',
                    overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.grey, fontSize: 13)),
              ),
              const Spacer(),
              if (admin || x['author'] == me)
                Busy(
                    action: () async {
                      if (!await confirmDelete(context, tr('ستُحذف هذه التغريدة نهائياً مع تعليقاتها وإعجاباتها.'))) return;
                      if (context.mounted) await run(context, () => db.from('posts').delete().eq('id', x['id']));
                    },
                    builder: (tap, busy) => act(Icons.delete_outline, '', tap)),
            ]),
            if (x['body'] != '') Padding(padding: const EdgeInsets.only(top: 4), child: Text(x['body'])),
            if (x['image'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: InkWell(
                  onTap: () => zoom(context, x['image']),
                  child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.network(x['image'], width: double.infinity, fit: BoxFit.fitWidth)),
                ),
              ),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              act(Icons.mode_comment_outlined, '${(x['comments'] as List).length}', open),
              Busy(
                  action: () => run(
                      context,
                      () async => liked
                          ? await db.from('likes').delete().eq('post_id', x['id']).eq('user_id', me)
                          : await db.from('likes').insert({'post_id': x['id']})),
                  builder: (tap, busy) => act(liked ? Icons.favorite : Icons.favorite_border,
                      '${(x['likes'] as List).length}', tap, liked ? Colors.pink : null)),
              act(Icons.ios_share, '', () async {
                await Clipboard.setData(ClipboardData(text: '${x['body']}\n${x['image'] ?? ''}'.trim()));
                if (context.mounted) toast(context, tr('تم النسخ'));
              }),
              const SizedBox(width: 24),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class PostPage extends StatefulWidget {
  final int id;
  final bool admin;
  const PostPage(this.id, this.admin, {super.key});
  @override
  State<PostPage> createState() => _PostPageState();
}

class _PostPageState extends State<PostPage> {
  final input = TextEditingController();
  Map<String, dynamic>? post;
  List<Map<String, dynamic>> comments = [];

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final p = await db.from('posts').select(postFields).eq('id', widget.id).maybeSingle();
    if (p == null) {
      if (mounted) Navigator.pop(context);
      return;
    }
    final c = await db
        .from('comments')
        .select('*, profiles!comments_author_fkey(*)')
        .eq('post_id', widget.id)
        .order('created_at', ascending: true);
    if (mounted) {
      setState(() {
        post = p;
        comments = c;
      });
    }
  }

  bool sending = false;

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      if (!await allowed(text: text)) throw blocked;
      await db.from('comments').insert({'post_id': widget.id, 'body': text});
      if (mounted && input.text.trim() == text) input.clear();
      await load();
    } catch (e) {
      if (mounted) toast(context, e == blocked ? blocked : tr('لم يُرسل التعليق، حاول مجدداً'));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('التغريدة'))),
        body: post == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(children: [
                PostCard(post!, widget.admin, changed: load),
                for (final c in comments)
                  ListTile(
                    leading: Avatar(c['profiles']),
                    title: nameOf(c['profiles']),
                    subtitle: Text(c['body']),
                    trailing: widget.admin || c['author'] == me
                        ? Busy(
                            key: ValueKey(c['id']),
                            action: () async {
                              if (!await confirmDelete(context, tr('سيُحذف هذا التعليق:\n«{0}»', [c['body']]))) return;
                              try {
                                await db.from('comments').delete().eq('id', c['id']);
                                await load();
                              } catch (_) {
                                if (mounted) toast(context, tr('تعذر الحذف'));
                              }
                            },
                            builder: (tap, busy) =>
                                IconButton(icon: busy ? spinner : const Icon(Icons.close), onPressed: tap))
                        : null,
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    controller: input,
                    onSubmitted: (_) => send(),
                    decoration: InputDecoration(
                        hintText: tr('اكتب تعليقاً'),
                        suffixIcon: IconButton(icon: sending ? spinner : const Icon(Icons.send), onPressed: sending ? null : send)),
                  ),
                ),
              ]),
      );
}

class ReelComments extends StatefulWidget {
  final int id;
  final bool admin;
  const ReelComments(this.id, this.admin, {super.key});
  @override
  State<ReelComments> createState() => _ReelCommentsState();
}

class _ReelCommentsState extends State<ReelComments> {
  final input = TextEditingController();
  List<Map<String, dynamic>> comments = [];

  @override
  void initState() {
    super.initState();
    run(() async {});
  }

  Future<void> run(Future<dynamic> Function() action) async {
    try {
      await action();
      final c = await db
          .from('reel_comments')
          .select('*, profiles!reel_comments_author_fkey(*)')
          .eq('reel_id', widget.id)
          .order('created_at', ascending: true);
      if (mounted) setState(() => comments = c);
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  bool sending = false;

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty || sending) return;
    setState(() => sending = true);
    await run(() async {
      if (!await allowed(text: text)) {
        if (mounted) toast(context, blocked);
        return;
      }
      await db.from('reel_comments').insert({'reel_id': widget.id, 'body': text});
      if (mounted && input.text.trim() == text) input.clear();
    });
    if (mounted) setState(() => sending = false);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: 400,
          child: Column(children: [
            Expanded(
              child: ListView(children: [
                for (final c in comments)
                  ListTile(
                    leading: Avatar(c['profiles']),
                    title: nameOf(c['profiles']),
                    subtitle: Text(c['body']),
                    trailing: widget.admin || c['author'] == me
                        ? Busy(
                            key: ValueKey(c['id']),
                            action: () async {
                              if (!await confirmDelete(context, tr('سيُحذف هذا التعليق:\n«{0}»', [c['body']]))) return;
                              await run(() => db.from('reel_comments').delete().eq('id', c['id']));
                            },
                            builder: (tap, busy) =>
                                IconButton(icon: busy ? spinner : const Icon(Icons.close), onPressed: tap))
                        : null,
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: TextField(
                controller: input,
                maxLength: 300,
                onSubmitted: (_) => send(),
                decoration: InputDecoration(
                    hintText: tr('اكتب تعليقاً'),
                    suffixIcon: IconButton(icon: sending ? spinner : const Icon(Icons.send), onPressed: sending ? null : send)),
              ),
            ),
          ]),
        ),
      );
}

// صورة مصغرة للمقطع: من Cloudinary، وإن تعذرت تُعرض أول لقطة من الفيديو
class ReelThumb extends StatelessWidget {
  final String url;
  const ReelThumb(this.url, {super.key});

  @override
  Widget build(BuildContext context) => Image.network(
        url.replaceFirst('/video/upload/', '/video/upload/so_0,w_300/').replaceFirst(RegExp(r'\.mp4$'), '.jpg'),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => FirstFrame(url),
      );
}

class FirstFrame extends StatefulWidget {
  final String url;
  const FirstFrame(this.url, {super.key});
  @override
  State<FirstFrame> createState() => _FirstFrameState();
}

class _FirstFrameState extends State<FirstFrame> {
  late final VideoPlayerController video = VideoPlayerController.networkUrl(Uri.parse(widget.url));

  @override
  void initState() {
    super.initState();
    video.initialize().then((_) {
      if (mounted) setState(() {});
    }, onError: (_) {});
  }

  @override
  void dispose() {
    video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !video.value.isInitialized
      ? Container(color: panel, child: const Icon(Icons.movie, color: Colors.white38))
      : FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(width: video.value.size.width, height: video.value.size.height, child: VideoPlayer(video)),
        );
}

class TopBar extends StatelessWidget {
  const TopBar({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(8),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Logo(),
          IconButton(tooltip: tr('الإعدادات'), icon: const Icon(Icons.settings), onPressed: () => go(context, const Settings())),
        ]),
      );
}

class Feed extends StatelessWidget {
  const Feed({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: SafeArea(
          child: Column(children: [
            TopBar(),
            TabBar(tabs: [Tab(text: tr('من تتابعهم')), Tab(text: tr('الكل'))]),
            Expanded(child: TabBarView(children: [Timeline(), Posts()])),
          ]),
        ),
      );
}

class Timeline extends StatefulWidget {
  const Timeline({super.key});
  @override
  State<Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<Timeline> {
  List<Map<String, dynamic>> posts = [], people = [];
  bool admin = false, loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final mine = await db.from('profiles').select('is_developer').eq('id', me).single();
      final f = await db.from('follows').select('followed').eq('follower', me);
      final ids = <String>[me, for (final x in f) x['followed']];
      final p = await db.from('posts').select(postFields).inFilter('author', ids).order('created_at').limit(50);
      final r = await db.from('profiles').select().inFilter('id', [for (final x in f) x['followed']]);
      if (mounted) {
        setState(() {
          admin = mine['is_developer'] == true;
          posts = p;
          people = r;
        });
      }
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
        if (people.isNotEmpty)
          SizedBox(
            height: 100,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final p in people)
                InkWell(
                  onTap: () => go(context, ViewProfile(p['id'])),
                  child: SizedBox(
                    width: 84,
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Avatar(p),
                      const SizedBox(height: 6),
                      Text(p['name'], maxLines: 1, overflow: TextOverflow.ellipsis),
                    ]),
                  ),
                ),
            ]),
          ),
        if (posts.isEmpty && people.isEmpty)
          Padding(padding: EdgeInsets.all(32), child: Center(child: Text(tr('تابع أشخاصاً لتظهر منشوراتهم هنا')))),
        for (final x in posts) PostCard(x, admin, key: ValueKey(x['id']), changed: load),
      ]),
    );
  }
}
