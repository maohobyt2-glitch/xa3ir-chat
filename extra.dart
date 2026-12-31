import 'i18n.dart';
import 'dart:convert';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';
import 'main.dart';
import 'likes.dart';
import 'ui.dart';

void go(BuildContext c, Widget page) => Navigator.push(c, MaterialPageRoute(builder: (_) => page));
String when(DateTime t) => '${t.year}/${t.month}/${t.day} ${t.hour}:${t.minute.toString().padLeft(2, '0')}';

// رابط مقطع داخل المحادثة يفتح المقطع في التطبيق
Widget linkText(BuildContext context, String body) {
  final url = RegExp(r'https://res\.cloudinary\.com/rfdajetc/video/\S+\.mp4').firstMatch(body)?.group(0);
  if (url == null) return Text(body);
  return TextButton.icon(
    onPressed: () => go(context, Watch(open: url)),
    icon: const Icon(Icons.play_circle, size: 32),
    label: Text(body.replaceAll(url, '').trim()),
  );
}

class Watch extends StatefulWidget {
  final String? open;
  const Watch({super.key, this.open});
  @override
  State<Watch> createState() => _WatchState();
}

class _WatchState extends State<Watch> {
  final pages = PageController();
  List<Map<String, dynamic>>? reels;
  bool admin = false, busy = false;
  int index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => wide.value++);
    load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.addPostFrameCallback((_) => wide.value--);
    pages.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final mine = await db.from('profiles').select('is_developer').eq('id', me).single();
      var q = db.from('reels').select('*, profiles!reels_author_fkey(*), reel_likes(user_id), reel_comments(id)');
      if (widget.open != null) q = q.eq('url', widget.open!);
      final r = await q.order('created_at').limit(100);
      final old = reels;
      if (old == null) {
        await rank(r);
      } else {
        // لا نعيد الترتيب أثناء المشاهدة
        final at = {for (var i = 0; i < old.length; i++) old[i]['id']: i};
        r.sort((a, b) => (at[a['id']] ?? old.length).compareTo(at[b['id']] ?? old.length));
      }
      if (!mounted) return;
      final first = reels == null;
      setState(() {
        admin = mine['is_developer'] == true;
        reels = r;
        index = index.clamp(0, r.isEmpty ? 0 : r.length - 1);
      });
      if (first) seen(0);
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  /// يقدّم المقاطع القريبة مما أعجبك: نفس الناشر أو كلمات مشابهة في العنوان
  Future<void> rank(List<Map<String, dynamic>> r) async {
    try {
      final likes = await db.from('reel_likes').select('reels(author, title)').eq('user_id', me).limit(100);
      Iterable<String> words(dynamic t) => '${t ?? ''}'.toLowerCase().split(' ').where((w) => w.length > 2);
      final authors = <dynamic, int>{};
      final liked = <String>{};
      for (final x in likes) {
        final v = x['reels'];
        if (v == null) continue;
        authors[v['author']] = (authors[v['author']] ?? 0) + 1;
        liked.addAll(words(v['title']));
      }
      if (authors.isEmpty) return;
      double score(Map<String, dynamic> v) {
        final mine = (v['reel_likes'] as List).any((l) => l['user_id'] == me);
        final a = (authors[v['author']] ?? 0).clamp(0, 5);
        final w = words(v['title']).where(liked.contains).length.clamp(0, 3);
        return a * 2.0 + w - (mine ? 6 : 0); // ما أعجبت به سابقاً يتأخر
      }

      final scores = {for (final v in r) v['id']: score(v)};
      final at = {for (var i = 0; i < r.length; i++) r[i]['id']: i};
      r.sort((a, b) {
        final c = scores[b['id']]!.compareTo(scores[a['id']]!);
        return c != 0 ? c : at[a['id']]!.compareTo(at[b['id']]!);
      });
    } catch (_) {
      // يبقى الترتيب بالأحدث
    }
  }

  void seen(int i) {
    if (i < (reels?.length ?? 0)) db.rpc('watched', params: {'reel': reels![i]['id']}).then((_) {}, onError: (_) {});
  }

  void move(int step) {
    final next = index + step;
    if (next < 0 || next >= (reels?.length ?? 0)) return;
    pages.animateToPage(next, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Future<void> run(Future<dynamic> Function() action) async {
    try {
      await action();
      await load();
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  Future<void> upload() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.video);
    final path = picked?.files.single.path;
    if (path == null || !mounted) return;
    final title = await ask(context, tr('عنوان المقطع'), '');
    if (title == null || !mounted) return;
    setState(() => busy = true);
    await run(() async {
      if (title.length > 100) throw tr('العنوان حتى 100 حرف');
      if (await File(path).length() > 15 * 1024 * 1024) throw tr('الحد الأقصى 15 ميغابايت');
      final check = VideoPlayerController.file(File(path));
      await check.initialize();
      final length = check.value.duration;
      await check.dispose();
      if (length > const Duration(seconds: 60)) throw tr('الحد الأقصى دقيقة واحدة');
      final signed = (await db.functions.invoke('sign')).data as Map;
      final request = http.MultipartRequest('POST', Uri.parse(signed['url']))
        ..fields.addAll(Map<String, String>.from(signed['fields']))
        ..files.add(await http.MultipartFile.fromPath('file', path));
      final response = await http.Response.fromStream(await request.send());
      if (response.statusCode != 200) throw tr('تعذر الرفع');
      final row = await db
          .from('reels')
          .insert({'url': jsonDecode(response.body)['secure_url'], 'title': title})
          .select('id')
          .single();
      if (mounted) toast(context, tr('جارٍ فحص المقطع...'));
      await db.functions.invoke('moderate', body: {'id': row['id']});
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> share(Map<String, dynamic> r) => run(() async {
        final f = await db.from('follows').select().or('follower.eq.${me},followed.eq.${me}');
        final mine = {for (final x in f) if (x['follower'] == me) x['followed']};
        final ids = [for (final x in f) if (x['followed'] == me && mine.contains(x['follower'])) x['follower']];
        final friends = await db.from('profiles').select().inFilter('id', ids);
        if (!mounted) return;
        final to = await shareSheet(friends, story: r['status'] == 'ok');
        if (to == null) return;
        if (to == 'story') {
          await db.from('stories').insert({'video': r['url']});
        } else if (to == 'copy') {
          await Clipboard.setData(ClipboardData(text: r['url']));
        } else {
          await db.from('messages').insert({'receiver': to, 'body': '🎬 ${r['title']}\n${r['url']}'});
        }
        if (mounted) toast(context, tr('تم'));
      });

  /// نافذة المشاركة: الأصدقاء بصورهم، ثم نسخ الرابط والقصة
  Future<String?> shareSheet(List<Map<String, dynamic>> friends, {required bool story}) {
    Widget action(BuildContext c, String value, IconData icon, String label) => InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.pop(c, value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CircleAvatar(radius: 26, backgroundColor: violet.withOpacity(0.18), child: Icon(icon, color: violet)),
              const SizedBox(height: 6),
              Text(label, style: const TextStyle(fontSize: 12)),
            ]),
          ),
        );
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(l3('مشاركة', 'Share', 'Partager'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (friends.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(l3('لا يوجد أصدقاء بعد', 'No friends yet', 'Pas encore d’amis')),
              )
            else
              Flexible(
                child: GridView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 100, mainAxisExtent: 104),
                  itemCount: friends.length,
                  itemBuilder: (_, i) => InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.pop(c, friends[i]['id'] as String),
                    child: Column(children: [
                      const SizedBox(height: 6),
                      SizedBox(width: 64, height: 64, child: Center(child: Transform.scale(scale: 1.3, child: Avatar(friends[i])))),
                      const SizedBox(height: 4),
                      Text('${friends[i]['name']}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                    ]),
                  ),
                ),
              ),
            const Divider(),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              action(c, 'copy', Icons.link, l3('نسخ الرابط', 'Copy link', 'Copier le lien')),
              if (story) action(c, 'story', Icons.add_circle_outline, l3('أضف إلى قصتي', 'Add to my story', 'Ajouter à ma story')),
            ]),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }

  Widget act(IconData icon, String label, VoidCallback? tap, [Color color = Colors.white]) => Column(children: [
        IconButton(
            icon: Icon(icon, color: color.withOpacity(0.9), size: 28, shadows: const [Shadow(blurRadius: 8)]),
            onPressed: tap),
        if (label != '') Text(label, style: const TextStyle(color: Colors.white, shadows: [Shadow(blurRadius: 8)])),
      ]);

  @override
  Widget build(BuildContext context) {
    final list = reels;
    final r = list == null || list.isEmpty ? null : list[index];
    final liked = r != null && (r['reel_likes'] as List).any((l) => l['user_id'] == me);
    return Theme(
     data: theme(Brightness.dark),
     child: CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => move(-1),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => move(1),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(children: [
            if (list == null)
              const Center(child: CircularProgressIndicator())
            else if (list.isEmpty)
              Center(child: Text(tr('لا توجد ريلز')))
            else
              PageView(
                controller: pages,
                scrollDirection: Axis.vertical,
                allowImplicitScrolling: true, // يحمّل المقطع التالي مسبقاً
                onPageChanged: (i) {
                  setState(() => index = i);
                  seen(i);
                },
                children: [
                  for (var i = 0; i < list.length; i++)
                    Player(list[i]['url'], active: i == index, key: ValueKey(list[i]['id']))
                ],
              ),
            if (widget.open == null)
              PositionedDirectional(
                top: MediaQuery.of(context).padding.top + 8,
                end: 12,
                child: IconButton.filledTonal(
                    icon: const Icon(Icons.search), onPressed: () => go(context, const ReelSearch())),
              ),
            if (r != null)
              Positioned(
                left: 80,
                right: 14,
                bottom: 28,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  InkWell(
                    onTap: () => go(context, ViewProfile(r['author'])),
                    child: Text('@${r['profiles']['username'] ?? r['profiles']['name']}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16, shadows: [Shadow(blurRadius: 8)])),
                  ),
                  if (r['title'] != '')
                    Text(r['title'], maxLines: 3, style: const TextStyle(shadows: [Shadow(blurRadius: 8)])),
                  Text('👁 ${r['views_count'] ?? 0}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  if (r['status'] != 'ok') Text(r['status'] == 'pending' ? tr('قيد المراجعة') : tr('مرفوض')),
                ]),
              ),
            Positioned(
              left: 10,
              bottom: 28,
              child: Column(children: [
                if (Platform.isWindows) ...[
                  act(Icons.keyboard_arrow_up, '', () => move(-1)),
                  act(Icons.keyboard_arrow_down, '', () => move(1)),
                ],
                if (r != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: InkWell(
                      onTap: () => go(context, ViewProfile(r['author'])),
                      child: Container(
                        padding: const EdgeInsets.all(2),
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: Avatar(r['profiles']),
                      ),
                    ),
                  ),
                if (r != null) ...[
                  Busy(
                      key: ValueKey('like-${r['id']}'),
                      action: () => run(() async => liked
                          ? await db.from('reel_likes').delete().eq('reel_id', r['id']).eq('user_id', me)
                          : await db.from('reel_likes').insert({'reel_id': r['id']})),
                      builder: (tap, busy) => act(liked ? Icons.favorite : Icons.favorite_border,
                          '${(r['reel_likes'] as List).length}', tap, liked ? Colors.red : Colors.white)),
                  act(Icons.mode_comment, '${(r['reel_comments'] as List).length}', () async {
                    await showModalBottomSheet(
                        context: context, isScrollControlled: true, builder: (_) => ReelComments(r['id'], admin));
                    load();
                  }),
                  act(Icons.share, '', () => share(r)),
                  if (admin && r['status'] != 'ok')
                    act(Icons.check_circle, '', () => run(() => db.rpc('review_reel', params: {'reel': r['id']})),
                        Colors.green),
                  if (admin || r['author'] == me)
                    Busy(
                        key: ValueKey('del-${r['id']}'),
                        action: () async {
                          final name = r['title'] == '' ? tr('هذا المقطع') : tr('المقطع «{0}»', [r['title']]);
                          if (!await confirmDelete(context, tr('سيُحذف {0} من الريلز مع تعليقاته وإعجاباته.', [name]))) return;
                          await run(() => db.from('reels').delete().eq('id', r['id']));
                        },
                        builder: (tap, busy) => act(Icons.delete, '', tap)),
                ],
                if (widget.open == null) ...[
                  act(Icons.history, '', () => go(context, const History())),
                  busy ? const CircularProgressIndicator() : act(Icons.video_call, '', () => upload(), mint),
                ],
              ]),
            ),
            if (widget.open != null)
              const Positioned(top: 8, right: 8, child: SafeArea(child: BackButton(color: Colors.white))),
          ]),
        ),
      ),
    ));
  }
}

