import 'dart:convert';
import 'dart:ui' as ui;
import 'package:http/http.dart' as http;
import 'likes.dart';
import 'main.dart';

String get blocked => l3('المحتوى مخالف لقواعد التطبيق', 'This content breaks the rules', 'Contenu non autorisé');

/// فحص بالذكاء الاصطناعي. إن تعطلت الخدمة يمر المحتوى
Future<bool> allowed({String text = '', List<String> images = const []}) async {
  try {
    final res = await db.functions.invoke('check', body: {'text': text, 'images': images});
    return res.data['ok'] != false;
  } catch (_) {
    return true;
  }
}

/// يفحص ثلاث لقطات من الـGIF: الأولى والوسطى والأخيرة
Future<bool> gifAllowed(String url) async {
  try {
    final bytes = (await http.get(Uri.parse(url))).bodyBytes;
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 320);
    final picks = {0, codec.frameCount ~/ 2, codec.frameCount - 1};
    final images = <String>[];
    for (var i = 0; i < codec.frameCount; i++) {
      final frame = await codec.getNextFrame();
      if (picks.contains(i)) {
        final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
        images.add(base64Encode(png!.buffer.asUint8List()));
      }
      frame.image.dispose();
    }
    codec.dispose();
    return allowed(images: images);
  } catch (_) {
    return true;
  }
}
