import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

// رابط العودة إلى التطبيق على الهاتف (معرّف أيضاً في build.yml)
const _appLink = 'zonechat://login-callback';
// على الحاسوب يستقبل التطبيق العودة على منفذ محلي
const _port = 53682;
HttpServer? _server;

Future<void> signInWithGoogle() async {
  final auth = Supabase.instance.client.auth;
  if (!Platform.isWindows) {
    await auth.signInWithOAuth(OAuthProvider.google,
        redirectTo: _appLink, authScreenLaunchMode: LaunchMode.externalApplication);
    return;
  }
  // الضغط مرة ثانية يلغي المحاولة السابقة
  await _server?.close(force: true);
  final server = _server = await HttpServer.bind(InternetAddress.loopbackIPv4, _port);
  // لا يبقى المنفذ مفتوحاً إن أغلق المستخدم المتصفح
  Future.delayed(const Duration(minutes: 3), () => server.close(force: true));
  try {
    final res = await auth.getOAuthSignInUrl(provider: OAuthProvider.google, redirectTo: 'http://127.0.0.1:$_port');
    await launchUrl(Uri.parse(res.url), mode: LaunchMode.externalApplication);
    await for (final request in server) {
      final q = request.uri.queryParameters;
      final code = q['code'], error = q['error_description'] ?? q['error'];
      if (code == null && error == null) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        continue;
      }
      request.response.headers.contentType = ContentType.html;
      request.response.write('<meta charset="utf-8"><h2 style="text-align:center">ارجع إلى تطبيق zone chat</h2>');
      await request.response.close();
      if (code == null) throw AuthException(error!);
      await auth.exchangeCodeForSession(code);
      break;
    }
  } finally {
    await server.close(force: true);
  }
}