class Player extends StatefulWidget {
  final String url;
  final bool active; // المقطع الظاهر فقط يُشغَّل
  const Player(this.url, {this.active = true, super.key});
  @override
  State<Player> createState() => _PlayerState();
}

class _PlayerState extends State<Player> {
  late final VideoPlayerController video = VideoPlayerController.networkUrl(Uri.parse(widget.url));

  @override
  void initState() {
    super.initState();
    video.initialize().then((_) {
      if (!mounted) return;
      video.setLooping(true);
      if (widget.active && (ModalRoute.of(context)?.isCurrent ?? true)) video.play();
      setState(() {});
    });
  }

  @override
  void didUpdateWidget(Player old) {
    super.didUpdateWidget(old);
    if (widget.active == old.active) return;
    if (widget.active) {
      video.play();
    } else {
      video.pause();
      video.seekTo(Duration.zero);
    }
  }

  @override
  void dispose() {
    video.dispose();
    super.dispose();
  }

  // يوقف المقطع عند فتح صفحة فوقه
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) video.pause();
  }

  void toggle() => video.value.isPlaying ? video.pause() : video.play();
  void skip(int s) => video.seekTo(video.value.position + Duration(seconds: s));

  @override
  Widget build(BuildContext context) {
    if (!video.value.isInitialized) return const Center(child: CircularProgressIndicator());
    return LayoutBuilder(builder: (context, box) {
      final ratio = video.value.aspectRatio;
      // على الشاشة الطولية يملأ المقطع الطولي الشاشة كلها
      final fill = ratio < 1 && box.maxWidth / box.maxHeight < 0.8;
      return Stack(fit: StackFit.expand, children: [
        GestureDetector(
          onTap: toggle,
          child: ClipRect(
            child: FittedBox(
              fit: fill ? BoxFit.cover : BoxFit.contain,
              child: SizedBox(width: ratio * 1000, height: 1000, child: VideoPlayer(video)),
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: video,
          builder: (_, v, __) => v.isPlaying
              ? const SizedBox()
              : const IgnorePointer(child: Center(child: Icon(Icons.play_arrow, size: 90, color: Colors.white54))),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: VideoProgressIndicator(video,
              allowScrubbing: true,
              padding: const EdgeInsets.only(top: 14),
              colors: const VideoProgressColors(playedColor: Colors.white)),
        ),
      ]);
    });
  }
}

class History extends StatelessWidget {
  const History({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('سجل المشاهدة'))),
        body: FutureBuilder(
          future: db.from('reel_views').select('seen_at, reels(url,title)').order('seen_at').limit(50),
          builder: (_, s) => !s.hasData
              ? Center(child: s.hasError ? Text('${s.error}') : const CircularProgressIndicator())
              : ListView(children: [
                  for (final v in s.data!)
                    if (v['reels'] != null)
                      ListTile(
                        leading: const Icon(Icons.play_circle),
                        title: Text(v['reels']['title'] == '' ? tr('مقطع') : v['reels']['title']),
                        subtitle: Text(when(DateTime.parse(v['seen_at']).toLocal())),
                        onTap: () => go(context, Watch(open: v['reels']['url'])),
                      ),
                ]),
        ),
      );
}

