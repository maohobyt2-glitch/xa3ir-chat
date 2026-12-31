import 'package:flutter/material.dart';
import 'i18n.dart';
import 'main.dart';

String l3(String ar, String en, String fr) => lang == 'ar' ? ar : lang == 'fr' ? fr : en;

// النوت الجديدة تبدأ بإعجابات جديدة
String noteKey(Map n) => '${n['created_at']}|${n['body']}|${n['song']}';

/// زر الإعجاب؛ وصاحب القصة أو النوت يرى العدد
class LikeButton extends StatefulWidget {
  final String kind, target, owner;
  const LikeButton(this.kind, this.target, this.owner, {super.key});
  @override
  State<LikeButton> createState() => _LikeButtonState();
}

class _LikeButtonState extends State<LikeButton> {
  bool liked = false, busy = false;
  int count = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final rows = await db
          .from('likes24')
          .select('user_id')
          .eq('kind', widget.kind)
          .eq('target', widget.target)
          .eq('owner', widget.owner);
      if (mounted) {
        setState(() {
          count = rows.length;
          liked = rows.any((r) => r['user_id'] == me);
        });
      }
    } catch (_) {}
  }

  Future<void> toggle() async {
    if (busy) return;
    busy = true;
    try {
      if (liked) {
        await db
            .from('likes24')
            .delete()
            .eq('kind', widget.kind)
            .eq('target', widget.target)
            .eq('owner', widget.owner)
            .eq('user_id', me);
      } else {
        await db.from('likes24').insert({'kind': widget.kind, 'target': widget.target, 'owner': widget.owner});
      }
      await load();
    } catch (e) {
      if (mounted) toast(context, '$e');
    }
    busy = false;
  }

  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(
            iconSize: 32,
            icon: Icon(liked ? Icons.favorite : Icons.favorite_border, color: liked ? Colors.red : Colors.grey),
            onPressed: toggle),
        if (widget.owner == me) Text('$count', style: const TextStyle(color: Colors.grey, fontSize: 18)),
      ]);
}
