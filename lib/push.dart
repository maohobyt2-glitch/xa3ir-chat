import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart';

// القيم الأربع من ملف google-services.json
const options = FirebaseOptions(
  apiKey: 'AIzaSyCAk05WvksbpPiAxEhPzmO9Lvl3UWC3Ttw',
  appId: '1:1003815171562:android:42212ac5e622ae8969ee93',
  messagingSenderId: '1003815171562',
  projectId: 'xa3ir-chat-ec683',
);

bool _started = false;

Future<void> initPush() async {
  if (!Platform.isAndroid) return;
  try {
    if (!_started) {
      _started = true;
      await Firebase.initializeApp(options: options);
      FirebaseMessaging.instance.onTokenRefresh.listen(_save);
      db.auth.onAuthStateChange.listen((s) {
        if (s.event == AuthChangeEvent.signedOut) FirebaseMessaging.instance.deleteToken();
      });
    }
    // تظهر نوافذ الإذن واحدة بعد الأخرى، ولا تتكرر بعد الموافقة
    await [Permission.notification, Permission.microphone, Permission.bluetoothConnect].request();
    if (!await Permission.ignoreBatteryOptimizations.isGranted) {
      await Permission.ignoreBatteryOptimizations.request();
    }
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) await _save(token);
  } catch (_) {}
}

Future<void> _save(String token) async {
  if (db.auth.currentUser == null) return;
  await db.rpc('save_token', params: {'t': token});
}