// الرسائل المؤجلة
Future<void> writeLetter(BuildContext context, String to) async {
  final body = await ask(context, tr('رسالتك المؤجلة'), '');
  if (body == null || body.isEmpty || !context.mounted) return;
  final now = DateTime.now();
  final day = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 1825)));
  if (day == null) return;
  try {
    await db.from('letters').insert({'receiver': to, 'body': body, 'open_at': day.toUtc().toIso8601String()});
    if (context.mounted) toast(context, tr('ستُفتح في {0}', [when(day)]));
  } catch (e) {
    if (context.mounted) toast(context, '${e}');
  }
}

class Letters extends StatelessWidget {
  const Letters({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('الرسائل المؤجلة'))),
        body: FutureBuilder(
          future: db.rpc('my_letters'),
          builder: (_, s) => !s.hasData
              ? Center(child: s.hasError ? Text('${s.error}') : const CircularProgressIndicator())
              : ListView(children: [
                  for (final l in s.data as List)
                    ListTile(
                      leading: Icon(l['body'] == null ? Icons.lock_clock : Icons.drafts),
                      title: Text('${l['mine'] ? tr('إلى') : tr('من')} ${l['who']}'),
                      subtitle: Text(
                          tr('{0}\nتُفتح: {1}', [l['body'] ?? tr('مقفلة'), when(DateTime.parse(l['open_at']).toLocal())])),
                    ),
                ]),
        ),
      );
}

// شاشة الحظر: طعن واحد فقط
class Door extends StatefulWidget {
  const Door({super.key});
  @override
  State<Door> createState() => _DoorState();
}

class _DoorState extends State<Door> {
  late Future<Map<String, dynamic>> mine = load();
  final text = TextEditingController();

  Future<Map<String, dynamic>> load() async {
    try {
      await db.rpc('lift_ban');
    } catch (_) {}
    final p = await db.from('profiles').select().eq('id', me).single();
    if (p['banned'] == true) p['appeal'] = await db.from('appeals').select().eq('user_id', me).maybeSingle();
    return p;
  }

  void reload() => setState(() {
        mine = load();
      });

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: mine,
        builder: (context, s) {
          final p = s.data;
          if (p != null && p['banned'] != true) return const Shell();
          if (p == null && !s.hasError) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final until = p?['banned_until'];
          return Scaffold(
            body: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  const Icon(Icons.block, size: 72, color: Colors.red),
                  Text(p == null ? tr('تعذر الاتصال') : tr('تم حظر حسابك'),
                      style: Theme.of(context).textTheme.headlineSmall),
                  if (p != null)
                    Text(until == null ? tr('المدة: إلى الأبد') : tr('ينتهي: {0}', [when(DateTime.parse(until).toLocal())])),
                  const SizedBox(height: 24),
                  if (p != null && p['appeal'] == null) ...[
                    Text(tr('لك طعن واحد فقط')),
                    TextField(controller: text, maxLength: 500, maxLines: 3),
                    Busy(
                        action: () async {
                          if (text.text.trim().isEmpty) return;
                          try {
                            await db.from('appeals').insert({'body': text.text.trim()});
                            reload();
                          } catch (_) {
                            if (context.mounted) toast(context, tr('تعذر تقديم الطعن، حاول مجدداً'));
                          }
                        },
                        builder: (tap, busy) =>
                            FilledButton(onPressed: tap, child: busy ? spinner : Text(tr('تقديم طعن')))),
                  ],
                  if (p?['appeal'] != null)
                    Text(p!['appeal']['rejected'] == true ? tr('رُفض طعنك') : tr('طعنك قيد المراجعة')),
                  OutlinedButton(onPressed: reload, child: Text(tr('تحديث'))),
                  TextButton(onPressed: () => db.auth.signOut(), child: Text(tr('الدخول بحساب آخر'))),
                ]),
              ),
            ),
          );
        },
      );
}

class Pleas extends StatefulWidget {
  const Pleas({super.key});
  @override
  State<Pleas> createState() => _PleasState();
}

class _PleasState extends State<Pleas> {
  late Future<List<Map<String, dynamic>>> list = load();

  Future<List<Map<String, dynamic>>> load() =>
      db.from('appeals').select('*, profiles(*)').eq('rejected', false).order('created_at');

