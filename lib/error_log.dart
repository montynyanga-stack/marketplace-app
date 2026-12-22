import 'dart:ui' show PlatformDispatcher;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'common.dart';

int _sent = 0;

String _cut(String s, int n) => s.length <= n ? s : s.substring(0, n);

/// Saves a crash to the error_logs table so problems are easy to find.
/// Never throws, and sends at most 10 per app session.
Future<void> logError(Object e, StackTrace? s) async {
  if (_sent >= 10) return;
  _sent++;
  try {
    await supabase.from('error_logs').insert({
      'user_id': supabase.auth.currentUser?.id,
      'message': _cut('$e', 900),
      'stack': s == null ? null : _cut('$s', 3500),
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
    });
  } catch (_) {}
}

/// Call once at start-up: logs errors and shows a friendly message in place
/// of a broken widget (release builds only).
void installErrorHandling() {
  final prev = FlutterError.onError;
  FlutterError.onError = (details) {
    if (prev != null) {
      prev(details);
    } else {
      FlutterError.presentError(details);
    }
    logError(details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    logError(error, stack);
    return true;
  };
  final old = ErrorWidget.builder;
  ErrorWidget.builder =
      (details) => kReleaseMode ? const _FriendlyError() : old(details);
}

class _FriendlyError extends StatelessWidget {
  const _FriendlyError();

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: Colors.transparent,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(LucideIcons.refreshCw, size: 28, color: Color(0xFF777777)),
              SizedBox(height: 10),
              Text(
                'Something went wrong here.\nGo back and try again.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: Color(0xFF555555)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
