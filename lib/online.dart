import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';

/// One shared presence channel for the whole app.
class OnlineTracker with WidgetsBindingObserver {
  final ids = ValueNotifier<Set<String>>({});
  RealtimeChannel? _ch;
  bool _subscribed = false;

  String get _me => supabase.auth.currentUser?.id ?? '';

  bool isOnline(String? id) => id != null && ids.value.contains(id);

  Future<void> start() async {
    if (_ch != null || _me.isEmpty) return;
    WidgetsBinding.instance.addObserver(this);
    final ch = supabase.channel(
      'online-users',
      opts: RealtimeChannelConfig(key: _me),
    );
    _ch = ch;
    ch
        .onPresenceSync((_) => _refresh())
        .onPresenceJoin((_) => _refresh())
        .onPresenceLeave((_) => _refresh());
    ch.subscribe((status, error) async {
      if (_ch != ch) return;
      if (status == RealtimeSubscribeStatus.subscribed) {
        _subscribed = true;
        await _track();
        _refresh();
      } else if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        _subscribed = false;
        ids.value = {};
      }
    });
  }

  Future<void> _track() async {
    try {
      await _ch?.track({
        'user_id': _me,
        'online_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Online track error: $e');
    }
  }

  void _refresh() {
    final ch = _ch;
    if (ch == null) return;
    try {
      final next = <String>{};
      final dynamic states = ch.presenceState();
      for (final dynamic entry in states) {
        for (final dynamic p in entry.presences) {
          final uid = p.payload['user_id']?.toString();
          if (uid != null && uid.isNotEmpty) next.add(uid);
        }
      }
      ids.value = next;
    } catch (e) {
      debugPrint('Online refresh error: $e');
    }
  }

  // Go offline when the app is in the background, back online on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    final ch = _ch;
    if (ch == null || !_subscribed) return;
    if (s == AppLifecycleState.resumed) {
      _track();
    } else if (s == AppLifecycleState.paused) {
      try {
        ch.untrack();
      } catch (_) {}
    }
  }

  Future<void> stop() async {
    WidgetsBinding.instance.removeObserver(this);
    final ch = _ch;
    _ch = null;
    _subscribed = false;
    ids.value = {};
    if (ch != null) {
      try {
        await supabase.removeChannel(ch);
      } catch (_) {}
    }
  }
}

final onlineTracker = OnlineTracker();

/// Green dot. Shows nothing if the user is offline.
class OnlineDot extends StatelessWidget {
  final String? userId;
  final double size;
  const OnlineDot({super.key, required this.userId, this.size = 14});

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).colorScheme.surface;
    return ValueListenableBuilder<Set<String>>(
      valueListenable: onlineTracker.ids,
      builder: (_, set, __) {
        if (userId == null || !set.contains(userId)) {
          return const SizedBox.shrink();
        }
        return Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: const Color(0xFF31A24C),
            shape: BoxShape.circle,
            border: Border.all(color: bg, width: size * 0.18),
          ),
        );
      },
    );
  }
}

/// Wrap ANY avatar with this to get the green dot at the bottom right.
class OnlineBadge extends StatelessWidget {
  final String? userId;
  final Widget child;
  final double size;
  const OnlineBadge(
      {super.key, required this.userId, required this.child, this.size = 14});

  @override
  Widget build(BuildContext context) {
    return Stack(clipBehavior: Clip.none, children: [
      child,
      Positioned(
        right: 0,
        bottom: 0,
        child: OnlineDot(userId: userId, size: size),
      ),
    ]);
  }
}

/// Small text label, e.g. under a name in a chat header.
class OnlineLabel extends StatelessWidget {
  final String? userId;
  const OnlineLabel({super.key, required this.userId});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<String>>(
      valueListenable: onlineTracker.ids,
      builder: (_, set, __) {
        final on = userId != null && set.contains(userId);
        return Text(on ? 'Online' : '',
            style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF31A24C),
                fontWeight: FontWeight.w600));
      },
    );
  }
}