  Future<void> run(Future<dynamic> Function() action) async {
    try {
      await action();
      if (mounted) {
        setState(() {
          list = load();
        });
      }
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('الطعون'))),
        body: FutureBuilder(
          future: list,
          builder: (_, s) => !s.hasData
              ? Center(child: s.hasError ? Text('${s.error}') : const CircularProgressIndicator())
              : ListView(children: [
                  for (final a in s.data!)
                    ListTile(
                      leading: Avatar(a['profiles']),
                      title: nameOf(a['profiles']),
                      subtitle: Text(a['body']),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                            icon: const Icon(Icons.lock_open, color: Colors.green),
                            onPressed: () =>
                                run(() => db.rpc('set_ban_for', params: {'target': a['user_id'], 'days': 0}))),
                        IconButton(
                            icon: const Icon(Icons.close, color: Colors.red),
                            onPressed: () => run(() =>
                                db.from('appeals').update({'rejected': true}).eq('user_id', a['user_id']))),
                      ]),
                    ),
                ]),
        ),
      );
}

class ReelSearch extends StatefulWidget {
  const ReelSearch({super.key});
  @override
  State<ReelSearch> createState() => _ReelSearchState();
}

class _ReelSearchState extends State<ReelSearch> {
  String q = '';
  List<int>? ai; // نتائج البحث الذكي بالترتيب
  bool busy = false;

  Future<void> askAi() async {
    if (q.isEmpty || busy) return;
    final asked = q;
    setState(() => busy = true);
    try {
      final r = await db.functions.invoke('find', body: {'q': asked});
      final ids = [for (final x in r.data['ids'] as List) (x as num).toInt()];
      if (mounted && asked == q) setState(() => ai = ids);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('تعذر البحث الذكي'))));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  late final all = db
      .from('reels')
      .select('id, url, title, profiles!reels_author_fkey(name, username)')
      .eq('status', 'ok')
      .order('created_at')
      .limit(200);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: TextField(
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
              hintText: tr('صف المقطع الذي تبحث عنه'),
              suffixIcon: busy
                  ? const Padding(padding: EdgeInsets.all(12), child: spinner)
                  : IconButton(icon: const Icon(Icons.auto_awesome), onPressed: askAi)),
          onChanged: (v) => setState(() {
            q = v.trim().toLowerCase();
            ai = null;
          }),
          onSubmitted: (_) => askAi(),
        )),
        body: FutureBuilder(
          future: all,
          builder: (_, s) {
            if (!s.hasData) {
              return Center(child: s.hasError ? Text('${s.error}') : const CircularProgressIndicator());
            }
            final found = ai != null
                ? [for (final id in ai!) ...s.data!.where((r) => r['id'] == id)]
                : s.data!
                    .where((r) => '${r['title']} ${r['profiles']['name']} ${r['profiles']['username']}'
                        .toLowerCase()
                        .contains(q))
                    .toList();
            if (found.isEmpty) return Center(child: Text(tr('لا توجد نتائج')));
            return GridView.count(crossAxisCount: 3, childAspectRatio: 0.6, mainAxisSpacing: 2, crossAxisSpacing: 2, children: [
              for (final r in found)
                InkWell(
                  onTap: () => go(context, Watch(open: r['url'])),
                  child: Stack(fit: StackFit.expand, children: [
                    ReelThumb(r['url']),
                    Positioned(
                      bottom: 4,
                      left: 4,
                      right: 4,
                      child: Text(r['title'] == '' ? '@${r['profiles']['username']}' : r['title'],
                          maxLines: 2,
                          style: const TextStyle(color: Colors.white, shadows: [Shadow(blurRadius: 6)])),
                    ),
                  ]),
                ),
            ]);
          },
        ),
      );
}

// شراء التوثيق: المستخدم يحوّل المبلغ ويرسل رقم العملية، والمالك يتأكد ويوافق
class BuyBadge extends StatefulWidget {
  const BuyBadge({super.key});
  @override
  State<BuyBadge> createState() => _BuyBadgeState();
}

class _BuyBadgeState extends State<BuyBadge> {
  Map<String, dynamic>? info;
  List<Map<String, dynamic>> orders = [];
  bool owner = false, agreed = false;
  DateTime? until;
  String kind = 'blue';
  final ref = TextEditingController();

  @override
  void initState() {
    super.initState();
    run(() async {});
  }

  Future<void> run(Future<dynamic> Function() action) async {
    try {
      await action();
      final mine = await db.from('profiles').select('is_owner, badge_until').eq('id', me).single();
      final i = await db.from('payment_info').select().single();
      final o = await db.from('badge_orders').select('*, profiles(name, username)').order('created_at').limit(50);
      if (mounted) {
        setState(() {
          owner = mine['is_owner'] == true;
          until = DateTime.tryParse('${mine['badge_until']}')?.toLocal();
          info = i;
          orders = o;
        });
      }
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  Future<void> edit(String key, String title) async {
    final v = await ask(context, title, '${info![key]}');
    if (v == null || v.isEmpty) return;
    await run(() => db.from('payment_info').update({key: key == 'wallet' ? v : int.parse(v)}).eq('id', 1));
  }

  String state(String s) => s == 'ok' ? tr('تم التفعيل ✅') : s == 'no' ? tr('مرفوض') : tr('قيد التحقق');

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('شراء التوثيق'))),
        body: info == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: [
                if (until != null && until!.isAfter(DateTime.now()))
                  Text(tr('توثيقك سارٍ حتى: {0}', [when(until!)]), style: const TextStyle(fontWeight: FontWeight.bold)),
                Text(tr('لا تجديد تلقائي ولا خصم متكرر، فلا يوجد ما تلغيه.')),
                TextButton(onPressed: () => go(context, const Terms()), child: Text(tr('الشروط وسياسة الاسترجاع'))),
                CheckboxListTile(
                    value: agreed,
                    onChanged: (v) => setState(() => agreed = v == true),
                    title: Text(tr('قرأت الشروط وأوافق عليها'))),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'blue', label: Text(tr('أزرق {0}\$', [info!['blue_price']]))),
                    ButtonSegment(value: 'pink', label: Text(tr('وردي {0}\$', [info!['pink_price']]))),
                  ],
                  selected: {kind},
                  onSelectionChanged: (v) => setState(() => kind = v.first),
                ),
                const SizedBox(height: 16),
                Text(tr('1. حوّل المبلغ إلى:')),
                Row(children: [
                  Expanded(child: SelectableText(info!['wallet'], textDirection: TextDirection.ltr)),
                  IconButton(
                      icon: const Icon(Icons.copy),
                      onPressed: () => Clipboard.setData(ClipboardData(text: info!['wallet']))),
                ]),
                Text(tr('2. اكتب رقم العملية من الوصل:')),
                TextField(controller: ref, maxLength: 60),
                Busy(
                    action: () => run(() async {
                          if (!agreed) throw tr('وافق على الشروط أولاً');
                          await db.from('badge_orders').insert({'kind': kind, 'ref': ref.text.trim()});
                          ref.clear();
                        }),
                    builder: (tap, busy) =>
                        FilledButton(onPressed: tap, child: busy ? spinner : Text(tr('إرسال الطلب')))),
                Text(tr('يُفعَّل التوثيق لمدة 30 يوماً بعد التأكد من وصول المبلغ.')),
                if (owner) ...[
                  const Divider(),
                  TextButton(onPressed: () => edit('wallet', tr('رقم المحفظة')), child: Text(tr('تعديل المحفظة'))),
                  TextButton(onPressed: () => edit('blue_price', tr('سعر الأزرق')), child: Text(tr('سعر الأزرق'))),
                  TextButton(onPressed: () => edit('pink_price', tr('سعر الوردي')), child: Text(tr('سعر الوردي'))),
                ],
                const Divider(),
                for (final o in orders)
                  ListTile(
                    title: Text('@${o['profiles']['username']} · ${o['kind'] == 'pink' ? tr('وردي') : tr('أزرق')}'),
                    subtitle: Text('${o['ref']}\n${state(o['status'])}'),
                    trailing: owner && o['status'] == 'pending'
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                                icon: const Icon(Icons.check_circle, color: Colors.green),
                                onPressed: () =>
                                    run(() => db.rpc('review_order', params: {'order_id': o['id'], 'accept': true}))),
                            IconButton(
                                icon: const Icon(Icons.cancel, color: Colors.red),
                                onPressed: () =>
                                    run(() => db.rpc('review_order', params: {'order_id': o['id'], 'accept': false}))),
                          ])
                        : null,
                  ),
              ]),
      );
}

