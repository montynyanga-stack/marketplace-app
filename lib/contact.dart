import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'common.dart';
import 'chat.dart';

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
      final rows = await supabase.rpc('get_listing_contact',
          params: {'p_listing_id': widget.listingId});
      final list = List<Map<String, dynamic>>.from(rows as List);
      if (list.isEmpty) {
        say('This seller has not added a contact number.');
        return null;
      }
      return list.first;
    } catch (e) {
      final s = e.toString();
      say(s.contains('Too many')
          ? 'Too many requests. Try again later.'
          : 'Could not get contact. Try again.');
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

  Future<void> message() async {
    setState(() => busy = true);
    try {
      final id = await supabase.rpc('start_conversation',
          params: {'p_listing_id': widget.listingId});
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                ChatScreen(conversationId: id as String, title: widget.title)),
      );
    } catch (e) {
      final s = e.toString();
      if (s.contains('cannot message this seller')) {
        say("You can't message this seller.");
      } else if (s.contains('cannot message yourself')) {
        say("This is your own listing.");
      } else {
        say('Could not start chat. Try again.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: busy ? null : message,
            icon: const Icon(LucideIcons.messageCircle, size: 20),
            label: const Text('Message seller'),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : call,
                icon: const Icon(LucideIcons.phone, size: 18),
                label: const Text('Call'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : whatsapp,
                icon: const Icon(LucideIcons.messageSquare, size: 18),
                label: const Text('WhatsApp'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
