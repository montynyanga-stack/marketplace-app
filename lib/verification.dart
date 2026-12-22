import 'dart:typed_data';
import 'design.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'social.dart' show adminNotifier;
import 'support.dart';

/// A seller asks for the verified badge by sending a copy of their NRC (PDF or
/// photo) and a selfie taken in the app. The Savanna team checks both, then
/// the seller pays the ZMW 20 fee, then the tick is switched on.
class VerifyScreen extends StatefulWidget {
  const VerifyScreen({super.key});

  @override
  State<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends State<VerifyScreen> {
  static const maxBytes = 8 * 1024 * 1024;
  final noteCtrl = TextEditingController();
  bool loading = true, busy = false, verified = false, notReady = false;
  String? status; // pending | approved | rejected | paid
  String? adminNote;
  String? message;
  String? idName;
  Uint8List? idBytes;
  Uint8List? selfieBytes;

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

  Future<void> pickId() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
      );
      if (res == null || res.files.isEmpty) return;
      final f = res.files.first;
      final bytes = f.bytes;
      if (bytes == null) {
        setState(() => message = 'Could not read that file. Try another one.');
        return;
      }
      if (bytes.length > maxBytes) {
        setState(() => message = 'That file is too large. Maximum is 8 MB.');
        return;
      }
      setState(() {
        idName = f.name;
        idBytes = bytes;
        message = null;
      });
    } catch (_) {
      if (mounted) setState(() => message = 'Could not open the file picker.');
    }
  }

  Future<void> takeSelfie() async {
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 1200,
        imageQuality: 80,
      );
      if (x == null) return;
      final bytes = await x.readAsBytes();
      if (!mounted) return;
      setState(() {
        selfieBytes = bytes;
        message = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => message =
            'Could not open the camera. Allow camera access for Savanna and try again.');
      }
    }
  }

  Future<void> submit() async {
    if (idBytes == null) {
      setState(() => message = 'Please add your NRC (PDF or photo).');
      return;
    }
    if (selfieBytes == null) {
      setState(() => message = 'Please take a selfie.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final uid = supabase.auth.currentUser!.id;
      final ts = DateTime.now().millisecondsSinceEpoch;
      final lower = (idName ?? '').toLowerCase();
      final isPdf = lower.endsWith('.pdf');
      final isPng = lower.endsWith('.png');
      final ext = isPdf ? 'pdf' : (isPng ? 'png' : 'jpg');
      final type =
          isPdf ? 'application/pdf' : (isPng ? 'image/png' : 'image/jpeg');
      final idPath = '$uid/${ts}_nrc.$ext';
      final selfiePath = '$uid/${ts}_selfie.jpg';
      await supabase.storage.from('verification').uploadBinary(
          idPath, idBytes!,
          fileOptions: FileOptions(contentType: type));
      await supabase.storage.from('verification').uploadBinary(
          selfiePath, selfieBytes!,
          fileOptions: const FileOptions(contentType: 'image/jpeg'));
      final note = noteCtrl.text.trim();
      await supabase.from('verification_requests').insert({
        'id_path': idPath,
        'selfie_path': selfiePath,
        if (note.isNotEmpty) 'note': note,
      });
      if (!mounted) return;
      setState(() {
        status = 'pending';
        busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        message = adminNotifier.value
            ? 'Could not send: $e'
            : 'Could not send. Please check your internet and try again.';
      });
    }
  }

  Widget banner(IconData icon, Color color, String title, String text,
      {Widget? action}) {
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
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(text, style: const TextStyle(height: 1.35)),
            if (action != null) ...[const SizedBox(height: 10), action],
          ]),
        ),
      ]),
    );
  }

  Widget stepCard({
    required ColorScheme cs,
    required IconData icon,
    required String title,
    required String hint,
    required bool done,
    required VoidCallback onTap,
    Widget? preview,
  }) {
    return InkWell(
      onTap: busy ? null : onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cs.primaryContainer.withOpacity(done ? 0.55 : 0.3),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: done
                  ? Colors.green.withOpacity(0.6)
                  : cs.primary.withOpacity(0.25)),
        ),
        child: Row(children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: done ? Colors.green : cs.primary,
            child: Icon(done ? LucideIcons.check : icon, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(hint,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
            ]),
          ),
          if (preview != null) ...[const SizedBox(width: 10), preview],
        ]),
      ),
    );
  }

  Widget form(ColorScheme cs) {
    final idIsImage = idBytes != null &&
        !(idName ?? '').toLowerCase().endsWith('.pdf');
    return ListView(padding: const EdgeInsets.all(20), children: [
      if (status == 'rejected') ...[
        banner(
            LucideIcons.info,
            Colors.red.shade700,
            'Not approved',
            (adminNote ?? '').isEmpty
                ? 'We could not confirm your documents. Please send them again, clearly.'
                : adminNote!),
        const SizedBox(height: 16),
      ],
      const Text('Get the verified badge',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      const Text(
          'Verified sellers get more trust and more messages. It takes about 2 minutes.',
          style: TextStyle(height: 1.4)),
      const SizedBox(height: 16),
      stepCard(
        cs: cs,
        icon: LucideIcons.fileText,
        title: '1. Your NRC',
        hint: idName ?? 'Add a copy of your NRC as a PDF, or a clear photo',
        done: idBytes != null,
        onTap: pickId,
        preview: idIsImage
            ? ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(idBytes!,
                    width: 44, height: 44, fit: BoxFit.cover))
            : null,
      ),
      const SizedBox(height: 12),
      stepCard(
        cs: cs,
        icon: LucideIcons.camera,
        title: '2. Take a selfie',
        hint: selfieBytes == null
            ? 'Look at the camera in good light so we can match your face'
            : 'Selfie added. Tap to retake',
        done: selfieBytes != null,
        onTap: takeSelfie,
        preview: selfieBytes == null
            ? null
            : ClipOval(
                child: Image.memory(selfieBytes!,
                    width: 44, height: 44, fit: BoxFit.cover)),
      ),
      const SizedBox(height: 14),
      Text(
          'The verification fee is ZMW 20. You pay it only after we have checked your documents and approved you. '
          'Only the Savanna team can see your documents. We delete them right after we decide and keep only your verified status.',
          style: TextStyle(color: Colors.grey.shade700, height: 1.4, fontSize: 13)),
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
        banner(LucideIcons.shieldCheck, context.sv.verified, 'You are verified',
            'The verified badge now shows next to your name on your posts and shop.'),
      ]);
    } else if (status == 'pending') {
      body = ListView(padding: const EdgeInsets.all(20), children: [
        banner(LucideIcons.hourglass, context.sv.warning, 'Request received',
            'We are checking your NRC and selfie. This usually takes 1 to 3 days. You will pay the ZMW 20 fee only after we approve you.'),
      ]);
    } else if (status == 'approved') {
      body = ListView(padding: const EdgeInsets.all(20), children: [
        banner(
          LucideIcons.circleCheck,
          context.sv.success,
          'Approved. One last step',
          'Your documents are approved. Pay the ZMW 20 verification fee to switch on your verified badge. Message Support and we will send you the payment details.',
          action: FilledButton.icon(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const SupportScreen())),
            icon: const Icon(LucideIcons.headset),
            label: const Text('Message Support'),
          ),
        ),
      ]);
    } else {
      body = form(cs);
    }
    return Scaffold(
        appBar: AppBar(title: const Text('Get verified')), body: body);
  }
}
