import 'package:audioplayers/audioplayers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'main.dart';

final _players = <String, AudioPlayer>{};
RealtimeChannel? _inbox;

/// يشغّل ملفاً من مجلد assets
Future<void> beep(String name) async {
  try {
    final player = _players.putIfAbsent(name, AudioPlayer.new);
    await player.stop();
    await player.play(AssetSource('$name.wav'));
  } catch (_) {}
}

// صوت عند وصول رسالة خاصة والتطبيق مفتوح
void listenSounds() {
  stopSounds();
  _inbox = db
      .channel('sound-$me')
      .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'receiver', value: me),
          callback: (_) => beep('notify'))
      .subscribe();
}

void stopSounds() {
  if (_inbox != null) db.removeChannel(_inbox!);
  _inbox = null;
}
