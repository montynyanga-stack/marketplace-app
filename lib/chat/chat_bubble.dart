
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';

import 'chat_helpers.dart';

class ChatBubble extends StatelessWidget {
  final Map<String, dynamic> message;
  final bool isMine;
  final bool failed;
  final bool tail;
  final VoidCallback? onRetry;

  const ChatBubble({
    super.key,
    required this.message,
    required this.isMine,
    this.failed = false,
    this.tail = true,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final body = (message['body'] ?? '').toString();
    final createdAt = at(message);
    final readAt = message['read_at'];

    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    final bubbleColor = failed
        ? (dark ? Colors.red.shade900 : Colors.red.shade50)
        : isMine
            ? (dark
                ? const Color(0xFF075E54)
                : const Color(0xFFD9FDD3))
            : (dark
                ? const Color(0xFF202C33)
                : Colors.white);

    final textColor = dark
        ? Colors.white
        : const Color(0xFF111B21);

    return Align(
      alignment:
          isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () async {
          await Clipboard.setData(
            ClipboardData(text: body),
          );

          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Message copied'),
                duration: Duration(seconds: 1),
              ),
            );
          }
        },
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          margin: EdgeInsets.only(
            left: isMine ? 48 : 8,
            right: isMine ? 8 : 48,
            top: 3,
            bottom: tail ? 7 : 2,
          ),
          padding: const EdgeInsets.fromLTRB(11, 7, 9, 6),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(12),
              topRight: const Radius.circular(12),
              bottomLeft: Radius.circular(
                isMine ? 12 : (tail ? 3 : 12),
              ),
              bottomRight: Radius.circular(
                isMine ? (tail ? 3 : 12) : 12,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  body,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 15.5,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (failed)
                    GestureDetector(
                      onTap: onRetry,
                      child: const Text(
                        'Tap to retry',
                        style: TextStyle(
                          color: Colors.red,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else ...[
                    Text(
                      clock(createdAt),
                      style: TextStyle(
                        color: dark
                            ? Colors.white60
                            : Colors.black54,
                        fontSize: 10.5,
                      ),
                    ),
                    if (isMine) ...[
                      const SizedBox(width: 4),
                      Icon(
                        readAt != null
                            ? LucideIcons.checkCheck
                            : LucideIcons.check,
                        size: 16,
                        color: readAt != null
                            ? tickBlue
                            : (dark
                                ? Colors.white60
                                : Colors.black45),
                      ),
                    ],
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
