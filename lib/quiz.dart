import 'dart:async';
import 'package:flutter/material.dart';
import 'main.dart';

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
  String level = 'متوسط';
  bool busy = false, loading = false, asked = false;
  String error = '';
  Timer? timer;

  @override
  void initState() {
    super.initState();
    start();
  }

  @override
  void dispose() {
    timer?.cancel();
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
      setState(() {
        if (error.startsWith('تعذر الاتصال') || (list.isNotEmpty && q != null && list.first['id'] != q!['id'])) error = '';
        game = g;
        scores = s;
        q = list.isEmpty ? null : list.first;
        pick = q == null || (q!['picks'] as List).isEmpty ? null : Map<String, dynamic>.from(q!['picks'][0]);
      });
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
                    subtitle: Text(title(r[i]['points'])),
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
    if (game!['done'] == true) return [box(const Text('انتهت الجولة. اضغط 🎮 في المحادثة لجولة جديدة', textAlign: TextAlign.center))];
    if (game!['accepted'] != true) return [box(const Text('في انتظار موافقة الطرف الآخر…', textAlign: TextAlign.center))];
    if (game!['topic'] == null) {
      return [
        const Text('الصعوبة', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        SegmentedButton<String>(
            segments: [for (final l in ['سهل', 'متوسط', 'صعب']) ButtonSegment(value: l, label: Text(l))],
            selected: {level},
            onSelectionChanged: (v) => setState(() => level = v.first)),
        const SizedBox(height: 20),
        const Text('الموضوع', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 2,
          childAspectRatio: 2.8,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final t in topics)
              Card(
                  child: InkWell(
                      onTap: () => run('set_topic', {'g': id, 't': '$t · $level'}),
                      child: Center(child: Text(t)))),
          ],
        ),
      ];
    }
    return [
      Text('${game!['topic']}${q == null ? '' : ' · السؤال ${q!['n']}'}', textAlign: TextAlign.center),
      const SizedBox(height: 8),
      if (q != null) ...[
        if (q!['image'] != null)
          Image.network(q!['image'], height: 220, errorBuilder: (_, __, ___) => const SizedBox()),
        box(Text(q!['body'], textAlign: TextAlign.center, style: const TextStyle(fontSize: 19))),
        const SizedBox(height: 8),
        for (var i = 0; i < 4; i++)
          InkWell(
              onTap: pick == null ? () => run('answer', {'q': q!['id'], 'pick': i}) : null,
              child: box(Text('${q!['options'][i]}'), shade(i))),
      ],
      const SizedBox(height: 12),
      if (loading)
        const Center(child: CircularProgressIndicator())
      else if (pick != null || q == null)
        FilledButton(onPressed: next, child: const Text('السؤال التالي')),
      TextButton(onPressed: () => run('end_game', {'g': id}), child: const Text('إنهاء الجولة')),
    ];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('لعبة الأسئلة'), actions: [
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
                            Text(p['mine'] == true ? 'أنت' : '${p['name']}'),
                            Text('${p['points']}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                          ]))),
              ]),
              if (error.isNotEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(error, textAlign: TextAlign.center)),
              ...body(),
              const SizedBox(height: 8),
              const Text('صور المسلسلات والأنمي: TVmaze.com', textAlign: TextAlign.center, style: TextStyle(fontSize: 11)),
            ]),
          ),
        ),
      );
}
