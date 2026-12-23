import 'package:android_id/android_id.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'design.dart';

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

  Future<void> load() async {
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

  @override
  Widget build(BuildContext context) {
    final d = data;
    final balance = (d?['balance'] as num?)?.toInt() ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Refer and earn')),
      body: error != null
          ? SvEmptyState(
              icon: LucideIcons.circleAlert,
              title: error!,
              actionLabel: 'Try again',
              onAction: load)
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(padding: const EdgeInsets.all(16), children: [
                  Text('Balance: K$balance',
                      style: Theme.of(context).textTheme.headlineMedium),
                  Text(
                      '${d['count']} referrals. You earn K1 each and can withdraw from K20.'),
                  const SvSectionTitle('Your code'),
                  ListTile(
                    title: SelectableText('${d['code']}'),
                    trailing: IconButton(
                      tooltip: 'Copy code',
                      icon: const Icon(LucideIcons.copy),
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: '${d['code']}'));
                        say('Code copied.');
                      },
                    ),
                  ),
                  const SvSectionTitle('Withdraw'),
                  DropdownButtonFormField<String>(
                    value: method,
                    items: [
                      for (final m in [
                        'Airtel Money',
                        'MTN MoMo',
                        'Zamtel Kwacha',
                        'Bank'
                      ])
                        DropdownMenuItem(value: m, child: Text(m))
                    ],
                    onChanged: (v) => setState(() => method = v ?? method),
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
                  if (saved)
                    Text(approved
                        ? 'Your payout details are approved.'
                        : 'Your payout details are waiting for approval.'),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: busy || balance < 20 || !approved
                        ? null
                        : () =>
                            send('request_payout', {}, 'Withdrawal requested.'),
                    child: const Text('Request withdrawal'),
                  ),
                  const SvSectionTitle('Have a friend’s code?'),
                  TextField(
                      controller: codeCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Referral code')),
                  const SizedBox(height: 12),
                  TextField(
                      controller: phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                          labelText: 'Your Zambian mobile number')),
                  const SizedBox(height: 12),
                  OutlinedButton(
                      onPressed: busy ? null : claim,
                      child: const Text('Use code')),
                ]),
    );
  }
}
