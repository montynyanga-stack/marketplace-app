import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';

/// A seller asks to be verified by sending a photo of their National ID (or
/// business registration). The Savanna team checks it and turns on the badge.
class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key});

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  final noteCtrl = TextEditingController();
  bool loading = true, busy = false, verified = false, notReady = false;
  String? status; // pending | approved | rejected
  String? adminNote;
  String? message;
  XFile? file;
  var bytes = <int>[];

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final uid = supabase.auth.currentUser!.id;
    try {
      final v = await supabase
          .from('profiles')
          .select('is_verified')
          .eq('id', uid)
          .maybeSingle();
      verified = v?['is_verified'] == true;
      final r = await supabase
          .from('verification_requests')
          .select('status, admin_note')
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(1);
      final list = List<Map<String, dynamic>>.from(r);
      if (list.isNotEmpty) {
        status = list.first['status'] as String?;
        adminNote = list.first['admin_note'] as String?;
      }
    } catch (_) {
      notReady = true;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> pick() async {
    final f = await ImagePicker().pickImage(
        source: ImageSource.gallery, maxWidth: 1600, imageQuality: 80);
    if (f == null) return;
    final b = await f.readAsBytes();
    if (mounted) {
      setState(() {
        file = f;
        bytes = b;
      });
    }
  }

  Future<void> submit() async {
    if (file == null) {
      setState(() => message = 'Add a clear photo of your ID first.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final uid = supabase.auth.currentUser!.id;
      final path = '$uid/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await supabase.storage.from('verification').uploadBinary(
          path, Uint8List.fromList(bytes),
          fileOptions: const FileOptions(contentType: 'image/jpeg'));
      await supabase.from('verification_requests').insert({
        'id_path': path,
        'note': noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
      });
      status = 'pending';
      file = null;
      bytes = [];
    } catch (e) {
      message = 'Could not send. Please try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget banner(IconData icon, Color color, String title, String text) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 28),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(text, style: const TextStyle(height: 1.35)),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget body;
    if (loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (notReady) {
      body = const Center(
          child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('Verification is not switched on yet.',
                  textAlign: TextAlign.center)));
    } else if (verified) {
      body = ListView(padding: const EdgeInsets.all(20), children: [
        banner(Icons.verified, const Color(0xFF1877F2), 'You are verified',
            'The blue tick now shows next to your name on your posts and shop.'),
      ]);
    } else if (status == 'pending') {
      body = ListView(padding: const EdgeInsets.all(20), children: [
        banner(Icons.hourglass_top, Colors.orange.shade800, 'Request received',
            'We are checking your document. This usually takes 1 to 3 days. You will see the blue tick here once approved.'),
      ]);
    } else {
      body = ListView(padding: const EdgeInsets.all(20), children: [
        if (status == 'rejected') ...[
          banner(
              Icons.info_outline,
              Colors.red.shade700,
              'Not approved',
              (adminNote ?? '').isEmpty
                  ? 'We could not confirm your document. You can send a clearer photo.'
                  : adminNote!),
          const SizedBox(height: 16),
        ],
        const Text('Get the blue tick',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        const Text(
            'Verified sellers get more trust and more messages. Send a clear photo of one of these:',
            style: TextStyle(height: 1.4)),
        const SizedBox(height: 8),
        const Text('\u2022 National Registration Card (NRC)\n\u2022 Driving licence or passport\n\u2022 Business registration (PACRA) certificate',
            style: TextStyle(height: 1.6)),
        const SizedBox(height: 8),
        Text(
            'Your name on the document must match your profile. Only the Savanna team can see it, and it is used only to confirm who you are.',
            style: TextStyle(color: Colors.grey.shade700, height: 1.4)),
        const SizedBox(height: 18),
        InkWell(
          onTap: busy ? null : pick,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            height: 180,
            decoration: BoxDecoration(
              color: cs.primaryContainer.withOpacity(0.35),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cs.primary.withOpacity(0.25)),
            ),
            clipBehavior: Clip.antiAlias,
            child: file == null
                ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.add_a_photo_outlined, size: 36, color: cs.primary),
                    const SizedBox(height: 8),
                    const Text('Add photo of your document'),
                  ])
                : Image.memory(Uint8List.fromList(bytes),
                    fit: BoxFit.cover, width: double.infinity),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: noteCtrl,
          maxLines: 2,
          maxLength: 200,
          decoration: const InputDecoration(
              labelText: 'Note (optional)', border: OutlineInputBorder()),
        ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(message!, style: const TextStyle(color: Colors.red)),
          ),
        FilledButton(
          onPressed: busy ? null : submit,
          child: busy
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Send for verification'),
        ),
      ]);
    }
    return Scaffold(
        appBar: AppBar(title: const Text('Get verified')), body: body);
  }
}
