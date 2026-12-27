import 'package:android_id/android_id.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';


Future<String?> _deviceId() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  return const AndroidId().getId();
}

/// Remembers which account first used this phone, to block fake referrals.
Future<void> recordDevice() async {
  try {
    final id = await _deviceId();
    if (id != null) {
      await Supabase.instance.client
          .rpc('record_device', params: {'p_device': id});
    }
  } catch (_) {}
}

class ReferralScreen extends StatefulWidget {
  const ReferralScreen({super.key});
  @override
  State<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends State<ReferralScreen> {
  final codeCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();
  final accountCtrl = TextEditingController();
  Map<String, dynamic>? data;
  String? error;
  String method = 'Airtel Money';
  bool busy = false;
  bool approved = false;
  bool saved = false;
  bool editing = false;
  List? history;

  @override
  void initState() {
    super.initState();
    phoneCtrl.text =
        '${Supabase.instance.client.auth.currentUser?.userMetadata?['phone'] ?? ''}';
    load();
  }

  @override
  void dispose() {
    codeCtrl.dispose();
    phoneCtrl.dispose();
    accountCtrl.dispose();
    super.dispose();
  }

  Future<void> loadHistory() async {
    try {
      final res = await Supabase.instance.client.rpc('referral_history');
      if (mounted) setState(() => history = res as List);
    } catch (_) {}
  }

  Future<void> load() async {
    loadHistory();
    try {
      final res = await Supabase.instance.client.rpc('referral_summary');
      final acc = await Supabase.instance.client.rpc('payout_account');
      if (mounted) {
        setState(() {
          saved = acc != null;
          approved = acc != null && acc['approved'] == true;
          if (acc != null) {
            method = '${acc['method']}';
            accountCtrl.text = '${acc['account']}';
          }
          data = Map<String, dynamic>.from(res as Map);
          error = null;
          editing = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load Refer and earn.');
    }
  }

  void say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> send(
      String fn, Map<String, dynamic> params, String success) async {
    setState(() => busy = true);
    try {
      final res = await Supabase.instance.client.rpc(fn, params: params);
      say(res == 'ok' ? success : '$res');
      await load();
    } catch (_) {
      say('Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> claim() async {
    final id = await _deviceId();
    if (id == null) return say('Use the Android app to enter a code.');
    await send(
        'claim_referral',
        {
          'p_code': codeCtrl.text,
          'p_phone': phoneCtrl.text,
          'p_device': id
        },
        'Code accepted.');
  }

  static const bg = Color(0xFF21140E);
  static const raised = Color(0xFF302016);
  static const ivory = Color(0xFFFFF8EF);
  static const soft = Color(0xFFC9BBAE);
  static const gold = Color(0xFFC99A58);
  static const line = Color(0xFF57402E);

  ThemeData get theme {
    final cs = ColorScheme.fromSeed(
            seedColor: gold, brightness: Brightness.dark)
        .copyWith(
            primary: gold,
            onPrimary: bg,
            surface: bg,
            onSurface: ivory,
            onSurfaceVariant: soft,
            outline: line);
    final shape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      scaffoldBackgroundColor: bg,
      appBarTheme:
          const AppBarTheme(backgroundColor: bg, foregroundColor: ivory),
      inputDecorationTheme: InputDecorationTheme(
          border:
              OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50), shape: shape)),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
              foregroundColor: ivory,
              side: const BorderSide(color: line),
              minimumSize: const Size.fromHeight(48),
              shape: shape)),
    );
  }

  Widget card(List<Widget> children, {String? title}) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: raised,
            border: Border.all(color: line),
            borderRadius: BorderRadius.circular(18)),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) ...[
                Text(title,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
              ],
              ...children,
            ]),
      );

  Widget note(String text) => Text(text,
      style: const TextStyle(color: soft, fontSize: 13, height: 1.4));

  Widget step(IconData icon, String title, String text) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: gold),
        title: Text(title),
        subtitle: note(text),
      );

  Widget activity(Map h) {
    final payout = h['kind'] == 'payout';
    final status = {
          'credited': 'Rewarded',
          'flagged': 'Under review',
          'rejected': 'Rejected',
          'pending': 'Request submitted',
          'paid': 'Paid',
        }['${h['status']}'] ??
        '${h['status']}';
    final when = DateTime.tryParse('${h['created_at']}')?.toLocal();
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(payout ? LucideIcons.wallet : LucideIcons.userRoundCheck,
          color: gold),
      title: Text(payout ? 'Withdrawal K${h['amount']}' : 'Referral'),
      subtitle: note(
          when == null ? '' : '${when.day}/${when.month}/${when.year}'),
      trailing: Text(status),
    );
  }

  String masked(String v) =>
      v.length <= 3 ? '•••' : '••••••${v.substring(v.length - 3)}';

  @override
  Widget build(BuildContext context) => Theme(data: theme, child: page());

  Widget page() {
    final d = data;
    final balance = (d?['balance'] as num?)?.toInt() ?? 0;
    final code = '${d?['code'] ?? ''}';
    final invite =
        'Join me on Savanna: buy, sell and connect. After you sign up, open Refer and earn and enter my code: $code';
    return Scaffold(
      appBar: AppBar(title: const Text('Refer & Earn')),
      body: SafeArea(
        child: error != null
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(error!),
                TextButton(onPressed: load, child: const Text('Try again')),
              ]))
            : d == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(padding: const EdgeInsets.all(16), children: [
                    const Text('Invite friends. Grow Savanna.',
                        style: TextStyle(
                            fontSize: 28,
                            height: 1.12,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    note(
                        'Share your personal code. Earn K1 for each friend whose referral qualifies.'),
                    const SizedBox(height: 16),
                    card([
                      note('Referral balance'),
                      Text('K$balance.00',
                          style: const TextStyle(
                              fontSize: 34, fontWeight: FontWeight.w700)),
                      note(
                          '${d['count']} successful referrals. Withdrawals start at K20.'),
                    ]),
                    card(title: 'Your referral code', [
                      SelectableText(code,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 24, letterSpacing: 3, color: gold)),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                          onPressed: () => Share.share(invite),
                          icon: const Icon(LucideIcons.share2),
                          label: const Text('Share code')),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                          onPressed: () async {
                            try {
                              await Clipboard.setData(
                                  ClipboardData(text: code));
                              say('Referral code copied.');
                            } catch (_) {
                              say('Could not copy. Hold the code to select it.');
                            }
                          },
                          icon: const Icon(LucideIcons.copy),
                          label: const Text('Copy code')),
                    ]),
                    card(title: 'How it works', [
                      step(LucideIcons.share2, '1. Share your code',
                          'Send it to a friend.'),
                      step(LucideIcons.smartphone, '2. Your friend signs up',
                          'They enter your code in the Android app.'),
                      step(LucideIcons.gift, '3. Referral is confirmed',
                          'You get K1 if it meets the programme rules.'),
                    ]),
                    card(title: 'Your referrals', [
                      if (history == null)
                        note('History is not available right now.')
                      else if (history!.isEmpty)
                        note(
                            'No referrals yet. Share your code to invite someone.')
                      else
                        for (final h in history!) activity(h as Map),
                    ]),
                    card(title: 'Payout details', [
                      if (saved && !editing) ...[
                        Text('$method  ${masked(accountCtrl.text)}'),
                        note(approved ? 'Approved' : 'Waiting for approval'),
                        const SizedBox(height: 12),
                        OutlinedButton(
                            onPressed: () => setState(() {
                                  editing = true;
                                  accountCtrl.clear();
                                }),
                            child: const Text('Change details')),
                      ] else ...[
                        DropdownButtonFormField<String>(
                          value: method,
                          decoration: const InputDecoration(
                              labelText: 'Payout method'),
                          items: [
                            for (final m in [
                              'Airtel Money',
                              'MTN MoMo',
                              'Zamtel Kwacha',
                              'Bank'
                            ])
                              DropdownMenuItem(value: m, child: Text(m))
                          ],
                          onChanged: (v) =>
                              setState(() => method = v ?? method),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                            controller: accountCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Number or bank account details')),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => send(
                                  'save_payout_account',
                                  {
                                    'p_method': method,
                                    'p_account': accountCtrl.text
                                  },
                                  'Saved. Waiting for approval.'),
                          child: const Text('Save payout details'),
                        ),
                      ],
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed:
                            busy || balance < 20 || !approved || editing
                                ? null
                                : () => send('request_payout', {},
                                    'Withdrawal request submitted.'),
                        child: const Text('Request withdrawal'),
                      ),
                      if (balance < 20) note('You need K20 to withdraw.'),
                    ]),
                    card(title: 'Have a referral code?', [
                      note(
                          'For new accounts only, once. Your number stops the same person counting twice.'),
                      const SizedBox(height: 12),
                      TextField(
                          controller: codeCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Friend’s referral code')),
                      const SizedBox(height: 12),
                      TextField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                              labelText: 'Your Zambian mobile number')),
                      const SizedBox(height: 12),
                      OutlinedButton(
                          onPressed: busy ? null : claim,
                          child: const Text('Apply code')),
                    ]),
                  ]),
      ),
    );
  }
}
