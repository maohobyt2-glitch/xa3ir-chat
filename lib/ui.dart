import 'i18n.dart';
import 'package:flutter/material.dart';

const spinner = SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2));

/// تأكيد قبل أي حذف، مع ذكر ما سيُحذف
Future<bool> confirmDelete(BuildContext context, String what, {String? action}) async {
  final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
            title: Text(tr('تأكيد الحذف')),
            content: SingleChildScrollView(child: Text(what)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('إلغاء'))),
              FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                  onPressed: () => Navigator.pop(c, true),
                  child: Text(action ?? tr('حذف'))),
            ],
          ));
  return ok == true;
}

/// يعطل الزر من أول ضغطة حتى تنتهي العملية
class Busy extends StatefulWidget {
  final Future<dynamic> Function() action;
  final Widget Function(VoidCallback? tap, bool busy) builder;
  const Busy({super.key, required this.action, required this.builder});
  @override
  State<Busy> createState() => _BusyState();
}

class _BusyState extends State<Busy> {
  bool busy = false;

  Future<void> run() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.action();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(busy ? null : run, busy);
}
