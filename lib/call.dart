import 'i18n.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'main.dart';

StreamSubscription? _ring;
bool _busy = false;

void listenCalls(BuildContext context) {
  _ring?.cancel();
  final seen = <int>{};
  _ring = db.from('calls').stream(primaryKey: ['id']).eq('callee', me).listen((rows) async {
    for (final c in rows) {
      final age = DateTime.now().toUtc().difference(DateTime.parse(c['created_at']));
      if (c['status'] != 'ringing' || age.inSeconds > 90 || _busy || !seen.add(c['id'])) continue;
      final p = await db.from('profiles').select().eq('id', c['caller']).single();
      if (context.mounted) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => CallPage(p, incoming: c)));
      }
      return;
    }
  }, onError: (_) {});
}

class CallPage extends StatefulWidget {
  final Map<String, dynamic> other;
  final Map<String, dynamic>? incoming;
  const CallPage(this.other, {super.key, this.incoming});
  @override
  State<CallPage> createState() => _CallPageState();
}

class _CallPageState extends State<CallPage> {
  RTCPeerConnection? pc;
  MediaStream? mic;
  StreamSubscription? sub;
  Timer? timeout;
  int? id;
  String label = '';
  bool muted = false, answered = false, over = false;

  @override
  void initState() {
    super.initState();
    _busy = true;
    if (widget.incoming == null) {
      label = tr('جارٍ الاتصال...');
      start();
    } else {
      label = tr('مكالمة واردة');
      id = widget.incoming!['id'];
      watch();
    }
    timeout = Timer(const Duration(seconds: 45), () {
      if (!answered) end();
    });
  }

  Future<void> setup() async {
    mic = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': false});
    pc = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'}
      ]
    });
    for (final t in mic!.getAudioTracks()) {
      await pc!.addTrack(t, mic!);
    }
    pc!.onConnectionState = (s) {
      if (!mounted) return;
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected) setState(() => label = tr('متصل'));
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed) setState(() => label = tr('تعذر الاتصال بين الشبكتين'));
    };
  }

  Future<String> local(RTCSessionDescription d) async {
    final done = Completer<void>();
    pc!.onIceGatheringState = (s) {
      if (s == RTCIceGatheringState.RTCIceGatheringStateComplete && !done.isCompleted) done.complete();
    };
    await pc!.setLocalDescription(d);
    await done.future.timeout(const Duration(seconds: 4), onTimeout: () {});
    return (await pc!.getLocalDescription())!.sdp!;
  }

  Future<void> start() async {
    try {
      await setup();
      final offer = await local(await pc!.createOffer());
      if (!mounted) return;
      final row = await db.from('calls').insert({'callee': widget.other['id'], 'offer': offer}).select('id').single();
      id = row['id'];
      if (mounted) watch();
    } catch (e) {
      fail(e);
    }
  }

  Future<void> accept() async {
    setState(() {
      answered = true;
      label = tr('جارٍ الربط...');
    });
    try {
      await setup();
      await pc!.setRemoteDescription(RTCSessionDescription(widget.incoming!['offer'], 'offer'));
      final answer = await local(await pc!.createAnswer());
      await db.from('calls').update({'answer': answer, 'status': 'accepted'}).eq('id', id!);
    } catch (e) {
      fail(e);
    }
  }

  void watch() {
    sub = db.from('calls').stream(primaryKey: ['id']).eq('id', id!).listen((rows) async {
      if (rows.isEmpty || !mounted) return;
      final c = rows.first;
      if (c['status'] == 'ended') {
        over = true;
        Navigator.pop(context);
      } else if (widget.incoming == null && c['answer'] != null && !answered) {
        answered = true;
        await pc!.setRemoteDescription(RTCSessionDescription(c['answer'], 'answer'));
      }
    });
  }

  void fail(Object e) {
    if (!mounted) return;
    toast(context, tr('تعذرت المكالمة: {0}', [e]));
    end();
  }

  void end() {
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _busy = false;
    timeout?.cancel();
    sub?.cancel();
    if (id != null && !over) {
      db.from('calls').update({'status': 'ended'}).eq('id', id!).then((_) {}, onError: (_) {});
    }
    for (final t in mic?.getTracks() ?? <MediaStreamTrack>[]) {
      t.stop();
    }
    pc?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Transform.scale(scale: 2.5, child: Avatar(widget.other)),
            const SizedBox(height: 48),
            Text(widget.other['name'], style: Theme.of(context).textTheme.headlineSmall),
            Text(label),
            const SizedBox(height: 40),
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (widget.incoming != null && !answered)
                IconButton.filled(
                    iconSize: 36,
                    style: IconButton.styleFrom(backgroundColor: Colors.green),
                    icon: const Icon(Icons.call),
                    onPressed: accept),
              if (answered)
                IconButton.filledTonal(
                    iconSize: 36,
                    icon: Icon(muted ? Icons.mic_off : Icons.mic),
                    onPressed: () {
                      setState(() => muted = !muted);
                      for (final t in mic?.getAudioTracks() ?? <MediaStreamTrack>[]) {
                        t.enabled = !muted;
                      }
                    }),
              const SizedBox(width: 24),
              IconButton.filled(
                  iconSize: 36,
                  style: IconButton.styleFrom(backgroundColor: Colors.red),
                  icon: const Icon(Icons.call_end),
                  onPressed: end),
            ]),
          ]),
        ),
      );
}
