import 'dart:async';
import 'package:flutter/material.dart';
import 'main.dart';
import 'sound.dart';

/// نصوص اللعبة: [الإنجليزية، الفرنسية]
const _words = <String, List<String>>{
  'انتهى الوقت!': ['Time is up!', 'Temps écoulé !'],
  'لعبة الأسئلة': ['Quiz game', 'Jeu de questions'],
  'أنمي': ['Anime', 'Anime'],
  'مسلسلات': ['TV series', 'Séries'],
  'أفلام': ['Movies', 'Films'],
  'كرة القدم': ['Football', 'Football'],
  'ألعاب الفيديو': ['Video games', 'Jeux vidéo'],
  'علوم': ['Science', 'Sciences'],
  'تاريخ': ['History', 'Histoire'],
  'جغرافيا': ['Geography', 'Géographie'],
  'سهل': ['Easy', 'Facile'],
  'متوسط': ['Medium', 'Moyen'],
  'صعب': ['Hard', 'Difficile'],
  'الصعوبة': ['Difficulty', 'Difficulté'],
  'الموضوع': ['Topic', 'Sujet'],
  'السؤال': ['Question', 'Question'],
  'السؤال التالي': ['Next question', 'Question suivante'],
  'إنهاء الجولة': ['End round', 'Terminer la partie'],
  'أنت': ['You', 'Vous'],
  'في انتظار موافقة الطرف الآخر…': ['Waiting for your friend to join…', 'En attente de votre ami…'],
  'انتهت الجولة. اضغط 🎮 في المحادثة لجولة جديدة': ['Round over. Tap 🎮 in the chat to play again', 'Partie terminée. Touchez 🎮 pour rejouer'],
  'في انتظار إجابة صديقك (30 ثانية على الأكثر)': ['Waiting for your friend (30 seconds at most)', 'En attente de votre ami (30 secondes max)'],
  'تعذر تحضير السؤال، اضغط للمحاولة من جديد': ['Could not prepare a question, tap to retry', 'Question indisponible, réessayez'],
  'تعذر الاتصال، نعيد المحاولة…': ['Connection failed, retrying…', 'Connexion échouée, nouvel essai…'],
  'صور المسلسلات والأنمي: TVmaze.com': ['Show images: TVmaze.com', 'Images des séries : TVmaze.com'],
  '👑 أسطورة': ['👑 Legend', '👑 Légende'],
  '🥇 ذهبي': ['🥇 Gold', '🥇 Or'],
  '🥈 فضي': ['🥈 Silver', '🥈 Argent'],
  '🥉 مبتدئ': ['🥉 Beginner', '🥉 Débutant'],
};

class Quiz extends StatefulWidget {
  final String other;
  const Quiz(this.other, {super.key});
  @override
  State<Quiz> createState() => _QuizState();
}

class _QuizState extends State<Quiz> {
  static const topics = ['أنمي', 'مسلسلات', 'أفلام', 'كرة القدم', 'ألعاب الفيديو', 'علوم', 'تاريخ', 'جغرافيا'];
  int? id;
  Map<String, dynamic>? game, q, pick;
  List scores = [];
  String level = 'متوسط', picked = 'ar';

  // لغة الجولة محفوظة مع الموضوع فيراها اللاعبان بنفس اللغة
  String get code {
    final parts = '${game?['topic'] ?? ''}'.split(' · ');
    return parts.length > 2 ? parts[2] : picked;
  }

  String t(String ar) => code == 'ar' ? ar : _words[ar]?[code == 'en' ? 0 : 1] ?? ar;
  bool busy = false, loading = false, asked = false;
  String error = '';
  Timer? timer, clock;
  static const limit = 30;
  int left = limit;

  // عداد السؤال: يدق في آخر 5 ثوان
  void tick() {
    if (!mounted || q == null || pick != null || game?['done'] == true || left == 0) return;
    setState(() => left--);
    if (left <= 5) beep(left == 0 ? 'wrong' : 'tick');
  }

