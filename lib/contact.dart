import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'common.dart';

class ContactButtons extends StatefulWidget {
  final String listingId;
  final String title;
  const ContactButtons(
      {super.key, required this.listingId, required this.title});

  @override
  State<ContactButtons> createState() => _ContactButtonsState();
}

class _ContactButtonsState extends State<ContactButtons> {
  bool busy = false;

  void say(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<Map<String, dynamic>?> fetchContact() async {
    try {
      final rows = await supabase
          .rpc('get_listing_contact', params: {'p_listing_id': widget.listingId});
      final list = List<Map<String, dynamic>>.from(rows as List);
      if (list.isEmpty) {
        say('This seller has not added a contact number.');
        return null;
      }
      return list.first;
    } catch (e) {
      say('Could not get contact: $e');
      return null;
    }
  }

  Future<void> call() async {
    setState(() => busy = true);
    final c = await fetchContact();
    if (mounted) setState(() => busy = false);
    final phone = c?['phone'] as String?;
    if (phone == null || phone.isEmpty) {
      if (c != null) say('This seller has no phone number.');
      return;
    }
    final ok = await launchUrl(Uri(scheme: 'tel', path: phone),
        mode: LaunchMode.externalApplication);
    if (!ok) say('Could not open the phone app.');
  }

  Future<void> whatsapp() async {
    setState(() => busy = true);
    final c = await fetchContact();
    if (mounted) setState(() => busy = false);
    final wa = c?['whatsapp'] as String?;
    if (wa == null || wa.isEmpty) {
      if (c != null) say('This seller has no WhatsApp number.');
      return;
    }
    final digits = wa.replaceAll('+', '');
    final text = Uri.encodeComponent('Hi, I saw "${widget.title}" on the app.');
    final ok = await launchUrl(Uri.parse('https://wa.me/$digits?text=$text'),
        mode: LaunchMode.externalApplication);
    if (!ok) say('Could not open WhatsApp.');
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: busy ? null : call,
            icon: const Icon(Icons.call),
            label: const Text('Call'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: busy ? null : whatsapp,
            icon: const Icon(Icons.chat),
            label: const Text('WhatsApp'),
          ),
        ),
      ],
    );
  }
}
