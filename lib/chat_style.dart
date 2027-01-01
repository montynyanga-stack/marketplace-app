import 'package:flutter/material.dart';
import 'design.dart';
import 'main.dart' show buildTheme;

// The chat screen has its own fixed light palette, whatever the app theme is.
const chatInk = Color(0xFF111B21);
const chatIcon = Color(0xFF1F2C33);
const chatGrey = Color(0xFF667781);
const chatGreen = Color(0xFF1DAB61);
const chatSent = Color(0xFFD8FDD2);

const chatColors = SvColors(
  brandPrimary: chatGreen,
  brandDeep: Color(0xFF0B6B45),
  brandAccent: chatGreen,
  surface: Colors.white,
  surfaceRaised: Colors.white,
  surfaceSubtle: Color(0xFFF0F2F5),
  textPrimary: chatInk,
  textSecondary: chatGrey,
  textMuted: chatGrey,
  borderSubtle: Color(0xFFE9EDEF),
  divider: Color(0xFFE9EDEF),
  success: chatGreen,
  warning: Color(0xFFB26A00),
  error: Color(0xFFB3261E),
  info: Color(0xFF1565C0),
  verified: Color(0xFF1D7AE0),
);

ThemeData chatTheme() {
  final base = buildTheme(Brightness.light);
  return base.copyWith(
    extensions: const [chatColors],
    colorScheme:
        base.colorScheme.copyWith(primary: chatGreen, onSurface: chatInk),
    textSelectionTheme: const TextSelectionThemeData(
        cursorColor: chatGreen, selectionHandleColor: chatGreen),
  );
}

/// Rounded bubble. The first bubble of a group gets a small tail at the top,
/// drawn just outside the bubble, in its margin.
class BubbleShape extends ShapeBorder {
  final bool mine, tail;
  const BubbleShape({required this.mine, required this.tail});

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    const r = Radius.circular(17);
    final body = Path()
      ..addRRect(RRect.fromRectAndCorners(rect,
          topLeft: tail && !mine ? Radius.zero : r,
          topRight: tail && mine ? Radius.zero : r,
          bottomLeft: r,
          bottomRight: r));
    if (!tail) return body;
    final x = mine ? rect.right : rect.left;
    final out = mine ? 6.0 : -6.0;
    final point = Path()
      ..moveTo(x - out, rect.top)
      ..lineTo(x + out, rect.top)
      ..lineTo(x, rect.top + 10)
      ..close();
    return Path.combine(PathOperation.union, body, point);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => this;
}

String chatDay(DateTime d) {
  const week = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
  ];
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
    'September', 'October', 'November', 'December'
  ];
  final n = DateTime.now();
  final diff = DateTime.utc(n.year, n.month, n.day)
      .difference(DateTime.utc(d.year, d.month, d.day))
      .inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff > 1 && diff < 7) return week[d.weekday - 1];
  return '${months[d.month - 1]} ${d.day}, ${d.year}';
}
