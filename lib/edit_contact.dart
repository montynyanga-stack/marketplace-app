import 'package:flutter/material.dart';
import 'common.dart';

class EditContactScreen extends StatefulWidget {
  const EditContactScreen({super.key});

  @override
  State<EditContactScreen> createState() => _EditContactScreenState();
}

class _EditContactScreenState extends State<EditContactScreen> {
  final phoneCtrl = TextEditingController();
  final waCtrl = TextEditingController();
  bool loading = true;
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    phoneCtrl.dispose();
    waCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final uid = supabase.auth.currentUser!.id;
      final row = await supabase
          .from('profile_contacts')
          .select('phone, whatsapp')
          .eq('user_id', uid)
          .maybeSingle();
      phoneCtrl.text = (row?['phone'] as String?) ?? '';
      waCtrl.text = (row?['whatsapp'] as String?) ?? '';
    } catch (e) {
      error = 'Could not load: $e';
    }
    if (mounted) setState(() => loading = false);
  }

  String? clean(String raw) {
    var s = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (s.isEmpty) return null;
    if (s.startsWith('00')) s = '+${s.substring(2)}';
    if (s.startsWith('0')) s = '+260${s.substring(1)}';
    if (!s.startsWith('+')) s = '+$s';
    return s;
  }

  Future<void> save() async {
    final phone = clean(phoneCtrl.text);
    final wa = clean(waCtrl.text);
    final re = RegExp(r'^\+[1-9][0-9]{7,14}$');
    if ((phone != null && !re.hasMatch(phone)) ||
        (wa != null && !re.hasMatch(wa))) {
      setState(() => error = 'Use a valid number, e.g. 0971234567 or +260971234567.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await supabase.from('profile_contacts').upsert({
        'user_id': supabase.auth.currentUser!.id,
        'phone': phone,
        'whatsapp': wa,
      });
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Saved')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My contact details')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                    'Buyers see these only when they tap Call or WhatsApp on your listing.'),
                const SizedBox(height: 16),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'Phone number',
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: waCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'WhatsApp number',
                      border: OutlineInputBorder()),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: busy ? null : save,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(busy ? 'Saving...' : 'Save'),
                  ),
                ),
              ],
            ),
    );
  }
}
