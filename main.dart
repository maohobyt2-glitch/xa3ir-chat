import 'push.dart';
import 'dart:math' as math;
import 'call.dart';
import 'extra.dart';
import 'dart:io';
import 'dart:convert';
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

const violet = Color(0xFF7C3AED), mint = Color(0xFFEC4899);
const brand = LinearGradient(colors: [violet, mint], begin: Alignment.topRight, end: Alignment.bottomLeft);
const night = Color(0xFF07040F), panel = Color(0xFF17112A);

ThemeData theme(Brightness b) {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: violet, brightness: Brightness.dark)
        .copyWith(surface: night, surfaceContainerLowest: const Color(0xFF060914)),
    scaffoldBackgroundColor: night,
    appBarTheme: const AppBarTheme(backgroundColor: panel, scrolledUnderElevation: 0),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: panel,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
    ),
  );
  return base.copyWith(textTheme: GoogleFonts.cairoTextTheme(base.textTheme));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseKey);
  runApp(MaterialApp(
    title: 'xa3ir chat',
    debugShowCheckedModeBanner: false,
    theme: theme(Brightness.light),
    darkTheme: theme(Brightness.dark),
    builder: (context, child) => ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Directionality(
            textDirection: TextDirection.rtl,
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
  ));
}

void toast(BuildContext c, String text) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(text)));

