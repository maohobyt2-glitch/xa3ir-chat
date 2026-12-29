import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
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

// يعمل حتى والتطبيق مغلق: يُظهر شاشة مكالمة واردة ترن
@pragma('vm:entry-point')
Future<void> onBackground(RemoteMessage m) async {
  if (m.data['type'] != 'call') return;
  await FlutterCallkitIncoming.showCallkitIncoming(CallKitParams(
    id: '00000000-0000-4000-8000-${m.data['call'].toString().padLeft(12, '0')}',
    nameCaller: m.data['name'],
    handle: 'zone chat',
    type: 0,
    duration: 45000,
  ));
}

Future<void> initPush() async {
  if (!Platform.isAndroid) return;
  try {
    if (!_started) {
      _started = true;
      await Firebase.initializeApp(options: options);
      FirebaseMessaging.onBackgroundMessage(onBackground);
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
    // أندرويد 14 فما فوق: إذن إظهار شاشة المكالمة (يفتح الإعدادات فقط إن لم يكن ممنوحاً)
    await FlutterCallkitIncoming.requestFullIntentPermission();
    final token = await FirebaseMessaging.instance.getToken();
    if (token != null) await _save(token);
  } catch (_) {}
}

Future<void> _save(String token) async {
  if (db.auth.currentUser == null) return;
  await db.rpc('save_token', params: {'t': token});
}