class Terms extends StatelessWidget {
  const Terms({super.key});
  static Map<String, String> get parts => {
    tr('الخدمة'): tr('التوثيق علامة بجانب اسمك لمدة 30 يوماً. تدفع بتحويل يدوي، ويُفعَّل بعد أن يتأكد المالك من وصول المبلغ.'),
    tr('التجديد والإلغاء'): tr('لا يوجد تجديد أو خصم تلقائي. ينتهي التوثيق في تاريخه ما لم تشترِ من جديد.'),
    tr('تغيير النوع'): tr('عند شراء نوع آخر تتحول أيامك المدفوعة المتبقية حسب فرق السعر، ثم تضاف 30 يوماً. الأيام المجانية لا تتحول.'),
    tr('الاسترجاع'): tr('يُرد المبلغ كاملاً إن رُفض طلبك أو لم يُفعَّل خلال 7 أيام من وصوله. بعد التفعيل لا استرجاع، إلا إن تعذرت الخدمة بسبب منا. للطلب راسل @xa3ir برقم العملية.'),
    tr('بياناتك بعد الانتهاء'): tr('تزول العلامة فقط. يبقى حسابك ورسائلك ومنشوراتك، ويُحتفظ بسجل طلبات الشراء للمحاسبة. لحذف حسابك راسل @xa3ir.'),
  };
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('الشروط وسياسة الاسترجاع'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          for (final p in parts.entries) ListTile(title: Text(p.key), subtitle: Text(p.value)),
        ]),
      );
}

class Channels extends StatefulWidget {
  const Channels({super.key});
  @override
  State<Channels> createState() => _ChannelsState();
}

class _ChannelsState extends State<Channels> {
  List<Map<String, dynamic>> list = [];
  Set<String> joined = {};
  String q = '';

  @override
  void initState() {
    super.initState();
    run(() async {});
  }

  Future<void> run(Future<dynamic> Function() action) async {
    try {
      await action();
      final c = await db.from('groups').select().eq('is_channel', true).order('name', ascending: true);
      final j = await db.from('members').select('group_id').eq('user_id', me);
      if (mounted) {
        setState(() {
          list = c;
          joined = {for (final x in j) x['group_id'] as String};
        });
      }
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('القنوات'))),
        floatingActionButton: FloatingActionButton.extended(
            icon: const Icon(Icons.add),
            label: Text(tr('قناة جديدة')),
            onPressed: () async {
              final name = await ask(context, tr('اسم القناة'), '');
              if (name != null && name.isNotEmpty) run(() => db.rpc('create_channel', params: {'title': name}));
            }),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: InputDecoration(hintText: tr('ابحث عن قناة'), prefixIcon: Icon(Icons.search)),
              onChanged: (v) => setState(() => q = v.toLowerCase()),
            ),
          ),
          Expanded(
            child: ListView(children: [
              for (final c in list)
                if (c['name'].toString().toLowerCase().contains(q))
                  ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.campaign)),
                    title: Text(c['name']),
                    onTap: joined.contains(c['id'])
                        ? () => go(context, Chat({...c, 'group': true, 'color': 0xFF3D5AFE}, false))
                        : null,
                    trailing: c['owner'] == me
                        ? Busy(
                            key: ValueKey('del-${c['id']}'),
                            action: () async {
                              if (!await confirmDelete(context, tr('ستُحذف قناة «{0}» مع كل رسائلها.', [c['name']]))) return;
                              await run(() => db.rpc('delete_channel', params: {'g': c['id']}));
                            },
                            builder: (tap, busy) =>
                                IconButton(icon: busy ? spinner : const Icon(Icons.delete), onPressed: tap))
                        : Busy(
                            key: ValueKey('join-${c['id']}'),
                            action: () => run(() => db.rpc('toggle_channel', params: {'g': c['id']})),
                            builder: (tap, busy) => FilledButton(
                                onPressed: tap,
                                child: busy ? spinner : Text(joined.contains(c['id']) ? tr('مغادرة') : tr('انضمام')))),
                  ),
            ]),
          ),
        ]),
      );
}

// الستوري والنوت: تظهر 24 ساعة لمن يتابعك
class Stories extends StatefulWidget {
  const Stories({super.key});
  @override
  State<Stories> createState() => _StoriesState();
}

class _StoriesState extends State<Stories> {
  List<Map<String, dynamic>> people = [], stories = [], notes = [];

  @override
  void initState() {
    super.initState();
    run(() async {});
  }