Future<String?> pickAndUpload(BuildContext context) async {
  try {
    XFile? f;
    if (Platform.isWindows) {
      final r = await FilePicker.platform.pickFiles(type: FileType.image);
      if (r != null) f = XFile(r.files.single.path!);
    } else {
      f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, imageQuality: 70);
    }
    if (f == null) return null;
    final bytes = await f.readAsBytes();
    final ext = f.name.split('.').last.toLowerCase();
    final type = const {'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'webp': 'image/webp', 'gif': 'image/gif'}[ext];
    if (type == null || bytes.length > 2 * 1024 * 1024) {
      if (context.mounted) toast(context, 'اختر صورة (jpg, png, webp, gif) أصغر من 2 ميغابايت');
      return null;
    }
    final path = '$me/${DateTime.now().millisecondsSinceEpoch}.$ext';
    await db.storage.from('media').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
    return db.storage.from('media').getPublicUrl(path);
  } catch (_) {
    if (context.mounted) toast(context, 'تعذر رفع الصورة');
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
  bool signUp = false, hide = true, busy = false;

  Future<void> submit() async {
    final u = user.text.trim().toLowerCase();
    final isEmail = u.contains('@');
    if (!isEmail && !RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(u)) {
      return toast(context, 'اكتب بريداً، أو يوزر من 3 إلى 20 حرفاً لاتينياً أو رقماً أو _');
    }
    if (pass.text.length < 6) return toast(context, 'كلمة المرور 6 أحرف على الأقل');
    final email = isEmail ? u : '$u$userDomain';
    setState(() => busy = true);
    try {
      if (signUp) {
        await db.auth.signUp(email: email, password: pass.text, data: {'name': u.split('@').first});
      } else {
        await db.auth.signInWithPassword(email: email, password: pass.text);
      }
    } on AuthException catch (e) {
      if (mounted) {
        toast(
            context,
            e.message.contains('Invalid login')
                ? 'اسم المستخدم أو كلمة المرور غير صحيحة'
                : e.message.contains('already registered') || e.message.contains('Database error')
                    ? 'اسم المستخدم محجوز'
                    : e.message);
      }
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(gradient: brand, borderRadius: BorderRadius.circular(26)),
                  child: const Icon(Icons.bolt_rounded, size: 48, color: Colors.white),
                ),
                const SizedBox(height: 8),
                Text('xa3ir CHAT', textDirection: TextDirection.ltr, style: GoogleFonts.pacifico(fontSize: 30)),
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                      color: panel.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: violet.withOpacity(0.35))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('دخول')),
                        ButtonSegment(value: true, label: Text('حساب جديد')),
                      ],
                      selected: {signUp},
                      onSelectionChanged: (v) => setState(() => signUp = v.first),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: user,
                      textDirection: TextDirection.ltr,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'اليوزر أو البريد',
                        helperText: signUp ? 'سجّل ببريدك لتستطيع استعادة كلمة المرور' : null,
                        prefixIcon: const Icon(Icons.alternate_email),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: pass,
                      obscureText: hide,
                      textDirection: TextDirection.ltr,
                      onSubmitted: (_) => submit(),
                      decoration: InputDecoration(
                        labelText: 'كلمة المرور',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: 'إظهار كلمة المرور',
                          icon: Icon(hide ? Icons.visibility : Icons.visibility_off),
                          onPressed: () => setState(() => hide = !hide),
                        ),
                      ),
                    ),
                    if (!signUp)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          onPressed: () => Navigator.push(
                              context, MaterialPageRoute(builder: (_) => ResetPassword(user.text.trim()))),
                          child: const Text('نسيت كلمة المرور؟'),
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: busy ? null : submit,
                      child: Text(busy ? 'لحظة...' : signUp ? 'إنشاء الحساب' : 'دخول'),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Row(children: [
                        Expanded(child: Divider()),
                        Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('أو')),
                        Expanded(child: Divider()),
                      ]),
                    ),
                    const GoogleButton(),
                  ]),
                ),
              ]),
            ),
          ),
        ),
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
  bool sent = false, verified = false, busy = false;

  Future<void> run(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> send() => run(() async {
        final e = email.text.trim().toLowerCase();
        if (!e.contains('@')) throw 'اكتب البريد الذي سجّلت به';
        await db.auth.resetPasswordForEmail(e);
        if (mounted) setState(() => sent = true);
      });

  Future<void> change() => run(() async {
        if (pass.text.length < 6) throw 'كلمة المرور 6 أحرف على الأقل';
        if (!verified) {
          await db.auth.verifyOTP(
              type: OtpType.recovery, email: email.text.trim().toLowerCase(), token: code.text.trim());
          verified = true;
        }
        await db.auth.updateUser(UserAttributes(password: pass.text));
        if (!mounted) return;
        toast(context, 'تم تغيير كلمة المرور');
        Navigator.pop(context);
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('استعادة كلمة المرور')),
        body: ListView(padding: const EdgeInsets.all(24), children: [
          Text(sent
              ? 'إن كان البريد مسجلاً فسيصلك رمز. تفقد أيضاً مجلد الرسائل غير المرغوبة.'
              : 'اكتب بريدك لنرسل إليك رمزاً. حسابات اليوزر دون بريد يراسل أصحابها المطور.'),
          const SizedBox(height: 16),
          TextField(
              controller: email,
              enabled: !sent,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'البريد الإلكتروني')),
          if (sent) ...[
            const SizedBox(height: 12),
            TextField(
                controller: code,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الرمز')),
            const SizedBox(height: 12),
            TextField(
                controller: pass,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
          ],
          const SizedBox(height: 20),
          FilledButton(
              onPressed: busy ? null : sent ? change : send,
              child: Text(sent ? 'تغيير كلمة المرور' : 'إرسال الرمز')),
          if (sent) TextButton(onPressed: busy ? null : send, child: const Text('إعادة إرسال الرمز')),
        ]),
      );
}

// صورة البروفايل، مع إطار متحرك للمطور فقط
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
  Widget build(BuildContext context) {
    final circle = CircleAvatar(
      backgroundColor: Color(widget.p['color']),
      foregroundColor: Colors.white,
      backgroundImage: widget.p['avatar_url'] == null ? null : NetworkImage(widget.p['avatar_url']),
      child: widget.p['avatar_url'] == null ? Text((widget.p['name'] as String).characters.first) : null,
    );
    if (widget.p['is_developer'] != true || widget.p['ring'] == false) return circle;
    return Stack(alignment: Alignment.center, children: [
      RotationTransition(
        turns: spin,
        child: Container(
          width: 48,
          height: 48,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(colors: [Colors.amber, Colors.pink, Colors.cyan, Colors.amber]),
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
          child: Icon(Icons.verified, size: 17, color: p['badge'] == 'pink' ? mint : Colors.lightBlue),
        ),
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
            ? const Text('إضافة أعضاء')
            : TextField(controller: title, maxLength: 30, decoration: const InputDecoration(hintText: 'اسم المجموعة')),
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
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, chosen.toList()), child: const Text('تم')),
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
    final groups = await db.from('groups').select().order('name');
    final people = await db.from('profiles').select().order('name');
    final f = await db.from('follows').select().or('follower.eq.$me,followed.eq.$me');
    final out = {for (final x in f) if (x['follower'] == me) x['followed']};
    for (final p in people) {
      p['friend'] = out.contains(p['id']) && f.any((x) => x['follower'] == p['id']);
    }
    return [
      for (final g in groups) {...g, 'group': true, 'color': 0xFF6C5CE7, 'bio': 'مجموعة'},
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
      if (mounted) toast(context, 'تعذر إنشاء المجموعة: $e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
            onPressed: newGroup, icon: const Icon(Icons.group_add), label: const Text('مجموعة')),
        appBar: AppBar(title: const Logo(), actions: [
          IconButton(tooltip: 'الإعدادات', icon: const Icon(Icons.menu), onPressed: () =>
              Navigator.push(context, MaterialPageRoute(builder: (_) => const Settings()))),
        ]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              decoration: const InputDecoration(hintText: 'ابحث عن مستخدم', prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => query = v.toLowerCase()),
            ),
          ),
          Expanded(
            child: FutureBuilder(
              future: users,
              builder: (context, s) {
                if (s.hasError) return const Center(child: Text('تعذر التحميل، تحقق من الاتصال'));
                if (!s.hasData) return const Center(child: CircularProgressIndicator());
                final mine = s.data!.firstWhere((p) => p['id'] == me);
                if (mine['banned'] == true) return const Center(child: Text('تم حظر حسابك'));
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
                        list[i]['friend'] == false ? 'ليس صديقاً بعد' : list[i]['bio'], maxLines: 1),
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
  bool get isGroup => widget.other['group'] == true;
  Map<String, dynamic> get target => {isGroup ? 'group_id' : 'receiver': widget.other['id']};
  Map<String, String> names = {};

  static const quickEmojis = ['👍', '❤️', '😂', '😮', '😢', '🔥'];
  Map<int, List<Map<String, dynamic>>> reactionsByMsg = {};
  RealtimeChannel? reactionsChannel;

  @override
  void initState() {
    super.initState();
    db.from('profiles').select('id,name').then((list) {
      if (mounted) setState(() => names = {for (final p in list) p['id']: p['name']});
    });
    loadReactions();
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
      if (mounted) toast(context, '$e');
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
      if (mounted) toast(context, 'تمت الإضافة');
    } catch (_) {
      if (mounted) toast(context, 'تعذرت الإضافة');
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
        color: mine ? null : panel,
        borderRadius: BorderRadiusDirectional.only(
            topStart: r, topEnd: r, bottomStart: mine ? tail : r, bottomEnd: mine ? r : tail),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
        if (isGroup && !mine)
          Text(names[m['sender']] ?? '', style: const TextStyle(color: mint, fontWeight: FontWeight.bold)),
        Theme(
          data: Theme.of(context).copyWith(
              textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Colors.white))),
          child: content(m),
        ),
        reactionsRow((m['id'] as num).toInt()),
        if (prefs.value['time'] != false)
          Text('${t.hour}:${t.minute.toString().padLeft(2, '0')}${m['edited'] == true ? ' · معدلة' : ''}',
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
          if (body.isNotEmpty) ListTile(title: const Text('نسخ'), onTap: () => Navigator.pop(c, 'copy')),
          if (mine && body.isNotEmpty) ListTile(title: const Text('تعديل'), onTap: () => Navigator.pop(c, 'edit')),
          if (mine) ListTile(title: const Text('حذف للجميع'), onTap: () => Navigator.pop(c, 'delete')),
        ]),
      ),
    );
    if (!mounted || a == null) return;
    if (a == 'copy') {
      await Clipboard.setData(ClipboardData(text: body));
      return;
    }
    var change = <String, dynamic>{'body': 'تم حذف هذه الرسالة', 'image': null, 'audio': null};
    if (a == 'edit') {
      final text = await ask(context, 'تعديل الرسالة', body);
      if (text == null || text.isEmpty) return;
      final mark = (m['body'] as String).startsWith(secretMark) ? secretMark : '';
      change = {'body': '$mark$text', 'edited': true};
    }
    try {
      await db.from('messages').update(change).eq('id', m['id']);
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  Future<void> toggleBan() async {
    final days = await choose(context, {'1': 'يوم', '7': 'أسبوع', '30': 'شهر', '-1': 'إلى الأبد', '0': 'رفع الحظر'});
    if (days == null) return;
    try {
      await db.rpc('set_ban_for', params: {'target': widget.other['id'], 'days': int.parse(days)});
      if (mounted) setState(() => widget.other['banned'] = days != '0');
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  final rec = AudioRecorder();
  bool recording = false, secret = false;
  int? revealed;

  @override
  void dispose() {
    rec.dispose();
    input.dispose();
    reactionsChannel?.unsubscribe();
    if (reactionsChannel != null) db.removeChannel(reactionsChannel!);
    super.dispose();
  }

  Future<void> record() async {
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
      final path = '$me/${DateTime.now().millisecondsSinceEpoch}.m4a';
      await db.storage.from('media').upload(path, File(file), fileOptions: const FileOptions(contentType: 'audio/mp4'));
      await db.from('messages').insert({...target, 'body': '', 'audio': db.storage.from('media').getPublicUrl(path)});
    } catch (e) {
      if (mounted) {
        setState(() => recording = false);
        toast(context, 'تعذر إرسال التسجيل: $e');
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
    if (!body.startsWith(secretMark)) return linkText(context, body);
    return GestureDetector(
      onTapDown: (_) => setState(() => revealed = m['id']),
      onTapUp: (_) => setState(() => revealed = null),
      onTapCancel: () => setState(() => revealed = null),
      child: Text(revealed == m['id'] ? body.substring(1) : '🕶 حبر سري: اضغط مطولاً'),
    );
  }

  Future<void> sendImage() async {
    final url = await pickAndUpload(context);
    if (url == null) return;
    try {
      await db.from('messages').insert({...target, 'body': '', 'image': url});
    } catch (_) {
      if (mounted) toast(context, 'لم تُرسل الصورة');
    }
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty) return;
    input.clear();
    try {
      await db.from('messages').insert({...target, 'body': secret ? '$secretMark$text' : text});
    } catch (_) {
      input.text = text;
      if (mounted) toast(context, 'لم تُرسل الرسالة، حاول مجدداً');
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
              IconButton(tooltip: 'إضافة أعضاء', icon: const Icon(Icons.person_add), onPressed: addMembers),
            if (!isGroup && widget.admin && widget.other['is_developer'] != true)
              IconButton(
                tooltip: widget.other['banned'] == true ? 'رفع الحظر' : 'حظر',
                icon: Icon(widget.other['banned'] == true ? Icons.lock_open : Icons.block),
                onPressed: toggleBan,
              ),
          ]),
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: StreamBuilder(
                stream: stream,
                builder: (_, s) {
                  if (s.hasError) return const Center(child: Text('انقطع الاتصال، أعد فتح المحادثة'));
                  final m = s.data ?? [];
                  if (s.hasData && m.isEmpty) return const Center(child: Text('ابدأ المحادثة 👋'));
                  return ListView.builder(
                    reverse: true,
                    itemCount: m.length,
                    itemBuilder: (_, i) => Align(
                      alignment: m[i]['sender'] == me
                          ? AlignmentDirectional.centerStart
                          : AlignmentDirectional.centerEnd,
                      child: bubble(m[i]),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(children: [
                PopupMenuButton<String>(
                  icon: Icon(secret ? Icons.visibility_off : Icons.add_circle, color: mint, size: 30),
                  onSelected: (v) => v == 'letter'
                      ? writeLetter(context, widget.other['id'])
                      : v == 'image' ? sendImage() : setState(() => secret = !secret),
                  itemBuilder: (_) => [
                    if (!isGroup) const PopupMenuItem(value: 'letter', child: Text('⏳ رسالة مؤجلة')),
                    const PopupMenuItem(value: 'image', child: Text('🖼️ إرسال صورة')),
                    PopupMenuItem(value: 'secret', child: Text(secret ? '🕶 إيقاف الحبر السري' : '🕶 الحبر السري')),
                  ],
                ),
                if (recording) IconButton(tooltip: 'إلغاء', icon: const Icon(Icons.delete), onPressed: cancelRecord),
                Expanded(
                  child: TextField(
                    controller: input,
                    onSubmitted: (_) => send(),
                    decoration: InputDecoration(
                        hintText: recording ? 'جارٍ التسجيل...' : secret ? 'رسالة سرية' : 'اكتب رسالة'),
                  ),
                ),
                IconButton(
                  tooltip: recording ? 'إرسال التسجيل' : 'تسجيل صوتي',
                  icon: Icon(recording ? Icons.stop_circle : Icons.mic, color: recording ? Colors.red : null),
                  onPressed: record,
                ),
                DecoratedBox(
                  decoration: const BoxDecoration(gradient: brand, shape: BoxShape.circle),
                  child: IconButton(
                      tooltip: 'إرسال', icon: const Icon(Icons.send, color: Colors.white), onPressed: send),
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
      }).eq('id', me);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) toast(context, 'تعذر الحفظ: الاسم مطلوب (30 حرفاً) والنبذة حتى 150');
    }
  }

  Future<void> change(String key) async {
    final url = await pickAndUpload(context);
    if (url != null && mounted) setState(() => p![key] = url);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('ملفي')),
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
                  TextButton(onPressed: () => change('avatar_url'), child: const Text('تغيير الصورة')),
                  TextButton(onPressed: () => change('cover_url'), child: const Text('تغيير الغلاف')),
                ]),
                Center(child: nameOf(p!)),
                TextField(controller: name, maxLength: 30, decoration: const InputDecoration(labelText: 'الاسم')),
                const SizedBox(height: 8),
                TextField(controller: bio, maxLength: 150, decoration: const InputDecoration(labelText: 'النبذة')),
                const Text('لون البروفايل'),
                picker('color'),
                if (p!['is_developer'] == true) ...[
                  const SizedBox(height: 16),
                  const Text('لون الاسم (للمطور)'),
                  picker('name_color'),
                ],
                const SizedBox(height: 24),
                FilledButton(onPressed: save, child: const Text('حفظ')),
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
  bool canSee = false;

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
      if (mounted) setState(() => error = '$e');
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
    if (!mounted) return;
    setState(() {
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
      if (mounted) toast(context, 'تعذرت العملية');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
                      decoration: const BoxDecoration(
                          gradient: brand, borderRadius: BorderRadius.vertical(bottom: Radius.circular(28))),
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
                          decoration: const BoxDecoration(color: night, shape: BoxShape.circle),
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(gradient: brand, shape: BoxShape.circle),
                            child: CircleAvatar(
                              radius: 44,
                              backgroundColor: night,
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
                      label: Text(p!['banned'] == true ? 'محظور: تغيير الحظر' : 'حظر الحساب'),
                      onPressed: () async {
                        final d = await choose(
                            context, {'1': 'يوم', '7': 'أسبوع', '30': 'شهر', '-1': 'إلى الأبد', '0': 'رفع الحظر'});
                        if (d == null) return;
                        try {
                          await db.rpc('set_ban_for', params: {'target': widget.id, 'days': int.parse(d)});
                          await load();
                        } catch (e) {
                          if (context.mounted) toast(context, '$e');
                        }
                      },
                    ),
                  ),
                if (admin && widget.id != me)
                  Wrap(alignment: WrapAlignment.center, children: [
                    for (final b in const {'blue': 'توثيق أزرق لشهر', 'pink': 'توثيق وردي لشهر'}.entries)
                      TextButton(
                          onPressed: () async {
                            await db.rpc('set_badge', params: {'target': widget.id, 'kind': b.key});
                            load();
                          },
                          child: Text(b.value)),
                  ]),
                if (p!['bio'] != '') Center(child: Text(p!['bio'])),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                    stat('الإعجابات', postsLikes, null),
                    stat('المتابعون', followers, canSee ? fans : null),
                    stat('يتابعهم', followingCount, canSee ? subs : null),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: widget.id == me
                      ? OutlinedButton.icon(
                          icon: const Icon(Icons.edit),
                          label: const Text('تعديل الملف'),
                          onPressed: () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => const Profile()));
                            load();
                          })
                      : Column(children: [
                          FilledButton(
                              onPressed: toggle,
                              child: Text(following ? 'إلغاء المتابعة' : followsMe ? 'رد المتابعة' : 'متابعة')),
                          if (following && followsMe)
                            TextButton(
                                onPressed: () => Navigator.push(
                                    context, MaterialPageRoute(builder: (_) => Chat(p!, admin))),
                                child: const Text('مراسلة')),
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
                                  Thumb(x['url']),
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
        child: Column(children: [Text('$n', style: Theme.of(context).textTheme.titleLarge), Text(label)]),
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
      if (mounted) toast(context, '$e');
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
        appBar: AppBar(title: const Text('الإعدادات')),
        body: ListView(children: [
          head('الحساب'),
          item(Icons.edit, 'تعديل الملف', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Profile()))),
          item(Icons.key, 'تغيير كلمة المرور', () async {
            final v = await ask(context, 'كلمة مرور جديدة', '', secret: true);
            if (v != null && v.isNotEmpty) run(() => db.auth.updateUser(UserAttributes(password: v)), 'تم التغيير');
          }),
          SwitchListTile(
              secondary: const Icon(Icons.lock),
              title: const Text('حساب خاص'),
              subtitle: const Text('لا يرى متابعيك ومن تتابعهم إلا أصدقاؤك'),
              value: p?['is_private'] == true,
              onChanged: p == null
                  ? null
                  : (v) => run(() => db.from('profiles').update({'is_private': v}).eq('id', me), 'تم')),
          head('المظهر'),
          ListTile(
            leading: const Icon(Icons.text_fields),
            title: const Text('حجم الخط'),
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
              title: const Text('إظهار وقت الرسائل'),
              value: prefs.value['time'] != false,
              onChanged: (v) => save('time', v)),
          head('التوثيق'),
          item(Icons.verified, 'المطالبة بالتوثيق (100 متابع)',
              () => run(() => db.rpc('claim_badge'), 'تم توثيقك لمدة 30 يوماً')),
          item(Icons.shopping_bag, 'شراء التوثيق', () => showDialog(
              context: context,
              builder: (_) => const AlertDialog(
                  title: Text('اشتراك شهري'),
                  content: Text('تواصل مع المطور @xa3ir للاتفاق على الدفع، وسيفعّل توثيقك لمدة 30 يوماً.')))),
          if (p?['is_developer'] == true) ...[
            head('المطور'),
            SwitchListTile(
                secondary: const Icon(Icons.auto_awesome),
                title: const Text('الدائرة المضيئة'),
                value: p!['ring'] != false,
                onChanged: (v) => run(() => db.from('profiles').update({'ring': v}).eq('id', me), 'تم')),
            item(Icons.block, 'الحسابات المحظورة', () async {
              final b = await db.from('profiles').select('id').eq('banned', true);
              if (context.mounted) {
                Navigator.push(context, MaterialPageRoute(
                    builder: (_) => People(title: 'المحظورون', ids: [for (final x in b) x['id']])));
              }
            }),
          ],
          if (p?['is_developer'] == true)
            item(Icons.gavel, 'الطعون',
                () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Pleas()))),
          item(Icons.lock_clock, 'الرسائل المؤجلة',
              () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Letters()))),
          head('الجلسة'),
          item(Icons.logout, 'تسجيل الخروج', () {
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
        appBar: AppBar(title: const Text('التغريدات')),
        body: Column(children: [
          Expanded(
            child: FutureBuilder(
              future: posts,
              builder: (_, s) {
                if (s.hasError) return const Center(child: Text('تعذر التحميل'));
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
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(gradient: brand, borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.bolt_rounded, color: Colors.white),
        ),
        const SizedBox(width: 8),
        Text('xa3ir CHAT', textDirection: TextDirection.ltr, style: GoogleFonts.pacifico(fontSize: 22)),
      ]);
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 3, version = 0;

  @override
  void initState() {
    super.initState();
    prefs.value = {...?db.auth.currentUser?.userMetadata};
    initPush();
    db.rpc('lift_ban').then((_) {}, onError: (_) {});
    listenCalls(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: KeyedSubtree(
          key: ValueKey('$tab-$version'),
          child: [const Messages(), const People(title: 'البحث'), const SizedBox(), const Feed(), ViewProfile(me), const Watch()][tab],
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: night,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
          selectedIndex: tab,
          onDestinationSelected: (i) async {
            if (i != 2) {
              setState(() => tab = i);
              return;
            }
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const Compose()));
            if (mounted) setState(() => version++);
          },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.chat_bubble_rounded), label: 'الرسائل'),
            NavigationDestination(icon: Icon(Icons.search), label: 'البحث'),
            NavigationDestination(icon: Icon(Icons.add_box, color: mint, size: 36), label: 'نشر'),
            NavigationDestination(icon: Icon(Icons.home_rounded), label: 'الرئيسية'),
            NavigationDestination(icon: Icon(Icons.account_circle), label: 'ملفي'),
            NavigationDestination(icon: Icon(Icons.movie_rounded), label: 'ريلز'),
          ],
        ),
      );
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
              decoration: const InputDecoration(hintText: 'بحث', prefixIcon: Icon(Icons.search)),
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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('منشور جديد')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: input, maxLength: 280, maxLines: 4,
              decoration: const InputDecoration(hintText: 'ماذا يحدث؟')),
          if (image != null) Image.network(image!, height: 220),
          TextButton.icon(
            icon: const Icon(Icons.image),
            label: const Text('إضافة صورة'),
            onPressed: () async {
              final url = await pickAndUpload(context);
              if (url != null && mounted) setState(() => image = url);
            },
          ),
          FilledButton(
            child: const Text('نشر'),
            onPressed: () async {
              try {
                await db.from('posts').insert({'body': input.text.trim(), 'image': image});
                if (context.mounted) Navigator.pop(context);
              } catch (e) {
                if (context.mounted) toast(context, 'تعذر النشر: $e');
              }
            },
          ),
        ]),
      );
}

