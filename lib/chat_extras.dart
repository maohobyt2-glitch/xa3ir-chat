import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'i18n.dart';
import 'main.dart';
import 'themes.dart';

/// ضع هنا مفتاحك المجاني من developers.giphy.com
const giphyKey = '5k3ntWq6mOT8Eckldqua1kxn78hQpJwG';

String _l(String ar, String en, String fr) => lang == 'ar' ? ar : lang == 'fr' ? fr : en;

// ───── ثيم المحادثة (يحفظ على هذا الجهاز) ─────
Future<ProfileTheme?> loadChatTheme(String chat) async {
  final key = (await SharedPreferences.getInstance()).getString('chatbg_$chat');
  for (final t in themes) {
    if (t.key == key) return t;
  }
  return null;
}

Future<ProfileTheme?> pickChatTheme(BuildContext context, String chat, ProfileTheme? current) async {
  final options = [for (final t in themes) if (!t.adminOnly) t];
  final key = await showModalBottomSheet<String>(
    context: context,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_l('ثيم المحادثة', 'Chat theme', 'Thème de discussion')),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in [null, ...options])
              InkWell(
                onTap: () => Navigator.pop(c, t?.key ?? 'none'),
                child: Container(
                  width: 92,
                  height: 120,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                      color: t?.back ?? Colors.black26,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: t == current ? Colors.white : t?.main ?? Colors.grey, width: 2)),
                  child: CustomPaint(
                    painter: t == null ? null : MotifPainter(t),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(t?.name ?? _l('بدون', 'None', 'Aucun'), style: const TextStyle(color: Colors.white)),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ]),
      ),
    ),
  );
  if (key == null) return current;
  await (await SharedPreferences.getInstance()).setString('chatbg_$chat', key);
  return loadChatTheme(chat);
}

class ChatWallpaper extends StatefulWidget {
  final ProfileTheme? theme;
  final Widget child;
  const ChatWallpaper({super.key, required this.theme, required this.child});
  @override
  State<ChatWallpaper> createState() => _ChatWallpaperState();
}

class _ChatWallpaperState extends State<ChatWallpaper> with SingleTickerProviderStateMixin {
  late final AnimationController time = AnimationController(vsync: this, duration: const Duration(seconds: 18))..repeat();

  @override
  void dispose() {
    time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    // البنية ثابتة حتى لا تعود القائمة لأولها عند تغيير الثيم
    return Stack(fit: StackFit.expand, children: [
      ColoredBox(color: t?.back ?? Colors.transparent),
      RepaintBoundary(child: CustomPaint(painter: t == null ? null : MotifPainter(t, time))),
      Theme(
        data: t == null
            ? Theme.of(context)
            : Theme.of(context).copyWith(textTheme: Theme.of(context).textTheme.apply(bodyColor: Colors.white)),
        child: widget.child,
      ),
    ]);
  }
}

// ───── مؤشر الكتابة المتحرك ─────
class TypingDots extends StatefulWidget {
  const TypingDots({super.key});
  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController time =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18)),
          child: AnimatedBuilder(
            animation: time,
            builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < 3; i++)
                Transform.translate(
                  offset: Offset(0, -6 * (1 - (((time.value - i * .18) % 1) * 3 - 1).abs()).clamp(0.0, 1.0)),
                  child: Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: const BoxDecoration(color: mint, shape: BoxShape.circle),
                  ),
                ),
            ]),
          ),
        ),
      );
}

// ───── مكتبة GIF ─────
bool isGif(String s) => RegExp(r'^https://(media\d*|i)\.giphy\.com/\S+$').hasMatch(s);

Widget gifImage(String url, double width) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: Image.network(url, width: width, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image)));

Future<String?> pickGif(BuildContext context) => showModalBottomSheet<String>(
    context: context, isScrollControlled: true, builder: (_) => const _GifLibrary());

class _GifLibrary extends StatefulWidget {
  const _GifLibrary();
  @override
  State<_GifLibrary> createState() => _GifLibraryState();
}

class _GifLibraryState extends State<_GifLibrary> {
  List<String> found = [], saved = [];
  bool loading = false, failed = false;
  int request = 0;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => saved = p.getStringList('gifs') ?? []);
    });
    search('');
  }

  Future<void> search(String q) async {
    if (giphyKey.isEmpty) return;
    final mine = ++request;
    setState(() => loading = true);
    try {
      final url = Uri.https('api.giphy.com', '/v1/gifs/${q.isEmpty ? 'trending' : 'search'}',
          {'api_key': giphyKey, 'limit': '24', 'rating': 'pg', if (q.isNotEmpty) 'q': q});
      final res = await http.get(url);
      if (res.statusCode != 200) throw res.statusCode;
      final list = [for (final g in jsonDecode(res.body)['data']) g['images']['fixed_width']['url'] as String];
      if (mounted && mine == request) {
        setState(() {
          found = list;
          failed = false;
          loading = false;
        });
      }
    } catch (_) {
      if (mounted && mine == request) {
        setState(() {
          failed = true;
          loading = false;
        });
      }
    }
  }

  Future<void> favorite(String url) async {
    setState(() => saved = saved.contains(url) ? ([...saved]..remove(url)) : [url, ...saved]);
    await (await SharedPreferences.getInstance()).setStringList('gifs', saved);
  }

  Widget grid(List<String> list) => GridView.count(
        crossAxisCount: 3,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        padding: const EdgeInsets.all(8),
        children: [
          for (final url in list)
            GestureDetector(
              onTap: () => Navigator.pop(context, url),
              onLongPress: () => favorite(url),
              child: Stack(fit: StackFit.expand, children: [
                Image.network(url, fit: BoxFit.cover),
                if (saved.contains(url))
                  const Positioned(top: 4, right: 4, child: Icon(Icons.star, color: Colors.amber)),
              ]),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) => SizedBox(
        height: MediaQuery.of(context).size.height * .7,
        child: DefaultTabController(
          length: 2,
          child: Column(children: [
            TabBar(tabs: [Tab(text: _l('بحث', 'Search', 'Recherche')), Tab(text: _l('المفضلة', 'Favorites', 'Favoris'))]),
            Expanded(
              child: TabBarView(children: [
                Column(children: [
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: TextField(
                      decoration: const InputDecoration(hintText: 'Search GIPHY', prefixIcon: Icon(Icons.search)),
                      textInputAction: TextInputAction.search,
                      onSubmitted: search,
                    ),
                  ),
                  Expanded(
                    child: giphyKey.isEmpty
                        ? Center(child: Text(_l('أضف مفتاح GIPHY لتفعيل البحث', 'Add a GIPHY key to enable search', 'Ajoutez une clé GIPHY')))
                        : loading
                            ? const Center(child: CircularProgressIndicator())
                            : failed
                                ? Center(child: Text(_l('تعذر التحميل', 'Load failed', 'Échec du chargement')))
                                : grid(found),
                  ),
                  const Text('Powered by GIPHY', style: TextStyle(fontSize: 11)),
                ]),
                saved.isEmpty
                    ? Center(child: Text(_l('اضغط مطولاً على GIF لحفظه', 'Long-press a GIF to save it', 'Appui long pour enregistrer')))
                    : grid(saved),
              ]),
            ),
            TextButton.icon(
              icon: const Icon(Icons.upload),
              label: Text(_l('GIF من جهازك', 'GIF from your device', 'GIF depuis l’appareil')),
              onPressed: () async {
                final url = await pickAndUpload(context, gif: true);
                if (url != null && context.mounted) Navigator.pop(context, url);
              },
            ),
          ]),
        ),
      );
}
