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

const _blue = Color(0xFF53BDEB);
const _grey = Color(0xFF667781);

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
  final Widget? trailing;
  const VoicePlayer(
      {super.key,
      this.path,
      required this.seconds,
      this.who = '?',
      this.uid,
      this.trailing});
  @override
  State<VoicePlayer> createState() => _VoicePlayerState();
}

class _VoicePlayerState extends State<VoicePlayer> {
  AudioPlayer? player;
  UrlSource? src;
  bool playing = false, loading = false, completed = false, played = false;
  Duration pos = Duration.zero;
  double speed = 1;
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
      await pl.setPlaybackRate(speed);
      if (mounted) setState(() => loading = false);
      return;
    }
    markPlayed();
    if (playing) {
      await player!.pause();
    } else if (completed) {
      await player!.play(src!);
      await player!.setPlaybackRate(speed);
    } else {
      await player!.resume();
    }
  }

  Future<void> cycleSpeed() async {
    final next = speed == 1 ? 1.5 : (speed == 1.5 ? 2.0 : 1.0);
    setState(() => speed = next);
    await player?.setPlaybackRate(next);
  }

  Future<void> seek(double f) async {
    if (player == null || completed) await toggle();
    final to = Duration(
        milliseconds: (f.clamp(0.0, 1.0) * widget.seconds * 1000).round());
    try {
      await player?.seek(to);
      if (mounted) setState(() => pos = to);
    } catch (_) {}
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
    final photo = photoOf(widget.uid);
    return SizedBox(
      width: 46,
      height: 44,
      child: Stack(clipBehavior: Clip.none, children: [
        CircleAvatar(
          radius: 21,
          backgroundColor: const Color(0xFFDFE5E7),
          backgroundImage: photo == null ? null : NetworkImage(photo),
          child: photo != null
              ? null
              : Text(letter,
                  style:
                      const TextStyle(fontSize: 18, color: Color(0xFF54656F))),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: Icon(LucideIcons.mic,
              size: 18, color: played ? _blue : _grey),
        ),
      ]),
    );
  }

  Widget speedPill() => SizedBox(
        width: 46,
        height: 44,
        child: Center(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: cycleSpeed,
            child: Container(
              width: 44,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: const Color(0x99000000),
                  borderRadius: BorderRadius.circular(16)),
              child: Text(
                  '${speed == 1.5 ? '1.5' : speed.round().toString()}×',
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.white)),
            ),
          ),
        ),
      );

  Widget waveform(double frac) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      final count = (w / 4.5).floor();
      const ball = 11.0;
      // No loudness data is stored, so the bar shape is derived from the path.
      final seed = (widget.path ?? '').hashCode & 0xffff;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => seek(d.localPosition.dx / w),
        onHorizontalDragUpdate: (d) => seek(d.localPosition.dx / w),
        child: SizedBox(
          height: 28,
          child: Stack(alignment: Alignment.centerLeft, children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < count; i++)
                  Container(
                    width: 2.5,
                    height: 5 + ((i * 7 + seed + i * i) % 11) * 1.9,
                    decoration: BoxDecoration(
                        color: (i / count) < frac
                            ? _grey
                            : const Color(0xFFAFCBB0),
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
                    color: played ? _blue : _grey, shape: BoxShape.circle),
              ),
            ),
          ]),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.seconds <= 0 ? 1 : widget.seconds;
    final frac =
        (pos.inMilliseconds / (total * 1000)).clamp(0.0, 1.0).toDouble();
    final shown =
        (playing || pos > Duration.zero) ? pos.inSeconds : widget.seconds;
    final screen = MediaQuery.sizeOf(context).width;
    return SizedBox(
      width: screen * .8 - 16 < 260 ? screen * .8 - 16 : 260.0,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        playing ? speedPill() : face(),
        const SizedBox(width: 6),
        SizedBox(
          width: 36,
          height: 44,
          child: loading
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  child: CircularProgressIndicator(strokeWidth: 2))
              : IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: playing ? 'Pause' : 'Play',
                  icon: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 34,
                      color: _grey),
                  onPressed: widget.path == null ? null : toggle,
                ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 8),
            waveform(frac),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_fmt(shown),
                    style: const TextStyle(fontSize: 11, color: _grey)),
                if (widget.trailing != null) widget.trailing!,
              ],
            ),
          ]),
        ),
      ]),
    );
  }
}