  @override
  void initState() {
    super.initState();
    clock = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    start();
  }

  @override
  void dispose() {
    timer?.cancel();
    clock?.cancel();
    super.dispose();
  }

  Future<void> start() async {
    try {
      final r = await db.rpc('start_game', params: {'other': widget.other});
      id = r['id'];
      if (r['fresh'] == true) {
        await db.from('messages').insert({'receiver': widget.other, 'body': '🎮 أدعوك للعبة الأسئلة، اضغط زر اللعبة أعلى المحادثة'});
      }
      if (!mounted) return;
      await refresh();
      if (mounted) timer = Timer.periodic(const Duration(seconds: 3), (_) => refresh());
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> refresh() async {
    if (busy) return;
    busy = true;
    try {
      final g = await db.from('games').select().eq('id', id!).single();
      final list = await db.from('questions').select('*, picks(*)').eq('game_id', id!).order('n', ascending: false).limit(1);
      final s = await db.rpc('game_score', params: {'g': id}) as List;
      if (!mounted) return;
      final oldId = q?['id'];
      final waiting = q != null && pick == null;
      setState(() {
        if (error.startsWith('تعذر الاتصال') || (list.isNotEmpty && q != null && list.first['id'] != q!['id'])) error = '';
        game = g;
        scores = s;
        q = list.isEmpty ? null : list.first;
        pick = q == null || (q!['picks'] as List).isEmpty ? null : Map<String, dynamic>.from(q!['picks'][0]);
        if (q?['id'] != oldId) left = limit;
      });
      if (waiting && pick != null && q?['id'] == oldId) {
        beep(pick!['choice'] == pick!['correct'] ? 'win' : 'wrong');
      }
      // أول سؤال فقط يُطلب تلقائياً، والباقي بزر «التالي»
      if (g['topic'] != null && g['done'] != true && q == null && !asked) {
        asked = true;
        next();
      }
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر الاتصال، نعيد المحاولة…');
    } finally {
      busy = false;
    }
  }

  Future<void> next() async {
    if (loading) return;
    setState(() => loading = true);
    var note = '';
    try {
      final r = await db.functions.invoke('quiz', body: {'game': id});
      if (r.data is Map && r.data['waiting'] == true) note = 'في انتظار إجابة صديقك (30 ثانية على الأكثر)';
    } catch (_) {
      note = 'تعذر تحضير السؤال، اضغط للمحاولة من جديد';
    }
    if (!mounted) return;
    await refresh();
    if (mounted) {
      setState(() {
        loading = false;
        error = note;
      });
    }
  }

  Future<void> run(String fn, Map<String, dynamic> params) async {
    try {
      await db.rpc(fn, params: params);
      await refresh();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> ranks() async {
    final r = await db.rpc('top_players') as List;
    if (!mounted) return;
    String title(int p) => p >= 2000 ? '👑 أسطورة' : p >= 700 ? '🥇 ذهبي' : p >= 200 ? '🥈 فضي' : '🥉 مبتدئ';
    showModalBottomSheet(
        context: context,
        builder: (_) => ListView(children: [
              for (var i = 0; i < r.length; i++)
                ListTile(
                    leading: Text('${i + 1}'),
                    title: Text('${r[i]['name']}'),
                    subtitle: Text(t(title(r[i]['points']))),
                    trailing: Text('${r[i]['points']}')),
            ]));
  }

  Color? shade(int i) {
    if (pick == null) return null;
    if (i == pick!['correct']) return Colors.green.shade700;
    return i == pick!['choice'] ? Colors.red.shade700 : null;
  }

  Widget box(Widget child, [Color? color]) =>
      Card(color: color, child: Padding(padding: const EdgeInsets.all(14), child: child));

  List<Widget> body() {
    if (game == null) return [const Center(child: CircularProgressIndicator())];
    if (game!['done'] == true) return [box(Text(t('انتهت الجولة. اضغط 🎮 في المحادثة لجولة جديدة'), textAlign: TextAlign.center))];
    if (game!['accepted'] != true) return [box(Text(t('في انتظار موافقة الطرف الآخر…'), textAlign: TextAlign.center))];
    if (game!['topic'] == null) {
      return [
        SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'ar', label: Text('العربية')),
              ButtonSegment(value: 'en', label: Text('English')),
              ButtonSegment(value: 'fr', label: Text('Français')),
            ],
            selected: {picked},
            onSelectionChanged: (v) => setState(() => picked = v.first)),
        const SizedBox(height: 16),
        Text(t('الصعوبة'), style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        SegmentedButton<String>(
            segments: [for (final l in ['سهل', 'متوسط', 'صعب']) ButtonSegment(value: l, label: Text(t(l)))],
            selected: {level},
            onSelectionChanged: (v) => setState(() => level = v.first)),
        const SizedBox(height: 20),
        Text(t('الموضوع'), style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 2,
          childAspectRatio: 2.8,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final name in topics)
              Card(
                  child: InkWell(
                      onTap: () => run('set_topic', {'g': id, 't': '$name · $level · $picked'}),
                      child: Center(child: Text(t(name))))),
          ],
        ),
      ];
    }
    return [
      Text(
          '${'${game!['topic']}'.split(' · ').take(2).map(t).join(' · ')}${q == null ? '' : ' · ${t('السؤال')} ${q!['n']}'}',
          textAlign: TextAlign.center),
      const SizedBox(height: 8),
      if (q != null) ...[
        if (pick == null) ...[
          Text(left == 0 ? t('انتهى الوقت!') : '⏱ $left',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: left <= 5 ? 32 : 22, fontWeight: FontWeight.bold, color: left <= 5 ? Colors.red : null)),
          TweenAnimationBuilder<double>(
              key: ValueKey(q!['id']),
              tween: Tween(end: left / limit),
              duration: const Duration(seconds: 1),
              builder: (_, v, __) => LinearProgressIndicator(
                  value: v, minHeight: 10, color: Color.lerp(Colors.red, Colors.green, v))),
          const SizedBox(height: 8),
        ],
        if (q!['image'] != null)
          Image.network(q!['image'],
              height: 220,
              loadingBuilder: (_, child, p) =>
                  p == null ? child : const SizedBox(height: 220, child: Center(child: CircularProgressIndicator())),
              errorBuilder: (_, __, ___) => IconButton(
                  icon: const Icon(Icons.refresh, size: 40),
                  onPressed: () async {
                    await NetworkImage(q!['image']).evict();
                    if (mounted) setState(() {});
                  })),
        box(Text(q!['body'], textAlign: TextAlign.center, style: const TextStyle(fontSize: 19))),
        const SizedBox(height: 8),
        for (var i = 0; i < (q!['options'] as List).length; i++)
          InkWell(
              onTap: pick == null && left > 0 ? () => run('answer', {'q': q!['id'], 'pick': i}) : null,
              child: box(Text('${q!['options'][i]}'), shade(i))),
      ],
      const SizedBox(height: 12),
      if (loading)
        const Center(child: CircularProgressIndicator())
      else if (pick != null || q == null || left == 0)
        FilledButton(onPressed: next, child: Text(t('السؤال التالي'))),
      TextButton(onPressed: () => run('end_game', {'g': id}), child: Text(t('إنهاء الجولة'))),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('لعبة الأسئلة')), actions: [
          IconButton(icon: const Icon(Icons.leaderboard), onPressed: ranks),
        ]),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Row(children: [
                for (final p in scores)
                  Expanded(
                      child: box(
                          Column(children: [
                            Text(p['mine'] == true ? t('أنت') : '${p['name']}'),
                            Text('${p['points']}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                          ]))),
              ]),
              if (error.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(t(error), textAlign: TextAlign.center)),
              ...body(),
              const SizedBox(height: 8),
              Text(t('صور المسلسلات والأنمي: TVmaze.com'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
            ]),
          ),
        ),
      );
}
