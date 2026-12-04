
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../common.dart';

class ChatPresence extends ChangeNotifier {
  final String conversationId;

  ChatPresence({
    required this.conversationId,
  });

  RealtimeChannel? _channel;
  Timer? _heartbeat;

  bool _connected = false;
  bool _otherOnline = false;
  bool _disposed = false;

  bool get isConnected => _connected;
  bool get otherOnline => _otherOnline;

  String get userId =>
      supabase.auth.currentUser?.id ?? '';

  String get _presenceKey => userId;

  Future<void> connect() async {
    if (_disposed || userId.isEmpty || _channel != null) {
      return;
    }

    _channel = supabase.channel(
      'chat-presence-$conversationId',
      opts: const RealtimeChannelConfig(
        presence: PresenceConfig(
          key: '',
        ),
      ),
    );

    _channel!
        .onPresenceSync((payload) {
          _updatePresence();
        })
        .onPresenceJoin((payload) {
          _updatePresence();
        })
        .onPresenceLeave((payload) {
          _updatePresence();
        });

    _channel!.subscribe((status, error) async {
      if (_disposed) return;

      if (status == RealtimeSubscribeStatus.subscribed) {
        try {
          await _channel!.track({
            'user_id': userId,
            'online_at': DateTime.now().toUtc().toIso8601String(),
          });

          _connected = true;
          _updatePresence();
          notifyListeners();

          _heartbeat?.cancel();
          _heartbeat = Timer.periodic(
            const Duration(seconds: 30),
            (_) => _refreshPresence(),
          );
        } catch (e) {
          debugPrint('Presence tracking error: $e');
        }
      }
    });
  }

  Future<void> _refreshPresence() async {
    if (_disposed || !_connected || _channel == null) {
      return;
    }

    try {
      await _channel!.track({
        'user_id': userId,
        'online_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('Presence refresh error: $e');
    }
  }

  void _updatePresence() {
    if (_disposed || _channel == null) return;

    final state = _channel!.presenceState();

    var found = false;

    for (final entry in state) {
      for (final presence in entry.presences) {
        final id = presence.payload['user_id'];

        if (id != null && id.toString() != userId) {
          found = true;
          break;
        }
      }

      if (found) break;
    }

    if (_otherOnline != found) {
      _otherOnline = found;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    _heartbeat?.cancel();
    _heartbeat = null;

    final current = _channel;
    _channel = null;

    _connected = false;
    _otherOnline = false;

    if (current != null) {
      try {
        await supabase.removeChannel(current);
      } catch (e) {
        debugPrint('Presence disconnect error: $e');
      }
    }

    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _heartbeat?.cancel();

    final current = _channel;
    _channel = null;

    if (current != null) {
      supabase.removeChannel(current);
    }

    super.dispose();
  }
}
