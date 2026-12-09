import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'chat_media.dart';

Future<Map<String, dynamic>> sendVoice(
    String conversationId, String file, int secs, String cols) async {
  final bytes = await File(file).readAsBytes();
  final me = supabase.auth.currentUser!.id;
  final path =
      '$conversationId/${DateTime.now().millisecondsSinceEpoch}_voice.m4a';
  await supabase.storage.from('chat-media').uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: 'audio/mp4'),
      );
  final row = await supabase
      .from('messages')
      .insert({
        'conversation_id': conversationId,
        'sender_id': me,
        'body': '🎤 Voice note',
        'media_path': path,
        'media_type': 'file',
        'media_name': 'voice.m4a',
        'media_size': secs,
      })
      .select(cols)
      .single();
  return row;
}

String _fmt(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

class VoiceRecorderBar extends StatefulWidget {
  final void Function(String file, int secs) onDone;
  final VoidCallback onCancel;
  const VoiceRecorderBar(
      {super.key, required this.onDone, required this.onCancel});
  @override
  State<VoiceRecorderBar> createState() => _VoiceRecorderBarState();
}

class _VoiceRecorderBarState extends State<VoiceRecorderBar> {
  final rec = AudioRecorder();
  Timer? timer;
  int secs = 0;
  bool finished = false;
  StreamSubscription<Amplitude>? ampSub;
  final List<double> levels = [];

  @override
  void initState() {
    super.initState();
    begin();
  }

  void say(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> begin() async {
    try {
      if (!await rec.hasPermission()) {
        say('Microphone permission is needed.');
        widget.onCancel();
        return;
      }
      final p =
          '${Directory.systemTemp.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await rec.start(const RecordConfig(encoder: AudioEncoder.aacLc),
          path: p);
      ampSub = rec
          .onAmplitudeChanged(const Duration(milliseconds: 100))
          .listen((a) {
        final v = ((a.current + 50) / 50).clamp(0.0, 1.0).toDouble();
        if (!mounted) return;
        setState(() {
          levels.add(v);
          if (levels.length > 36) levels.removeAt(0);
        });
      });
      timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => secs++);
      });
    } catch (e) {
      say('Could not record: $e');
      widget.onCancel();
    }
  }

  Future<void> finish(bool send) async {
    if (finished) return;
    finished = true;
    ampSub?.cancel();
    timer?.cancel();
    String? p;
    try {
      p = await rec.stop();
    } catch (_) {}
    if (!send || p == null || secs < 1) {
      widget.onCancel();
      return;
    }
    widget.onDone(p, secs);
  }

  @override
  void dispose() {
    ampSub?.cancel();
    timer?.cancel();
    rec.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Row(children: [
        IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.delete_outline),
          onPressed: () => finish(false),
        ),
        const Icon(Icons.fiber_manual_record, color: Colors.red, size: 14),
        const SizedBox(width: 6),
        Text(_fmt(secs), style: const TextStyle(fontSize: 16)),
        Expanded(
          child: SizedBox(
            height: 40,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (final v in levels)
                  Container(
                    width: 3,
                    height: 4 + v * 32,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                        color: const Color(0xFF00A884),
                        borderRadius: BorderRadius.circular(2)),
                  ),
              ],
            ),
          ),
        ),
        IconButton.filled(
          style: IconButton.styleFrom(
              backgroundColor: const Color(0xFF1DAA61),
              foregroundColor: Colors.white,
              minimumSize: const Size(52, 52)),
          tooltip: 'Send',
          icon: const Icon(Icons.send),
          onPressed: () => finish(true),
        ),
      ]),
    );
  }
}

class VoicePlayer extends StatefulWidget {
  final String? path;
  final int seconds;
  const VoicePlayer({super.key, this.path, required this.seconds});
  @override
  State<VoicePlayer> createState() => _VoicePlayerState();
}

class _VoicePlayerState extends State<VoicePlayer> {
  AudioPlayer? player;
  UrlSource? src;
  bool playing = false, loading = false, completed = false;
  Duration pos = Duration.zero;
  final List<StreamSubscription> subs = [];

  Future<void> toggle() async {
    final p = widget.path;
    if (p == null || loading) return;
    if (player == null) {
      setState(() => loading = true);
      final url = await mediaUrl(p);
      if (url == null) {
        if (mounted) {
          setState(() => loading = false);
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not play the voice note.')));
        }
        return;
      }
      final pl = AudioPlayer();
      player = pl;
      src = UrlSource(url);
      subs.add(pl.onPlayerStateChanged.listen((st) {
        if (mounted) {
          setState(() {
            playing = st == PlayerState.playing;
            if (playing) completed = false;
          });
        }
      }));
      subs.add(pl.onPositionChanged.listen((d) {
        if (mounted) setState(() => pos = d);
      }));
      subs.add(pl.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            completed = true;
            playing = false;
            pos = Duration.zero;
          });
        }
      }));
      await pl.play(src!);
      if (mounted) setState(() => loading = false);
      return;
    }
    if (playing) {
      await player!.pause();
    } else if (completed) {
      await player!.play(src!);
    } else {
      await player!.resume();
    }
  }

  @override
  void dispose() {
    for (final s in subs) {
      s.cancel();
    }
    player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.seconds <= 0 ? 1 : widget.seconds;
    final frac = (pos.inMilliseconds / (total * 1000)).clamp(0.0, 1.0);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      loading
          ? const SizedBox(
              width: 48,
              height: 48,
              child: Padding(
                  padding: EdgeInsets.all(14),
                  child: CircularProgressIndicator(strokeWidth: 2)))
          : IconButton(
              icon: Icon(playing ? Icons.pause : Icons.play_arrow, size: 30),
              onPressed: widget.path == null ? null : toggle,
            ),
      SizedBox(
        width: 110,
        height: 30,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (var i = 0; i < 28; i++)
                  Container(
                    width: 2.5,
                    height: 5 + ((i * 7 + 3) % 11) * 2.0,
                    decoration: BoxDecoration(
                        color: (i / 28) <= frac
                            ? const Color(0xFF1DAA61)
                            : Colors.grey,
                        borderRadius: BorderRadius.circular(2)),
                  ),
              ],
            ),
            Positioned(
              left: frac * 100,
              child: Container(
                width: 11,
                height: 11,
                decoration: const BoxDecoration(
                    color: Color(0xFF1DAA61), shape: BoxShape.circle),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      Text(_fmt(playing || pos > Duration.zero ? pos.inSeconds : widget.seconds),
          style: const TextStyle(fontSize: 12)),
      const SizedBox(width: 4),
    ]);
  }
}
