import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'design.dart';

class ReferralAdminScreen extends StatefulWidget {
  const ReferralAdminScreen({super.key});
  @override
  State<ReferralAdminScreen> createState() => _ReferralAdminScreenState();
}

class _ReferralAdminScreenState extends State<ReferralAdminScreen> {
  List? items;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final res = await Supabase.instance.client.rpc('admin_referrals');
      if (mounted) {
        setState(() {
          items = res as List;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load referrals.');
    }
  }

  Future<void> act(Map item, bool ok) async {
    try {
      await Supabase.instance.client.rpc('admin_referral_act',
          params: {'p_kind': item['kind'], 'p_id': item['id'], 'p_ok': ok});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('That did not save. Try again.')));
      }
    }
    await load();
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    return Scaffold(
      appBar: AppBar(title: const Text('Referral approvals')),
      body: error != null
          ? SvEmptyState(
              icon: LucideIcons.circleAlert,
              title: error!,
              actionLabel: 'Try again',
              onAction: load)
          : list == null
              ? const Center(child: CircularProgressIndicator())
              : list.isEmpty
                  ? const SvEmptyState(
                      icon: LucideIcons.circleCheck,
                      title: 'Nothing waiting for you.')
                  : ListView(children: [
                      for (final i in list)
                        ListTile(
                          title: Text('${i['title']}'),
                          subtitle: Text('${i['note']}'),
                          trailing:
                              Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                                tooltip: 'Approve',
                                icon: const Icon(LucideIcons.check),
                                onPressed: () => act(i as Map, true)),
                            IconButton(
                                tooltip: 'Reject',
                                icon: const Icon(LucideIcons.x),
                                onPressed: () => act(i as Map, false)),
                          ]),
                        ),
                    ]),
    );
  }
}