  Future<void> run(Future<dynamic> Function() action) async {
    try {
      await action();
      final s = await db.from('stories').select().order('created_at', ascending: true);
      final n = await db.from('notes').select();
      final ids = {me, for (final a in s) a['author'] as String, for (final a in n) a['author'] as String};
      final p = await db.from('profiles').select().inFilter('id', ids.toList());
      p.sort((a, b) => a['id'] == me ? -1 : b['id'] == me ? 1 : 0);
      if (mounted) {
        setState(() {
          stories = s;
          notes = n;
          people = p;
        });
      }
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  Future<void> addStory() async {
    final url = await pickAndUpload(context);
    if (url != null) await run(() => db.from('stories').insert({'image': url}));
  }

  Future<void> addNote() async {
    final body = await ask(context, tr('النوت (60 حرفاً)'), '');
    if (body == null || !mounted) return;
    final t = await Navigator.push<Map>(context, MaterialPageRoute(builder: (_) => const MusicPicker()));
    if (!mounted) return;
    var text = body.trim();
    if (text.isEmpty && t == null) return toast(context, tr('اكتب نصاً أو اختر أغنية'));
    if (text.isEmpty) text = '🎵';
    if (text.length > 60) text = text.substring(0, 60);
    var song = t == null ? '' : '${t['trackName']} - ${t['artistName']}';
    if (song.length > 60) song = song.substring(0, 60);
    await run(() => db.rpc('set_note', params: {'body': text, 'song': song, 'preview': t?['save'] ?? t?['previewUrl'] ?? ''}));
  }

  Map<String, dynamic>? noteOf(Map<String, dynamic> p) {
    for (final n in notes) {
      if (n['author'] == p['id']) return n;
    }
    return null;
  }

  Future<void> openNote(Map<String, dynamic> p, Map<String, dynamic> n) async {
    await showDialog(context: context, builder: (_) => NoteCard(p, n));
    if (mounted) await run(() async {});
  }

  Future<void> tap(Map<String, dynamic> p) async {
    final mine = p['id'] == me;
    final list = [for (final s in stories) if (s['author'] == p['id']) s];
    if (mine) {
      final a = await choose(context, {
        'story': tr('➕ إضافة ستوري'),
        'note': tr('🎵 كتابة نوت'),
        if (list.isNotEmpty) 'view': tr('👁 عرض قصتي'),
        if (noteOf(p) != null) 'open': l3('💬 عرض النوت', '💬 View note', '💬 Voir la note'),
        if (noteOf(p) != null) 'clear': l3('🗑 مسح النوت', '🗑 Delete note', '🗑 Supprimer la note'),
      });
      if (!mounted || a == null) return;
      if (a == 'story') return addStory();
      if (a == 'note') return addNote();
      if (a == 'open') return openNote(p, noteOf(p)!);
      if (a == 'clear') return run(() => db.rpc('clear_note'));
    }
    if (list.isEmpty) {
      final n = noteOf(p);
      if (!mine && n != null) return openNote(p, n);
      return go(context, ViewProfile(p['id']));
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => StoryView(p, list)));
    await run(() async {});
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 128,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final p in people)
            InkWell(
              onTap: () => tap(p),
              child: SizedBox(
                width: 90,
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  for (final n in notes)
                    if (n['author'] == p['id'])
                      InkWell(
                        onTap: () => openNote(p, n),
                        child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(10)),
                        child: Text('${n['body']}${n['song'] == '' ? '' : '\n🎵 ${n['song']}'}',
                            maxLines: 3,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10)),
                      ),
                      ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: stories.any((s) => s['author'] == p['id']) ? brand : null),
                    child: Avatar(p),
                  ),
                  Text(p['id'] == me ? tr('أنت') : p['name'], maxLines: 1, overflow: TextOverflow.ellipsis),
                ]),
              ),
            ),
        ]),
      );
}

// بطاقة النوت: الأغنية وصاحبها والرد برسالة
class NoteCard extends StatefulWidget {
  final Map<String, dynamic> person, note;
  const NoteCard(this.person, this.note, {super.key});
  @override
  State<NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends State<NoteCard> {
  final player = AudioPlayer();
  final input = TextEditingController();
  bool playing = false;

  String get url => widget.note['preview'] ?? '';
  String get song => widget.note['song'] ?? '';
  bool get canPlay => url != '' || song != '';
  bool get mine => widget.person['id'] == me;

  @override
  void initState() {
    super.initState();
    player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => playing = false);
    });
    if (canPlay) toggle();
  }

  @override
  void dispose() {
    player.dispose();
    input.dispose();
    super.dispose();
  }

  Future<void> toggle() async {
    try {
      if (playing) {
        setState(() => playing = false);
        await player.stop();
        return;
      }
      playing = true;
      final fresh = url == '' ? await findPreview(song) : await freshPreview(url);
      if (!mounted || !playing) return;
      await player.play(UrlSource(fresh));
      if (mounted) setState(() {});
    } catch (_) {
      if (!mounted) return;
      setState(() => playing = false);
      toast(context, tr('تعذر تشغيل المعاينة'));
    }
  }

  Future<void> reply() async {
    final text = input.text.trim();
    if (text.isEmpty) return;
    try {
      await db.from('messages').insert(
          {'receiver': widget.person['id'], 'body': tr('↩ رد على النوت «{0}»: {1}', [widget.note['body'], text])});
      if (!mounted) return;
      toast(context, tr('أُرسلت الرسالة'));
      Navigator.pop(context);
    } catch (_) {
      if (mounted) toast(context, tr('لم تُرسل الرسالة، حاول مجدداً'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (song != '')
            TextButton.icon(
                onPressed: toggle,
                icon: Icon(playing ? Icons.stop_circle : Icons.play_circle),
                label: Flexible(child: Text(song, textAlign: TextAlign.center))),
          Text(widget.note['body'], textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 12),
          InkWell(
              onTap: () {
                Navigator.pop(context);
                go(context, ViewProfile(widget.person['id']));
              },
              child: Column(children: [
                Transform.scale(scale: 1.6, child: Padding(padding: const EdgeInsets.all(12), child: Avatar(widget.person))),
                const SizedBox(height: 8),
                Text(widget.person['name'], style: const TextStyle(fontWeight: FontWeight.bold)),
              ])),
          const SizedBox(height: 12),
          LikeButton('note', noteKey(widget.note), widget.person['id']),
          if (mine)
            TextButton.icon(
              icon: const Icon(Icons.delete, color: Colors.red),
              label: Text(l3('مسح النوت', 'Delete note', 'Supprimer la note')),
              onPressed: () async {
                try {
                  await db.rpc('clear_note');
                  if (context.mounted) Navigator.pop(context);
                } catch (e) {
                  if (context.mounted) toast(context, '$e');
                }
              },
            ),
          if (!mine)
            Busy(
              action: reply,
              builder: (tap, busy) => TextField(
                    controller: input,
                    maxLength: 500,
                    onSubmitted: (_) => tap?.call(),
                    decoration: InputDecoration(
                        counterText: '',
                        hintText: tr('إرسال رسالة'),
                        suffixIcon: IconButton(icon: busy ? spinner : const Icon(Icons.send), onPressed: tap)),
                  )),
        ]),
      ),
    );
  }
}

class StoryView extends StatefulWidget {
  final Map<String, dynamic> p;
  final List<Map<String, dynamic>> list;
  const StoryView(this.p, this.list, {super.key});
  @override
  State<StoryView> createState() => _StoryViewState();
}

