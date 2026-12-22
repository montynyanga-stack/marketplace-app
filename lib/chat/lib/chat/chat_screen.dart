
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../common.dart';
import 'chat_helpers.dart';
import 'chat_bubble.dart';
import 'chat_presence.dart';

class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String title;

  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.title,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController =
      TextEditingController();

  final ScrollController _scrollController =
      ScrollController();

  final Map<String, Map<String, dynamic>> _messages = {};

  RealtimeChannel? _messageChannel;
  late final ChatPresence _presence;

  bool _loading = true;
  bool _loadingOlder = false;
  bool _hasMore = true;
  bool _sending = false;

  String _displayName = '';
  String? _listingTitle;
  String? _error;

  static const int _pageSize = 50;

  String get _myId =>
      supabase.auth.currentUser?.id ?? '';

  List<Map<String, dynamic>> get _sortedMessages {
    final result = _messages.values.toList();

    result.sort((a, b) {
      final first = at(a);
      final second = at(b);
      return first.compareTo(second);
    });

    return result;
  }

  @override
  void initState() {
    super.initState();

    _displayName = widget.title;

    _presence = ChatPresence(
      conversationId: widget.conversationId,
    );

    _presence.addListener(_presenceChanged);
    _presence.connect();

    _scrollController.addListener(_handleScroll);

    _loadHeader();
    _connectMessages();
    _loadMessages();
  }

  void _presenceChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadHeader() async {
    try {
      final conversation = await supabase
          .from('conversations')
          .select('buyer_id, seller_id, listings(title)')
          .eq('id', widget.conversationId)
          .maybeSingle();

      if (conversation == null || !mounted) return;

      final personId = otherId(conversation);

      if (personId != null) {
        final names = await loadNames([personId]);

        if (mounted && names[personId] != null) {
          setState(() {
            _displayName = names[personId]!;
          });
        }
      }

      final listing = conversation['listings'];

      if (listing is Map && mounted) {
        setState(() {
          _listingTitle = listing['title']?.toString();
        });
      }
    } catch (e) {
      debugPrint('Chat header error: $e');
    }
  }

  void _connectMessages() {
    _messageChannel = supabase
        .channel('chat-${widget.conversationId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: widget.conversationId,
          ),
          callback: (payload) {
            final row = Map<String, dynamic>.from(
              payload.newRecord,
            );

            _addMessage(row);
            _markRead();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: widget.conversationId,
          ),
          callback: (payload) {
            final row = Map<String, dynamic>.from(
              payload.newRecord,
            );

            _addMessage(row);
          },
        )
        .subscribe((status, error) {
          if (status == RealtimeSubscribeStatus.subscribed) {
            _loadMessages();
          }

          if (error != null) {
            debugPrint('Chat realtime error: $error');
          }
        });
  }

  void _addMessage(Map<String, dynamic> message) {
    if (!mounted) return;

    final id = message['id']?.toString();

    if (id == null) return;

    setState(() {
      _messages[id] = message;
    });
  }

  Future<void> _loadMessages({
    bool older = false,
  }) async {
    if (!mounted) return;
    if (older && (_loadingOlder || !_hasMore)) return;

    if (older) {
      setState(() {
        _loadingOlder = true;
      });
    } else if (_messages.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      var query = supabase
          .from('messages')
          .select(msgCols)
          .eq('conversation_id', widget.conversationId);

      if (older && _messages.isNotEmpty) {
        final sorted = _sortedMessages;

        final oldest = sorted.first;

        query = query.lt(
          'created_at',
          DateTime.parse(
            oldest['created_at'].toString(),
          ).toUtc().toIso8601String(),
        );
      }

      final rows = await query
          .order('created_at', ascending: false)
          .limit(_pageSize);

      if (!mounted) return;

      final loaded = List<Map<String, dynamic>>.from(
        rows,
      );

      setState(() {
        for (final row in loaded) {
          final id = row['id'].toString();
          _messages[id] = row;
        }

        _hasMore = loaded.length == _pageSize;
        _loading = false;
        _loadingOlder = false;
        _error = null;
      });

      _markRead();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        _loadingOlder = false;
        _error = friendlyError(e);
      });

      debugPrint('Load messages error: $e');
    }
  }

  Future<void> _markRead() async {
    try {
      await supabase.rpc(
        'mark_conversation_read',
        params: {
          'p_conversation': widget.conversationId,
        },
      );
    } catch (e) {
      debugPrint('Mark read error: $e');
    }
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;

    if (_scrollController.position.extentAfter < 200 &&
        _hasMore &&
        !_loadingOlder &&
        !_loading) {
      _loadMessages(older: true);
    }
  }

  Future<void> _sendMessage({
    String? retryId,
  }) async {
    if (_sending) return;

    final text = retryId == null
        ? _messageController.text.trim()
        : (_messages[retryId]?['body'] ?? '')
            .toString()
            .trim();

    if (text.isEmpty || _myId.isEmpty) return;

    if (retryId == null) {
      _messageController.clear();
    }

    final localId = retryId ??
        'local-${DateTime.now().microsecondsSinceEpoch}';

    final optimisticMessage = <String, dynamic>{
      'id': localId,
      'sender_id': _myId,
      'body': text,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'read_at': null,
      'state': 'sending',
    };

    setState(() {
      _sending = true;
      _messages[localId] = optimisticMessage;
    });

    try {
      final response = await supabase
          .from('messages')
          .insert({
            'conversation_id': widget.conversationId,
            'sender_id': _myId,
            'body': text,
          })
          .select(msgCols)
          .single();

      if (!mounted) return;

      final savedMessage = Map<String, dynamic>.from(
        response,
      );

      setState(() {
        _messages.remove(localId);
        _messages[savedMessage['id'].toString()] =
            savedMessage;
      });

      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        final failed = _messages[localId];

        if (failed != null) {
          failed['state'] = 'failed';
        }

        _error = friendlyError(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;

      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Widget _buildStatus() {
    final online = _presence.otherOnline;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: online ? Colors.green : Colors.grey,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          online ? 'Online' : 'Offline',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context)
                .colorScheme
                .onSurface
                .withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }

  Widget _buildMessageList() {
    final messages = _sortedMessages;

    if (_loading && messages.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_error != null && messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.wifiOff,
                size: 42,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _loadMessages,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    if (messages.isEmpty) {
      return const Center(
        child: Text(
          'No messages yet.\nStart the conversation!',
          textAlign: TextAlign.center,
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      reverse: true,
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 12,
      ),
      itemCount: messages.length + (_loadingOlder ? 1 : 0),
      itemBuilder: (context, index) {
        if (_loadingOlder && index == messages.length) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        final messageIndex = messages.length - 1 - index;
        final message = messages[messageIndex];

        final mine = message['sender_id'] == _myId;
        final state = message['state'];

        bool tail = true;

        if (messageIndex + 1 < messages.length) {
          tail = messages[messageIndex + 1]['sender_id'] !=
              message['sender_id'];
        }

        final currentDate = at(message);

        final showDate = messageIndex == 0 ||
            day(at(messages[messageIndex - 1])) !=
                day(currentDate);

        return Column(
          children: [
            if (showDate)
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    day(currentDate),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ),
            ChatBubble(
              message: message,
              isMine: mine,
              failed: state == 'failed',
              tail: tail,
              onRetry: state == 'failed'
                  ? () => _sendMessage(retryId: message['id'].toString())
                  : null,
            ),
          ],
        );
      },
    );
  }

  Widget _buildComposer() {
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          border: Border(
            top: BorderSide(
              color: theme.dividerColor.withValues(alpha: 0.3),
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: TextField(
                  controller: _messageController,
                  minLines: 1,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Type a message...',
                    border: InputBorder.none,
                  ),
                  onSubmitted: (_) => _sendMessage(),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: theme.colorScheme.primary,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _sending ? null : _sendMessage,
                child: Padding(
                  padding: const EdgeInsets.all(13),
                  child: _sending
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          LucideIcons.send,
                          color: Colors.white,
                          size: 20,
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            avatar(_displayName),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16),
                  ),
                  _buildStatus(),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_listingTitle != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 9,
              ),
              color: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest,
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.shoppingBag,
                    size: 17,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _listingTitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _buildMessageList(),
          ),
          _buildComposer(),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.removeListener(_handleScroll);
    _scrollController.dispose();

    _presence.removeListener(_presenceChanged);
    _presence.dispose();

    if (_messageChannel != null) {
      supabase.removeChannel(_messageChannel!);
    }

    super.dispose();
  }
}
