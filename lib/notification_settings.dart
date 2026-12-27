import 'package:flutter/material.dart';
import 'common.dart';

class _Pref {
  final String key, title, hint;
  const _Pref(this.key, this.title, this.hint);
}

const _master = _Pref('push_enabled', 'Phone alerts',
    'Turn all push alerts on or off for your account');

const _categories = <_Pref>[
  _Pref('chat_notifications', 'Chats', 'New messages from buyers and sellers'),
  _Pref('marketplace_notifications', 'Marketplace',
      'Enquiries, buyer requests, offers and orders'),
  _Pref('like_notifications', 'Likes', 'When someone likes your listing'),
  _Pref('comment_notifications', 'Comments',
      'When someone comments on your listing'),
  _Pref('verification_notifications', 'Verification',
      'Updates on your verification request'),
  _Pref('referral_notifications', 'Referrals', 'Confirmed referral rewards'),
  _Pref('payment_notifications', 'Payments', 'Confirmed payments and payouts'),
  _Pref('system_notifications', 'Savanna announcements',
      'News and important notices from Savanna'),
];

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  final values = <String, bool>{
    for (final p in [_master, ..._categories]) p.key: true,
  };
  bool loading = true, failed = false;
  int saving = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final row = await supabase
          .from('notification_preferences')
          .select()
          .eq('user_id', supabase.auth.currentUser!.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        if (row != null) {
          for (final k in values.keys.toList()) {
            if (row[k] is bool) values[k] = row[k] as bool;
          }
        }
        loading = false;
        failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        failed = true;
      });
    }
  }

  Future<void> toggle(String key, bool v) async {
    final old = values[key] ?? true;
    setState(() {
      values[key] = v;
      saving++;
    });
    try {
      await supabase.from('notification_preferences').upsert({
        'user_id': supabase.auth.currentUser!.id,
        key: v,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {
      if (mounted) {
        setState(() => values[key] = old);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not save. Please try again.')));
      }
    } finally {
      if (mounted) setState(() => saving--);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final masterOn = values[_master.key] ?? true;
    Widget body;
    if (loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (failed) {
      body = const Center(
          child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('Notification settings are not switched on yet.',
                  textAlign: TextAlign.center)));
    } else {
      body = ListView(children: [
        SwitchListTile(
          title: Text(_master.title,
              style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(_master.hint),
          value: masterOn,
          onChanged: (v) => toggle(_master.key, v),
        ),
        const Divider(height: 1),
        for (final p in _categories)
          SwitchListTile(
            title: Text(p.title),
            subtitle: Text(p.hint),
            value: values[p.key] ?? true,
            onChanged: masterOn ? (v) => toggle(p.key, v) : null,
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
              'Everything still appears in your Notifications list inside Savanna. These switches only control alerts on your phone. Security and account notices are never silenced.',
              style: TextStyle(
                  fontSize: 12.5, height: 1.4, color: cs.onSurfaceVariant)),
        ),
      ]);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notification settings'),
        actions: [
          if (saving > 0)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                  child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))),
            ),
        ],
      ),
      body: body,
    );
  }
}