class Messages extends StatelessWidget {
  const Messages({super.key});
  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 2,
        child: SafeArea(
          child: Column(children: [
            Material(color: panel, child: TabBar(tabs: [Tab(text: 'المحادثات'), Tab(text: 'طلبات المراسلة')])),
            Expanded(child: TabBarView(children: [Home(), Requests()])),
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
    final f = await db.from('follows').select().or('follower.eq.$me,followed.eq.$me');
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
      if (mounted) toast(context, '$e');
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
            if (s.data!.isEmpty) return const Center(child: Text('لا توجد طلبات'));
            return ListView(children: [
              for (final p in s.data!)
                ListTile(
                  leading: Avatar(p),
                  title: nameOf(p),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(Icons.check_circle, color: Colors.green), onPressed: () => answer(p['id'], true)),
                    IconButton(icon: const Icon(Icons.cancel, color: Colors.red), onPressed: () => answer(p['id'], false)),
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
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('إلغاء')),
              FilledButton(onPressed: () => Navigator.pop(c, t.text.trim()), child: const Text('تم')),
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
      if (context.mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final liked = (x['likes'] as List).any((l) => l['user_id'] == me);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Avatar(x['profiles']),
          const SizedBox(width: 10),
          Expanded(child: nameOf(x['profiles'])),
          if (admin || x['author'] == me)
            IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => run(context, () => db.from('posts').delete().eq('id', x['id']))),
        ]),
        if (x['body'] != '') Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(x['body'])),
        if (x['image'] != null)
          InkWell(
              onTap: () => zoom(context, x['image']),
              child: Image.network(x['image'], width: double.infinity, height: 260, fit: BoxFit.cover)),
        Row(children: [
          IconButton(
              icon: Icon(liked ? Icons.favorite : Icons.favorite_border, color: liked ? Colors.red : null),
              onPressed: () => run(
                  context,
                  () async => liked
                      ? await db.from('likes').delete().eq('post_id', x['id']).eq('user_id', me)
                      : await db.from('likes').insert({'post_id': x['id']}))),
          Text('${(x['likes'] as List).length}'),
          IconButton(
              icon: const Icon(Icons.mode_comment_outlined),
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => PostPage(x['id'], admin)));
                changed();
              }),
          Text('${(x['comments'] as List).length}'),
        ]),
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

  Future<void> send() async {
    try {
      await db.from('comments').insert({'post_id': widget.id, 'body': input.text.trim()});
      input.clear();
      await load();
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('التغريدة')),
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
                        ? IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () async {
                              await db.from('comments').delete().eq('id', c['id']);
                              load();
                            })
                        : null,
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    controller: input,
                    onSubmitted: (_) => send(),
                    decoration: InputDecoration(
                        hintText: 'اكتب تعليقاً',
                        suffixIcon: IconButton(icon: const Icon(Icons.send), onPressed: send)),
                  ),
                ),
              ]),
      );
}

