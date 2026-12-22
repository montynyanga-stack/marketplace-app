import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'chat_media.dart';
import 'chat.dart';
import 'design.dart';

const _blue = Color(0xFF34B7F1);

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
          icon: const Icon(LucideIcons.trash2),
          onPressed: () => finish(false),
        ),
        Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
                color: context.sv.error, shape: BoxShape.circle)),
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
                        color: context.sv.brandPrimary,
                        borderRadius: BorderRadius.circular(2)),
                  ),
              ],
            ),
          ),
        ),
        IconButton.filled(
          style: IconButton.styleFrom(
              backgroundColor: context.sv.brandPrimary,
              foregroundColor: context.sv.surface,
              minimumSize: const Size(46, 46)),
          tooltip: 'Send',
          icon: const Icon(LucideIcons.send),
          onPressed: () => finish(true),
        ),
      ]),
    );
  }
}

class VoicePlayer extends StatefulWidget {
  final String? path;
  final int seconds;
  final String who;
  final String? uid;
  const VoicePlayer(
      {super.key,
      this.path,
      required this.seconds,
      this.who = '?',
      this.uid});
  @override
  State<VoicePlayer> createState() => _VoicePlayerState();
}

class _VoicePlayerState extends State<VoicePlayer> {
  AudioPlayer? player;
  UrlSource? src;
  bool playing = false, loading = false, completed = false, played = false;
  Duration pos = Duration.zero;
  final List<StreamSubscription> subs = [];

  @override
  void initState() {
    super.initState();
    loadPlayed();
  }

  Future<void> loadPlayed() async {
    try {
      final p = widget.path;
      if (p == null) return;
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('played_voice') ?? [];
      if (list.contains(p) && mounted) setState(() => played = true);
    } catch (_) {}
  }

  Future<void> markPlayed() async {
    if (played) return;
    if (mounted) setState(() => played = true);
    try {
      final p = widget.path;
      if (p == null) return;
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList('played_voice') ?? [];
      if (!list.contains(p)) {
        list.add(p);
        await prefs.setStringList('played_voice', list);
      }
    } catch (_) {}
  }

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
      markPlayed();
      await pl.play(src!);
      if (mounted) setState(() => loading = false);
      return;
    }
    markPlayed();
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

  Widget face() {
    final letter =
        widget.who.trim().isEmpty ? '?' : widget.who.trim()[0].toUpperCase();
    return SizedBox(
      width: 50,
      height: 46,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned(
          left: 0,
          top: 0,
          child: CircleAvatar(
            radius: 21,
            backgroundColor: const Color(0xFFF3D9BC),
            backgroundImage: photoOf(widget.uid) == null
                ? null
                : NetworkImage(photoOf(widget.uid)!),
            child: photoOf(widget.uid) != null
                ? null
                : Text(letter,
                    style: const TextStyle(
                        fontSize: 18, color: Color(0xFF6B3A1E))),
          ),
        ),
        const Positioned(
          right: 0,
          bottom: 0,
          child: Icon(LucideIcons.mic, size: 22, color: _blue),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.seconds <= 0 ? 1 : widget.seconds;
    final frac =
        (pos.inMilliseconds / (total * 1000)).clamp(0.0, 1.0).toDouble();
    const w = 140.0;
    const ball = 12.0;
    final ballColor = played ? _blue : context.sv.brandPrimary;
    final shown =
        (playing || pos > Duration.zero) ? pos.inSeconds : widget.seconds;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      face(),
      const SizedBox(width: 2),
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: loading
                    ? const Padding(
                        padding: EdgeInsets.all(9),
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: playing ? 'Pause' : 'Play',
                        icon: Icon(playing ? LucideIcons.pause : LucideIcons.play,
                            size: 28),
                        onPressed: widget.path == null ? null : toggle,
                      ),
              ),
              SizedBox(
                width: w,
                height: 36,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        for (var i = 0; i < 34; i++)
                          Container(
                            width: 2.5,
                            height: 6 + ((i * 7 + 3) % 11) * 1.8,
                            decoration: BoxDecoration(
                                color: (i / 34) < frac
                                    ? ballColor
                                    : Colors.grey.shade400,
                                borderRadius: BorderRadius.circular(2)),
                          ),
                      ],
                    ),
                    Positioned(
                      left: frac * (w - ball),
                      child: Container(
                        width: ball,
                        height: ball,
                        decoration: BoxDecoration(
                            color: ballColor, shape: BoxShape.circle),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 46),
            child: Text(_fmt(shown), style: const TextStyle(fontSize: 12)),
          ),
        ],
      ),
      const SizedBox(width: 6),
    ]);
  }
}
