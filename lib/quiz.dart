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
  int points = 0;
  bool busy = false;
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
      if (g['topic'] != null && g['done'] != true) {
        await db.functions.invoke('quiz', body: {'game': id});
      }
      final list = await db.from('questions').select('*, picks(*)').eq('game_id', id!).order('n', ascending: false);
      final mine = [for (final x in list) ...(x['picks'] as List)];
      if (mounted) {
        setState(() {
          game = g;
          q = list.isEmpty ? null : list.first;
          pick = q == null || (q!['picks'] as List).isEmpty ? null : Map<String, dynamic>.from(q!['picks'][0]);
          points = mine.where((p) => p['ok'] == true).length * 10;
          error = '';
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'تعذر الاتصال، نعيد المحاولة…');
    } finally {
      busy = false;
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
    if (i == pick!['correct']) return Colors.green;
    return i == pick!['choice'] ? Colors.red : null;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('لعبة الأسئلة · $points'), actions: [
          IconButton(icon: const Icon(Icons.leaderboard), onPressed: ranks),
        ]),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (error.isNotEmpty) Text(error),
              if (game == null)
                const Center(child: CircularProgressIndicator())
              else if (game!['accepted'] != true)
                const Text('في انتظار موافقة الطرف الآخر…')
              else if (game!['topic'] == null) ...[
                const Text('اختارا الموضوع:'),
                for (final t in topics)
                  Card(child: ListTile(title: Text(t), onTap: () => run('set_topic', {'g': id, 't': t}))),
              ] else if (q == null)
                const Text('الذكاء الاصطناعي يحضّر السؤال…')
              else ...[
                Text('السؤال ${q!['n']} من 10'),
                if (q!['image'] != null)
                  Image.network(q!['image'], height: 200, errorBuilder: (_, __, ___) => const SizedBox()),
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(q!['body'], style: const TextStyle(fontSize: 18))),
                for (var i = 0; i < 4; i++)
                  Card(
                    color: shade(i),
                    child: ListTile(
                        title: Text('${q!['options'][i]}'),
                        onTap: pick == null ? () => run('answer', {'q': q!['id'], 'pick': i}) : null),
                  ),
                if (game!['done'] == true) Text('انتهت الجولة. نقاطك: $points'),
              ],
            ]),
          ),
        ),
      );
}
