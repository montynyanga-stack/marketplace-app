import 'package:flutter/material.dart';
import 'common.dart';

const reportReasons = {
  'scam_or_fraud': 'Scam or fraud',
  'fake_or_misleading': 'Fake or misleading',
  'prohibited_item': 'Prohibited item',
  'duplicate': 'Duplicate listing',
  'wrong_category': 'Wrong category',
  'offensive': 'Offensive content',
  'harassment': 'Harassment',
  'sold_or_unavailable': 'Sold or unavailable',
  'other': 'Other',
};

class ReportScreen extends StatefulWidget {
  final String listingId;
  const ReportScreen({super.key, required this.listingId});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final noteCtrl = TextEditingController();
  String reason = 'scam_or_fraud';
  bool busy = false;
  String? error;

  @override
  void dispose() {
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final note = noteCtrl.text.trim();
      await supabase.from('reports').insert({
        'reporter_id': supabase.auth.currentUser!.id,
        'listing_id': widget.listingId,
        'reason': reason,
        if (note.isNotEmpty) 'description': note,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Report sent. Thank you.')));
        Navigator.pop(context);
      }
    } catch (e) {
      final msg = e.toString();
      if (mounted) {
        setState(() => error = msg.contains('duplicate')
            ? 'You already reported this listing.'
            : 'Could not send report: $msg');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Report listing')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<String>(
            value: reason,
            isExpanded: true,
            decoration: const InputDecoration(
                labelText: 'Reason', border: OutlineInputBorder()),
            items: [
              for (final e in reportReasons.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => reason = v ?? reason),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: noteCtrl,
            maxLines: 4,
            maxLength: 1000,
            decoration: const InputDecoration(
                labelText: 'Details (optional)',
                alignLabelWithHint: true,
                border: OutlineInputBorder()),
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : submit,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(busy ? 'Sending...' : 'Send report'),
            ),
          ),
        ],
      ),
    );
  }
}

Future<String?> blockUser(String sellerId) async {
  try {
    final me = supabase.auth.currentUser!.id;
    if (me == sellerId) return 'You cannot block yourself.';
    await supabase
        .from('blocks')
        .insert({'blocker_id': me, 'blocked_id': sellerId});
    return null;
  } catch (e) {
    final msg = e.toString();
    if (msg.contains('duplicate')) return 'You already blocked this seller.';
    return 'Could not block: $msg';
  }
}
