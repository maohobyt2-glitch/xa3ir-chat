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
    var color = (file + i ~/ 8).isEven ? const Color(0xFFEBDDC3) : const Color(0xFF8B5E3C);
    if (name == selected) color = const Color(0xFFF2C14E);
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
                    shape: BoxShape.circle, border: Border.all(color: const Color(0xFF2E7D4F), width: 4))),
          if (piece != null)
            CustomPaint(
                size: Size.square(cell * .9), painter: PiecePainter('${piece.type}', piece.color == ch.Color.WHITE)),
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

/// قطع مرسومة، فتظهر متطابقة على ويندوز وأندرويد
class PiecePainter extends CustomPainter {
  final String type;
  final bool white;
  PiecePainter(this.type, this.white);

  static const shapes = <String, List<List<double>>>{
    'p': [[38, 45, 62, 45, 66, 76, 34, 76]],
    'r': [[28, 18, 39, 18, 39, 28, 45, 28, 45, 18, 55, 18, 55, 28, 61, 28, 61, 18, 72, 18, 72, 40, 64, 44, 68, 76, 32, 76, 36, 44, 28, 40]],
    'n': [[32, 76, 36, 58, 52, 44, 34, 52, 22, 46, 26, 36, 46, 18, 50, 8, 58, 18, 72, 30, 76, 50, 70, 76]],
    'b': [[50, 16, 66, 34, 68, 48, 58, 60, 64, 76, 36, 76, 42, 60, 32, 48, 34, 34]],
    'q': [[30, 76, 18, 28, 36, 48, 38, 20, 50, 46, 62, 20, 64, 48, 82, 28, 70, 76]],
    'k': [[45, 6, 55, 6, 55, 14, 63, 14, 63, 24, 55, 24, 55, 34, 45, 34, 45, 24, 37, 24, 37, 14, 45, 14], [34, 76, 20, 50, 24, 36, 40, 32, 50, 40, 60, 32, 76, 36, 80, 50, 66, 76]],
  };
  static const balls = <String, List<List<double>>>{
    'p': [[50, 32, 15]],
    'b': [[50, 11, 6]],
    'q': [[18, 24, 6], [38, 16, 6], [62, 16, 6], [82, 24, 6]],
  };

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final path = Path();
    for (final s in shapes[type]!) {
      path.addPolygon([for (var i = 0; i < s.length; i += 2) Offset(s[i], s[i + 1])], true);
    }
    for (final b in balls[type] ?? const <List<double>>[]) {
      path.addOval(Rect.fromCircle(center: Offset(b[0], b[1]), radius: b[2]));
    }
    final base = Path()..addRRect(RRect.fromLTRBR(24, 76, 76, 92, const Radius.circular(6)));
    final body = Paint()..color = white ? const Color(0xFFFFF8E7) : const Color(0xFF232733);
    final edge = Paint()
      ..color = white ? const Color(0xFF3B2A1A) : const Color(0xFFE8C27A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeJoin = StrokeJoin.round;
    for (final part in [path, base]) {
      canvas.drawPath(part, edge);
      canvas.drawPath(part, body);
    }
    if (type == 'n') canvas.drawCircle(const Offset(48, 30), 3.5, Paint()..color = edge.color);
    if (type == 'b') canvas.drawLine(const Offset(56, 28), const Offset(44, 46), edge);
  }

  @override
  bool shouldRepaint(PiecePainter old) => old.type != type || old.white != white;
}
