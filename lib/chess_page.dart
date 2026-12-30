import 'dart:async';
import 'package:chess/chess.dart' as ch;
import 'package:flutter/material.dart';
import 'i18n.dart';
import 'main.dart';
import 'sound.dart';

const _words = <String, List<String>>{
  'الشطرنج': ['Chess', 'Échecs'],
  'دورك': ['Your turn', 'À vous'],
  'دور خصمك': ['Opponent’s turn', 'Tour de l’adversaire'],
  'كش ملك!': ['Check!', 'Échec !'],
  'فزت! 🏆': ['You won! 🏆', 'Gagné ! 🏆'],
  'خسرت': ['You lost', 'Perdu'],
  'تعادل': ['Draw', 'Match nul'],
  'استسلام': ['Resign', 'Abandonner'],
  'مباراة جديدة': ['New game', 'Nouvelle partie'],
};
String _t(String ar) => lang == 'ar' ? ar : _words[ar]?[lang == 'en' ? 0 : 1] ?? ar;

class ChessPage extends StatefulWidget {
  final String other;
  const ChessPage(this.other, {super.key});
  @override
  State<ChessPage> createState() => _ChessPageState();
}

class _ChessPageState extends State<ChessPage> {
  static const glyphs = {'k': '♚', 'q': '♛', 'r': '♜', 'b': '♝', 'n': '♞', 'p': '♟'};
  Map<String, dynamic>? row;
  String? selected;
  Set<String> targets = {};
  String error = '';
  bool busy = false;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    start();
    timer = Timer.periodic(const Duration(seconds: 2), (_) => refresh());
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<Map<String, dynamic>?> open() async {
    final o = widget.other;
    final list = await db
        .from('chess_games')
        .select()
        .eq('done', false)
        .or('and(white.eq.$me,black.eq.$o),and(white.eq.$o,black.eq.$me)')
        .limit(1);
    return list.isEmpty ? null : list.first;
  }

  Future<void> start() async {
    try {
      var g = await open();
      if (g == null) {
        try {
          g = await db.from('chess_games').insert({'black': widget.other}).select().single();
          await db.from('messages').insert({'receiver': widget.other, 'body': '♟️ أدعوك لمباراة شطرنج'});
        } catch (_) {
          // ربما أنشأ الطرف الآخر المباراة في اللحظة نفسها
          g = await open();
          if (g == null) rethrow;
        }
      }
      if (mounted) {
        setState(() {
          row = g;
          selected = null;
          targets = {};
          error = '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> refresh() async {
    final current = row;
    if (current == null || busy) return;
    try {
      final g = await db.from('chess_games').select().eq('id', current['id']).single();
      if (!mounted || busy || row?['id'] != g['id']) return;
      final moved = g['fen'] != row!['fen'];
      setState(() {
        row = g;
        if (moved) {
          selected = null;
          targets = {};
        }
      });
      if (moved) beep('move');
    } catch (_) {}
  }

  Future<void> tap(String square) async {
    final r = row;
    if (r == null || r['done'] == true || busy) return;
    final game = ch.Chess.fromFEN(r['fen']);
    final mine = r['white'] == me ? ch.Color.WHITE : ch.Color.BLACK;
    if (game.turn != mine) return;

    if (selected != null && targets.contains(square)) {
      // الترقية تكون إلى وزير تلقائياً
      if (!game.move({'from': selected, 'to': square, 'promotion': 'q'})) return;
      final old = r['fen'];
      setState(() {
        busy = true;
        row = {...r, 'fen': game.fen, 'done': game.game_over};
        selected = null;
        targets = {};
      });
      try {
        await db.rpc('chess_move', params: {'g': r['id'], 'old_fen': old, 'new_fen': game.fen, 'finished': game.game_over});
        beep(game.in_checkmate ? 'win' : 'move');
      } catch (e) {
        if (mounted) {
          setState(() {
            row = r;
            error = '$e';
          });
        }
      }
      busy = false;
      return;
    }

    final piece = game.get(square);
    setState(() {
      if (piece != null && piece.color == mine) {
        selected = square;
        targets = {
          for (final m in game.moves({'verbose': true}))
            if (m['from'] == square) m['to'] as String
        };
      } else {
        selected = null;
        targets = {};
      }
    });
  }

  Future<void> resign() async {
    try {
      await db.rpc('chess_end', params: {'g': row!['id']});
      await refresh();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  String status(ch.Chess game) {
    final mine = row!['white'] == me ? ch.Color.WHITE : ch.Color.BLACK;
    if (row!['resigned'] != null) return _t(row!['resigned'] == me ? 'خسرت' : 'فزت! 🏆');
    if (game.in_checkmate) return _t(game.turn == mine ? 'خسرت' : 'فزت! 🏆');
    if (row!['done'] == true) return _t('تعادل');
    final turn = _t(game.turn == mine ? 'دورك' : 'دور خصمك');
    return game.in_check ? '${_t('كش ملك!')} $turn' : turn;
  }

  Widget board(ch.Chess game) {
    final flip = row!['white'] != me;
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(builder: (_, size) {
        final cell = size.maxWidth / 8;
        return Directionality(
          textDirection: TextDirection.ltr,
          child: GridView.count(
            crossAxisCount: 8,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < 64; i++) square(game, flip ? 63 - i : i, cell),
            ],
          ),
        );
      }),
    );
  }

  Widget square(ch.Chess game, int i, double cell) {
    final file = i % 8, rank = 8 - i ~/ 8;
    final name = '${'abcdefgh'[file]}$rank';
    final piece = game.get(name);
    var color = (file + i ~/ 8).isEven ? const Color(0xFFE3E9F4) : const Color(0xFF4A6FA5);
    if (name == selected) color = const Color(0xFF00C2A8);
    return GestureDetector(
      onTap: () => tap(name),
      child: Container(
        color: color,
        alignment: Alignment.center,
        child: Stack(alignment: Alignment.center, children: [
          if (targets.contains(name))
            Container(
                width: cell * .8,
                height: cell * .8,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, border: Border.all(color: const Color(0xFF00C2A8), width: 4))),
          if (piece != null)
            Text('${glyphs['${piece.type}']}\uFE0E',
                style: TextStyle(
                    fontSize: cell * .72,
                    height: 1,
                    color: piece.color == ch.Color.WHITE ? Colors.white : Colors.black,
                    shadows: const [Shadow(blurRadius: 3, color: Colors.black87)])),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final game = row == null ? null : ch.Chess.fromFEN(row!['fen']);
    return Scaffold(
      appBar: AppBar(title: Text(_t('الشطرنج'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(padding: const EdgeInsets.all(12), children: [
            if (error.isNotEmpty) Text(error, textAlign: TextAlign.center),
            if (game == null)
              const Center(child: CircularProgressIndicator())
            else ...[
              Text(status(game),
                  textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              board(game),
              const SizedBox(height: 12),
              if (row!['done'] == true)
                FilledButton(onPressed: start, child: Text(_t('مباراة جديدة')))
              else
                TextButton(onPressed: resign, child: Text(_t('استسلام'))),
            ],
          ]),
        ),
      ),
    );
  }
}
