
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../common.dart';

class ChatPresence extends ChangeNotifier {
  final String conversationId;

  ChatPresence({
    required this.conversationId,
  });

  RealtimeChannel? _channel;

  bool _connected = false;
  bool _otherOnline = false;
  bool _disposed = false;

  bool get isConnected => _connected;

  bool get otherOnline => _otherOnline;

  String get userId =>
      supabase.auth.currentUser?.id ?? '';

  Future<void> connect() async {
    if (_disposed || userId.isEmpty || _channel != null) {
      return;
    }

    final channel = supabase.channel(
      'chat-presence-$conversationId',
      opts: RealtimeChannelConfig(
        key: userId,
      ),
    );

    _channel = channel;

    channel
        .onPresenceSync((payload) {
          _updatePresence();
        })
        .onPresenceJoin((payload) {
          _updatePresence();
        })
        .onPresenceLeave((payload) {
          _updatePresence();
        });

    channel.subscribe((status, error) async {
      if (_disposed || _channel != channel) return;

      if (status == RealtimeSubscribeStatus.subscribed) {
        try {
          await channel.track({
            'user_id': userId,
            'online_at':
                DateTime.now().toUtc().toIso8601String(),
          });

          if (_disposed || _channel != channel) return;

          _connected = true;
          _updatePresence();
          notifyListeners();
        } catch (e) {
          debugPrint('Presence tracking error: $e');
        }
      } else if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        _connected = false;
        _otherOnline = false;
        notifyListeners();

        debugPrint('Presence connection error: $error');
      }
    });
  }

  void _updatePresence() {
    if (_disposed || _channel == null) return;

    try {
      final dynamic states = _channel!.presenceState();

      bool found = false;

      for (final dynamic entry in states) {
        final dynamic presences = entry.presences;

        for (final dynamic presence in presences) {
          final dynamic payload = presence.payload;

          final otherUserId =
              payload['user_id']?.toString();

          if (otherUserId != null &&
              otherUserId.isNotEmpty &&
              otherUserId != userId) {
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
    } catch (e) {
      debugPrint('Presence update error: $e');
    }
  }

  Future<void> disconnect() async {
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

    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;

    final current = _channel;
    _channel = null;

    if (current != null) {
      supabase.removeChannel(current);
    }

    super.dispose();
  }
}
