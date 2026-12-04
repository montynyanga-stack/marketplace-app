import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../common.dart';

String friendlyError(Object e) {
  final s = e.toString();

  if (s.contains('42501') || s.contains('row-level security')) {
    return "Message not sent. You can't message this person.";
  }

  if (s.contains('SocketException') ||
      s.contains('Failed host lookup')) {
    return 'No internet connection. Try again.';
  }

  return 'Message not sent. Try again.';
}

String clock(DateTime d) {
  return '${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';
}

DateTime at(Map m) {
  return DateTime.parse(m['created_at'] as String).toLocal();
}

String day(DateTime d) {
  final n = DateTime.now();

  final diff = DateTime.utc(n.year, n.month, n.day)
      .difference(DateTime.utc(d.year, d.month, d.day))
      .inDays;

  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';

  return '${d.day}/${d.month}/${d.year}';
}

String? otherId(Map c) {
  final me = supabase.auth.currentUser?.id;

  if (me == null) return null;

  return c['buyer_id'] == me
      ? c['seller_id'] as String?
      : c['buyer_id'] as String?;
}

Future<Map<String, String>> loadNames(
    Iterable<String> ids) async {
  if (ids.isEmpty) return {};

  final rows = await supabase
      .from('profiles')
      .select('id, full_name')
      .inFilter('id', ids.toSet().toList());

  return {
    for (final r in rows)
      r['id'] as String:
          (r['full_name'] as String?) ?? 'User'
  };
}

Widget avatar(String name) {
  return CircleAvatar(
    child: Text(
      name.isEmpty ? '?' : name[0].toUpperCase(),
    ),
  );
}

const String msgCols =
    'id, sender_id, body, created_at, read_at';

const Color tickBlue = Color(0xFF53BDEB);