class Reels extends StatefulWidget {
  const Reels({super.key});
  @override
  State<Reels> createState() => _ReelsState();
}

class _ReelsState extends State<Reels> {
  final pages = PageController();
  List<Map<String, dynamic>>? reels;
  bool admin = false, busy = false;
  int index = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final mine = await db.from('profiles').select('is_developer').eq('id', me).single();
      final r = await db
          .from('reels')
          .select('*, profiles!reels_author_fkey(*), reel_likes(user_id), reel_comments(id)')
          .order('created_at')
          .limit(30);
      if (mounted) {
        setState(() {
          admin = mine['is_developer'] == true;
          reels = r;
          index = index.clamp(0, r.isEmpty ? 0 : r.length - 1);
        });
      }
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  void move(int step) {
    final next = index + step;
    if (next < 0 || next >= (reels?.length ?? 0)) return;
    pages.animateToPage(next, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Future<void> upload() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.video);
    final path = picked?.files.single.path;
    if (path == null || !mounted) return;
    final title = await ask(context, 'عنوان المقطع', '');
    if (title == null || !mounted) return;
    if (title.length > 100) return toast(context, 'العنوان حتى 100 حرف');
    setState(() => busy = true);
    try {
      final file = File(path);
      if (await file.length() > 15 * 1024 * 1024) throw 'الحد الأقصى 15 ميغابايت';
      final check = VideoPlayerController.file(file);
      await check.initialize();
      final length = check.value.duration;
      await check.dispose();
      if (length > const Duration(seconds: 60)) throw 'الحد الأقصى دقيقة واحدة';
      final signed = (await db.functions.invoke('sign')).data as Map;
      final request = http.MultipartRequest('POST', Uri.parse(signed['url']))
        ..fields.addAll(Map<String, String>.from(signed['fields']))
        ..files.add(await http.MultipartFile.fromPath('file', path));
      final response = await http.Response.fromStream(await request.send());
      if (response.statusCode != 200) throw 'تعذر الرفع: ${response.body}';
      final row = await db
          .from('reels')
          .insert({'url': jsonDecode(response.body)['secure_url'], 'title': title})
          .select('id')
          .single();
      if (mounted) toast(context, 'جارٍ فحص المقطع...');
      await db.functions.invoke('moderate', body: {'id': row['id']});
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
    if (mounted) setState(() => busy = false);
    await load();
  }

  Future<void> run(Future<dynamic> Function() action) async {
    try {
      await action();
      await load();
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  Future<void> share(Map<String, dynamic> r) async {
    try {
      final f = await db.from('follows').select().or('follower.eq.$me,followed.eq.$me');
      final mine = {for (final x in f) if (x['follower'] == me) x['followed']};
      final ids = [for (final x in f) if (x['followed'] == me && mine.contains(x['follower'])) x['follower']];
      final friends = await db.from('profiles').select('id,name').inFilter('id', ids);
      if (!mounted) return;
      final to = await choose(context, {
        'copy': '🔗 نسخ الرابط',
        for (final p in friends.take(8)) p['id']: 'إرسال إلى ${p['name']}',
      });
      if (to == null) return;
      final text = '🎬 ${r['title']}\n${r['url']}';
      if (to == 'copy') {
        await Clipboard.setData(ClipboardData(text: r['url']));
      } else {
        await db.from('messages').insert({'receiver': to, 'body': text});
      }
      if (mounted) toast(context, to == 'copy' ? 'نُسخ الرابط' : 'أُرسل');
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  Widget action(IconData icon, String label, VoidCallback? tap, [Color? color]) => Column(children: [
        IconButton(icon: Icon(icon, color: color, size: 28), onPressed: tap),
        if (label != '') Text(label),
      ]);

  Widget page(Map<String, dynamic> r) => Column(key: ValueKey(r['id']), children: [
        ListTile(
          leading: Avatar(r['profiles']),
          title: nameOf(r['profiles']),
          subtitle: r['status'] == 'ok'
              ? null
              : Text(r['status'] == 'pending' ? 'قيد المراجعة' : 'مرفوض: محتوى مخالف'),
        ),
        Expanded(child: Clip1(r['url'])),
        if (r['title'] != '')
          Padding(padding: const EdgeInsets.all(8), child: Text(r['title'], maxLines: 2)),
      ]);

  @override
  Widget build(BuildContext context) {
    final list = reels;
    final r = list == null || list.isEmpty ? null : list[index];
    final liked = r != null && (r['reel_likes'] as List).any((l) => l['user_id'] == me);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => move(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => move(1),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Row(children: [
              Expanded(
                child: list == null
                    ? const Center(child: CircularProgressIndicator())
                    : list.isEmpty
                        ? const Center(child: Text('لا توجد ريلز بعد'))
                        : PageView(
                            controller: pages,
                            scrollDirection: Axis.vertical,
                            onPageChanged: (i) => setState(() => index = i),
                            children: [for (final x in list) page(x)],
                          ),
              ),
              SizedBox(
                width: 60,
                child: SingleChildScrollView(
                  child: Column(children: [
                    if (Platform.isWindows) ...[
                      action(Icons.keyboard_arrow_up, '', () => move(-1)),
                      action(Icons.keyboard_arrow_down, '', () => move(1)),
                    ],
                    if (r != null) ...[
                      action(
                          liked ? Icons.favorite : Icons.favorite_border,
                          '${(r['reel_likes'] as List).length}',
                          () => run(() async => liked
                              ? await db.from('reel_likes').delete().eq('reel_id', r['id']).eq('user_id', me)
                              : await db.from('reel_likes').insert({'reel_id': r['id']})),
                          liked ? Colors.red : null),
                      action(Icons.mode_comment_outlined, '${(r['reel_comments'] as List).length}', () async {
                        await showModalBottomSheet(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => ReelComments(r['id'], admin));
                        load();
                      }),
                      action(Icons.share, '', () => share(r)),
                      if (admin && r['status'] != 'ok')
                        action(Icons.check_circle, '',
                            () => run(() => db.rpc('review_reel', params: {'reel': r['id']})), Colors.green),
                      if (admin || r['author'] == me)
                        action(Icons.delete_outline, '',
                            () => run(() => db.from('reels').delete().eq('id', r['id']))),
                    ],
                    busy
                        ? const CircularProgressIndicator()
                        : action(Icons.video_call, '', () {
                            upload();
                          }, mint),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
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
      if (mounted) toast(context, '$e');
    }
  }

  void send() {
    final text = input.text.trim();
    if (text.isEmpty) return;
    run(() async {
      await db.from('reel_comments').insert({'reel_id': widget.id, 'body': text});
      input.clear();
    });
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
                        ? IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => run(() => db.from('reel_comments').delete().eq('id', c['id'])))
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
                    hintText: 'اكتب تعليقاً',
                    suffixIcon: IconButton(icon: const Icon(Icons.send), onPressed: send)),
              ),
            ),
          ]),
        ),
      );
}

// مشغّل المقطع: اضغط للتشغيل أو الإيقاف
class Clip1 extends StatefulWidget {
  final String url;
  const Clip1(this.url, {super.key});
  @override
  State<Clip1> createState() => _Clip1State();
}

class _Clip1State extends State<Clip1> {
  late final VideoPlayerController video;

  @override
  void initState() {
    super.initState();
    video = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    video.initialize().then((_) {
      if (!mounted) return;
      video.setLooping(true);
      video.play();
      setState(() {});
    });
  }

  @override
  void dispose() {
    video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !video.value.isInitialized
      ? const Center(child: CircularProgressIndicator())
      : GestureDetector(
          onTap: () => video.value.isPlaying ? video.pause() : video.play(),
          child: Center(child: AspectRatio(aspectRatio: video.value.aspectRatio, child: VideoPlayer(video))),
        );
}

class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  late Future<Map<String, dynamic>> mine = load();
  final text = TextEditingController();

  Future<Map<String, dynamic>> load() async {
    try {
      await db.rpc('lift_ban');
    } catch (_) {}
    final p = await db.from('profiles').select().eq('id', me).single();
    if (p['banned'] == true) {
      p['sent'] = await db.from('appeals').select().eq('user_id', me).maybeSingle() != null;
    }
    return p;
  }

  void reload() => setState(() => mine = load());

  Future<void> appeal() async {
    if (text.text.trim().isEmpty) return;
    try {
      await db.from('appeals').insert({'body': text.text.trim()});
      reload();
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: mine,
        builder: (context, s) {
          final p = s.data;
          if (p != null && p['banned'] != true) return const Shell();
          if (p == null && !s.hasError) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final until = p?['banned_until'] == null ? null : DateTime.parse(p!['banned_until']).toLocal();
          return Scaffold(
            body: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  const Icon(Icons.block, size: 72, color: Colors.red),
                  const SizedBox(height: 12),
                  Text(p == null ? 'تعذر الاتصال' : 'تم حظر حسابك',
                      style: Theme.of(context).textTheme.headlineSmall),
                  if (p != null)
                    Text(until == null
                        ? 'المدة: إلى الأبد'
                        : 'ينتهي في ${until.year}/${until.month}/${until.day} الساعة ${until.hour}:${until.minute.toString().padLeft(2, '0')}'),
                  const SizedBox(height: 24),
                  if (p != null && p['sent'] != true) ...[
                    TextField(
                        controller: text,
                        maxLength: 500,
                        maxLines: 3,
                        decoration: const InputDecoration(hintText: 'اكتب سبب الطعن')),
                    FilledButton(onPressed: appeal, child: const Text('تقديم طعن')),
                  ],
                  if (p?['sent'] == true) const Text('وصل طعنك، وهو قيد المراجعة'),
                  const SizedBox(height: 16),
                  OutlinedButton(onPressed: reload, child: const Text('تحديث')),
                  TextButton(onPressed: () => db.auth.signOut(), child: const Text('الدخول بحساب آخر')),
                ]),
              ),
            ),
          );
        },
      );
}

class Appeals extends StatefulWidget {
  const Appeals({super.key});
  @override
  State<Appeals> createState() => _AppealsState();
}

class _AppealsState extends State<Appeals> {
  late Future<List<Map<String, dynamic>>> list = load();

