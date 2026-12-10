import 'package:flutter/material.dart';
import 'common.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final nameCtrl = TextEditingController();
  final bizCtrl = TextEditingController();
  final bioCtrl = TextEditingController();
  List<Map<String, dynamic>> locs = [];
  String? locId;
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
    nameCtrl.dispose();
    bizCtrl.dispose();
    bioCtrl.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final uid = supabase.auth.currentUser!.id;
      final row = await supabase
          .from('profiles')
          .select('full_name, bio, business_name, location_id')
          .eq('id', uid)
          .maybeSingle();
      final l = await supabase
          .from('locations')
          .select('id, name')
          .eq('is_active', true)
          .order('name');
      locs = List<Map<String, dynamic>>.from(l);
      nameCtrl.text = (row?['full_name'] as String?) ?? '';
      bizCtrl.text = (row?['business_name'] as String?) ?? '';
      bioCtrl.text = (row?['bio'] as String?) ?? '';
      final lid = row?['location_id'] as String?;
      if (lid != null && locs.any((x) => x['id'] == lid)) locId = lid;
    } catch (e) {
      error = 'Could not load: $e';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> save() async {
    final name = nameCtrl.text.trim();
    if (name.length < 2) {
      setState(() => error = 'Enter your name (2+ characters).');
      return;
    }
    if (bioCtrl.text.trim().length > 300) {
      setState(() => error = 'About you is too long (max 300).');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await supabase.rpc('update_profile', params: {
        'p_full_name': name,
        'p_bio': bioCtrl.text.trim(),
        'p_business_name': bizCtrl.text.trim(),
        'p_location_id': locId,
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
      appBar: AppBar(title: const Text('Edit profile')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                    'Sellers: add a business name and a short description so buyers can trust you.'),
                const SizedBox(height: 16),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                      labelText: 'Your name', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bizCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                      labelText: 'Business name (optional)',
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: locId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                      labelText: 'Area', border: OutlineInputBorder()),
                  items: [
                    for (final x in locs)
                      DropdownMenuItem(
                          value: x['id'] as String,
                          child: Text(x['name'] as String)),
                  ],
                  onChanged: (v) => setState(() => locId = v),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bioCtrl,
                  maxLines: 4,
                  maxLength: 300,
                  decoration: const InputDecoration(
                      labelText: 'About you',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder()),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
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