class _StoryViewState extends State<StoryView> {
  int i = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(title: Text('${widget.p['name']}  ${i + 1}/${widget.list.length}'), actions: [
          if (widget.p['id'] == me)
            Busy(
                action: () async {
                  final id = widget.list[i]['id'];
                  if (!await confirmDelete(context, tr('ستُحذف هذه القصة المعروضة الآن.'))) return;
                  try {
                    await db.from('stories').delete().eq('id', id);
                    if (context.mounted) Navigator.pop(context);
                  } catch (_) {
                    if (context.mounted) toast(context, tr('تعذر الحذف'));
                  }
                },
                builder: (tap, busy) => IconButton(icon: busy ? spinner : const Icon(Icons.delete), onPressed: tap)),
        ]),
        body: GestureDetector(
          onTap: () => i + 1 < widget.list.length ? setState(() => i++) : Navigator.pop(context),
          child: SizedBox.expand(
              child: widget.list[i]['video'] != null
                  // IgnorePointer حتى تنقلك اللمسة إلى القصة التالية
                  ? IgnorePointer(child: Player(widget.list[i]['video'], key: ValueKey(widget.list[i]['id'])))
                  : Image.network(widget.list[i]['image'], fit: BoxFit.contain)),
        ),
        bottomNavigationBar: SafeArea(
          child: LikeButton('story', '${widget.list[i]['id']}', widget.p['id'],
              key: ValueKey('like-${widget.list[i]['id']}')),
        ),
      );
}

// البحث عن أغنية مع معاينة 30 ثانية من فهرس iTunes
Future<String> freshPreview(String url) async {
  if (!url.startsWith('https://api.deezer.com/')) return url;
  final r = await http.get(Uri.parse(url));
  return jsonDecode(utf8.decode(r.bodyBytes))['preview'] as String;
}

// نوت بلا رابط صوت: نبحث عن الأغنية باسمها ونأخذ أول نتيجة
Future<String> findPreview(String song) async {
  final term = song.replaceAll(' - ', ' ');
  try {
    final r = await http.get(Uri.https('api.deezer.com', '/search', {'q': term, 'limit': '5'}));
    for (final t in jsonDecode(utf8.decode(r.bodyBytes))['data'] as List) {
      if ((t['preview'] ?? '') != '') return t['preview'] as String;
    }
  } catch (_) {
    // نجرب iTunes
  }
  final r = await http.get(Uri.https('itunes.apple.com', '/search', {'term': term, 'media': 'music', 'limit': '5'}));
  for (final t in jsonDecode(utf8.decode(r.bodyBytes))['results'] as List) {
    if ((t['previewUrl'] ?? '') != '') return t['previewUrl'] as String;
  }
  throw Exception('not found');
}

class MusicPicker extends StatefulWidget {
  const MusicPicker({super.key});
  @override
  State<MusicPicker> createState() => _MusicPickerState();
}

class _MusicPickerState extends State<MusicPicker> {
  final player = AudioPlayer();
  List tracks = [];
  String? playing;
  Map<String, Map> saved = {}; // الأغاني المحفوظة، مفتاحها رابط الأغنية
  bool showSaved = false;

  @override
  void initState() {
    super.initState();
    search('top hits');
    loadSaved();
  }

  String keyOf(Map t) => (t['save'] ?? t['previewUrl']) as String;

  String cut(dynamic v) {
    final x = '${v ?? ''}';
    return x.length > 200 ? x.substring(0, 200) : x;
  }