  Future<List<Map<String, dynamic>>> load() => db.from('appeals').select('*, profiles(*)').order('created_at');

  Future<void> run(Future<dynamic> Function() action) async {
    try {
      await action();
      if (mounted) setState(() => list = load());
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('الطعون')),
        body: FutureBuilder(
          future: list,
          builder: (_, s) {
            if (!s.hasData) {
              return Center(child: s.hasError ? Text('${s.error}') : const CircularProgressIndicator());
            }
            if (s.data!.isEmpty) return const Center(child: Text('لا توجد طعون'));
            return ListView(children: [
              for (final a in s.data!)
                ListTile(
                  leading: Avatar(a['profiles']),
                  title: nameOf(a['profiles']),
                  subtitle: Text(a['body']),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                        tooltip: 'رفع الحظر',
                        icon: const Icon(Icons.lock_open, color: Colors.green),
                        onPressed: () => run(() => db.rpc('set_ban_for', params: {'target': a['user_id'], 'days': 0}))),
                    IconButton(
                        tooltip: 'رفض الطعن',
                        icon: const Icon(Icons.close, color: Colors.red),
                        onPressed: () => run(() => db.from('appeals').delete().eq('user_id', a['user_id']))),
                  ]),
                ),
            ]);
          },
        ),
      );
}

// صورة مصغرة للمقطع: من Cloudinary، وإن تعذرت تُعرض أول لقطة من الفيديو
class Thumb extends StatelessWidget {
  final String url;
  const Thumb(this.url, {super.key});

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

class Feed extends StatelessWidget {
  const Feed({super.key});
  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 2,
        child: SafeArea(
          child: Column(children: [
            Padding(padding: EdgeInsets.all(8), child: Logo()),
            TabBar(tabs: [Tab(text: 'من تتابعهم'), Tab(text: 'الكل')]),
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
  List<Map<String, dynamic>> posts = [], reels = [];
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
      final r = await db
          .from('reels')
          .select('id,url')
          .inFilter('author', ids)
          .eq('status', 'ok')
          .order('created_at')
          .limit(10);
      if (mounted) {
        setState(() {
          admin = mine['is_developer'] == true;
          posts = p;
          reels = r;
        });
      }
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
        if (reels.isNotEmpty)
          SizedBox(
            height: 180,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final r in reels)
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: InkWell(
                    onTap: () => go(context, Watch(open: r['url'])),
                    child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(width: 110, child: Thumb(r['url']))),
                  ),
                ),
            ]),
          ),
        if (posts.isEmpty && reels.isEmpty)
          const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('تابع أشخاصاً لتظهر منشوراتهم هنا'))),
        for (final x in posts) PostCard(x, admin, key: ValueKey(x['id']), changed: load),
      ]),
    );
  }
}

class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key});

  Future<void> signIn(BuildContext context) async {
    HttpServer? server;
    try {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 3000);
      await db.auth.signInWithOAuth(OAuthProvider.google,
          redirectTo: 'http://localhost:3000', authScreenLaunchMode: LaunchMode.externalApplication);
      await for (final r in server.timeout(const Duration(minutes: 3))) {
        final code = r.uri.queryParameters['code'];
        final error = r.uri.queryParameters['error_description'];
        r.response
          ..headers.contentType = ContentType.html
          ..write('<meta charset="utf-8"><h2 dir="rtl">ارجع الآن إلى xa3ir CHAT</h2>');
        await r.response.close();
        if (error != null) throw error;
        if (code != null) {
          await db.auth.exchangeCodeForSession(code);
          break;
        }
      }
    } catch (e) {
      if (context.mounted) toast(context, 'تعذر الدخول بـ Google: $e');
    } finally {
      await server?.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.g_mobiledata, size: 32),
          label: const Text('المتابعة بحساب Google'),
          onPressed: () => signIn(context),
        ),
      );
}