  Future<void> loadSaved() async {
    try {
      final rows = await db.from('saved_songs').select().order('at', ascending: false);
      if (!mounted) return;
      setState(() => saved = {
            for (final r in rows)
              r['url'] as String: {
                'trackName': r['title'],
                'artistName': r['artist'],
                'artworkUrl60': r['art'],
                'previewUrl': r['url'],
              }
          });
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  Future<void> toggleSaved(Map t) async {
    final url = keyOf(t);
    try {
      if (saved.containsKey(url)) {
        await db.from('saved_songs').delete().eq('url', url);
      } else {
        await db.from('saved_songs').insert({
          'url': url,
          'title': cut(t['trackName']),
          'artist': cut(t['artistName']),
          'art': t['artworkUrl60'] ?? '',
        });
      }
      await loadSaved();
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  Future<void> preview(String url) async {
    try {
      if (playing == url) {
        await player.stop();
        setState(() => playing = null);
        return;
      }
      setState(() => playing = url);
      await player.play(UrlSource(await freshPreview(url)));
    } catch (_) {
      if (mounted) toast(context, tr('تعذر تشغيل المعاينة'));
    }
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  // بحث Deezer المجاني، بنفس شكل نتائج iTunes
  Future<List> deezer(String term) async {
    try {
      final r = await http.get(Uri.https('api.deezer.com', '/search', {'q': term, 'limit': '50'}));
      return [
        for (final t in jsonDecode(utf8.decode(r.bodyBytes))['data'] as List)
          {
            'trackName': t['title'],
            'artistName': t['artist']['name'],
            'artworkUrl60': t['album']['cover_small'],
            'previewUrl': t['preview'],
            'save': 'https://api.deezer.com/track/${t['id']}',
          }
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> search(String term) async {
    if (term.trim().isEmpty) return;
    try {
      // نبحث في عدة متاجر معاً لتظهر الأغاني العربية أيضاً
      final apple = Future.wait(['us', 'sa', 'eg'].map((country) async {
        try {
          final r = await http.get(Uri.https('itunes.apple.com', '/search',
              {'term': term, 'country': country, 'media': 'music', 'entity': 'song', 'limit': '40'}));
          return jsonDecode(utf8.decode(r.bodyBytes))['results'] as List;
        } catch (_) {
          return [];
        }
      }));
      final lists = [...await apple, await deezer(term)];
      // دمج النتائج بالتناوب دون تكرار
      final seen = <String>{};
      final found = [];
      for (var i = 0; i < 50; i++) {
        for (final l in lists) {
          if (i < l.length &&
              (l[i]['previewUrl'] ?? '') != '' &&
              seen.add('${l[i]['trackName']}|${l[i]['artistName']}'.toLowerCase())) found.add(l[i]);
        }
      }
      if (mounted) {
        setState(() {
          tracks = found;
          showSaved = false;
        });
      }
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: TextField(
                textInputAction: TextInputAction.search,
                onSubmitted: search,
                decoration: InputDecoration(hintText: tr('بحث في الموسيقى'))),
            actions: [
              IconButton(
                  tooltip: tr('الأغاني المحفوظة'),
                  icon: Icon(showSaved ? Icons.bookmarks : Icons.bookmarks_outlined),
                  onPressed: () => setState(() => showSaved = !showSaved)),
            ]),
        body: ListView(children: [
          if (showSaved && saved.isEmpty)
            Padding(padding: EdgeInsets.all(24), child: Text(tr('لا توجد أغانٍ محفوظة'), textAlign: TextAlign.center)),
          for (final t in showSaved ? saved.values.toList() : tracks)
            ListTile(
              leading: Image.network(t['artworkUrl60'] ?? '', width: 48, errorBuilder: (_, __, ___) => const Icon(Icons.music_note)),
              title: Text('${t['trackName']}', maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${t['artistName']}', maxLines: 1),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                    icon: Icon(saved.containsKey(keyOf(t)) ? Icons.bookmark : Icons.bookmark_border),
                    onPressed: () => toggleSaved(t as Map)),
                IconButton(
                    icon: Icon(playing == t['previewUrl'] ? Icons.stop_circle : Icons.play_circle),
                    onPressed: () => preview(t['previewUrl'] as String)),
              ]),
              onTap: () => Navigator.pop(context, t as Map),
            ),
        ]),
      );
}

// سيرفرات مثل Discord: قنوات ورتب وأعضاء
class Servers extends StatefulWidget {
  const Servers({super.key});
  @override
  State<Servers> createState() => _ServersState();
}

class _ServersState extends State<Servers> {
  List<Map<String, dynamic>> list = [];
  Map<String, String> mine = {};

  @override
  void initState() {
    super.initState();
    run(() async {});
  }

  Future<void> run(Future<dynamic> Function() action) async {
    try {
      await action();
      final s = await db.from('servers').select().order('name', ascending: true);
      final j = await db.from('server_members').select('server_id, role').eq('user_id', me);
      if (mounted) {
        setState(() {
          list = s;
          mine = {for (final x in j) x['server_id'] as String: x['role'] as String};
        });
      }
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(
            heroTag: 'server',
            icon: const Icon(Icons.add),
            label: Text(tr('سيرفر')),
            onPressed: () async {
              final name = await ask(context, tr('اسم السيرفر'), '');
              if (name != null && name.isNotEmpty) run(() => db.rpc('create_server', params: {'title': name}));
            }),
        body: ListView(children: [
          for (final s in list)
            ListTile(
              leading: CircleAvatar(backgroundColor: violet, child: Text(s['name'].toString().characters.first)),
              title: Text(s['name']),
              onTap: mine[s['id']] == null
                  ? null
                  : () async {
                      await Navigator.push(
                          context, MaterialPageRoute(builder: (_) => ServerPage(s, mine[s['id']]!)));
                      run(() async {});
                    },
              trailing: mine[s['id']] == 'owner'
                  ? const Text('👑')
                  : Busy(
                      key: ValueKey('join-${s['id']}'),
                      action: () => run(() => db.rpc('join_server', params: {'s': s['id']})),
                      builder: (tap, busy) => FilledButton(
                          onPressed: tap,
                          child: busy ? spinner : Text(mine[s['id']] == null ? tr('انضمام') : tr('مغادرة')))),
            ),
        ]),
      );
}

class ServerPage extends StatefulWidget {
  final Map<String, dynamic> server;
  final String role;
  const ServerPage(this.server, this.role, {super.key});
  @override
  State<ServerPage> createState() => _ServerPageState();
}

class _ServerPageState extends State<ServerPage> {
  List<Map<String, dynamic>> channels = [], members = [];
  bool get staff => widget.role != 'member';

  @override
  void initState() {
    super.initState();
    run(() async {});
  }

  Future<void> run(Future<dynamic> Function() action) async {
    try {
      await action();
      final c = await db.from('groups').select().eq('server_id', widget.server['id']).order('name', ascending: true);
      final u = await db.from('server_members').select('role, title, profiles(*)').eq('server_id', widget.server['id']);
      if (mounted) {
        setState(() {
          channels = c;
          members = u;
        });
      }
    } catch (e) {
      if (mounted) toast(context, '${e}');
    }
  }

  Future<void> manage(Map<String, dynamic> u) async {
    final p = u['profiles'];
    if (!staff || p['id'] == me || u['role'] == 'owner') return go(context, ViewProfile(p['id']));
    final a = await choose(context, {
      'view': tr('عرض البروفايل'),
      if (widget.role == 'owner') 'role': u['role'] == 'admin' ? tr('سحب رتبة المشرف') : tr('ترقية إلى مشرف'),
      'title': tr('رتبة مخصصة'),
      'kick': tr('طرد من السيرفر'),
    });
    if (!mounted || a == null) return;
    if (a == 'view') return go(context, ViewProfile(p['id']));
    final args = {'s': widget.server['id'], 'u': p['id']};
    if (a == 'title') {
      final name = await ask(context, tr('اسم الرتبة (فارغ للحذف)'), u['title'] ?? '');
      if (name != null) run(() => db.rpc('set_title', params: {...args, 't': name}));
      return;
    }
    await run(() => a == 'kick'
        ? db.rpc('kick_member', params: args)
        : db.rpc('set_role', params: {...args, 'r': u['role'] == 'admin' ? 'member' : 'admin'}));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.server['name']), actions: [
          if (widget.role == 'owner')
            Busy(
                action: () async {
                  if (!await confirmDelete(
                      context, tr('سيُحذف سيرفر «{0}» نهائياً مع قنواته ورسائلها وعضوياته.', [widget.server['name']]))) return;
                  try {
                    await db.from('servers').delete().eq('id', widget.server['id']);
                    if (context.mounted) Navigator.pop(context);
                  } catch (_) {
                    if (context.mounted) toast(context, tr('تعذر حذف السيرفر'));
                  }
                },
                builder: (tap, busy) =>
                    IconButton(icon: busy ? spinner : const Icon(Icons.delete_forever), onPressed: tap)),
        ]),
        body: ListView(children: [
          ListTile(
            title: Text(tr('القنوات')),
            trailing: staff
                ? IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () async {
                      final name = await ask(context, tr('اسم القناة'), '');
                      if (name != null && name.isNotEmpty) {
                        run(() => db.rpc('add_channel', params: {'s': widget.server['id'], 'title': name}));
                      }
                    })
                : null,
          ),
          for (final c in channels)
            ListTile(
              leading: const Icon(Icons.tag),
              title: Text(c['name']),
              onTap: () => go(context, Chat({...c, 'group': true, 'color': 0xFF3D5AFE}, false)),
              trailing: staff
                  ? Busy(
                      key: ValueKey('del-${c['id']}'),
                      action: () async {
                        if (!await confirmDelete(context, tr('ستُحذف قناة «{0}» مع كل رسائلها.', [c['name']]))) return;
                        await run(() => db.rpc('delete_channel', params: {'g': c['id']}));
                      },
                      builder: (tap, busy) =>
                          IconButton(icon: busy ? spinner : const Icon(Icons.delete), onPressed: tap))
                  : null,
            ),
          const Divider(),
          ListTile(title: Text(tr('الأعضاء ({0})', [members.length]))),
          for (final u in members)
            ListTile(
              leading: Avatar(u['profiles']),
              title: nameOf(u['profiles']),
              subtitle: Text((u['role'] == 'owner' ? tr('👑 المالك') : u['role'] == 'admin' ? tr('🛡 مشرف') : tr('عضو')) +
                  (u['title'] == null || u['title'] == '' ? '' : ' · ${u['title']}')),
              onTap: () => manage(u),
            ),
        ]),
      );
}
