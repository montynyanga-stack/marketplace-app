import 'package:flutter/material.dart';
import 'common.dart';
import 'theme.dart';
import 'my_listings.dart';
import 'chat.dart';
import 'edit_contact.dart';
import 'blocked.dart';

class AccountTab extends StatefulWidget {
  const AccountTab({super.key});

  @override
  State<AccountTab> createState() => _AccountTabState();
}

class _AccountTabState extends State<AccountTab> {
  String name = '';
  String email = '';

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  Future<void> loadProfile() async {
    try {
      final user = supabase.auth.currentUser!;
      final row = await supabase
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .maybeSingle();
      if (mounted) {
        setState(() {
          name = (row?['full_name'] as String?) ?? 'My account';
          email = user.email ?? '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => name = 'My account');
    }
  }

  void openAppearance() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ValueListenableBuilder<ThemeMode>(
            valueListenable: themeNotifier,
            builder: (context, mode, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Appearance',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode),
                          label: Text('Light')),
                      ButtonSegment(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode),
                          label: Text('Dark')),
                      ButtonSegment(
                          value: ThemeMode.system,
                          icon: Icon(Icons.phone_android),
                          label: Text('System')),
                    ],
                    selected: {mode},
                    onSelectionChanged: (s) => setTheme(s.first),
                  ),
                ),
                const SizedBox(height: 8),
                const Text('System follows your phone setting.',
                    style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void go(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(
              20, MediaQuery.of(context).padding.top + 12, 12, 40),
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.elliptical(300, 50),
              bottomRight: Radius.elliptical(300, 50),
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Account',
                      style:
                          TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                  IconButton(
                    icon: const Icon(Icons.settings, size: 28),
                    tooltip: 'Appearance',
                    onPressed: openAppearance,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              CircleAvatar(
                radius: 48,
                backgroundColor: cs.surface,
                child: Icon(Icons.person, size: 56, color: cs.primary),
              ),
              const SizedBox(height: 12),
              Text(name,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.mail_outline, size: 18),
                  const SizedBox(width: 6),
                  Flexible(
                      child: Text(email, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _MenuTile(
            icon: Icons.storefront_outlined,
            label: 'My Listings',
            onTap: () => go(const MyListingsScreen())),
        _MenuTile(
            icon: Icons.chat_bubble_outline,
            label: 'Messages',
            onTap: () => go(const InboxScreen())),
        _MenuTile(
            icon: Icons.call_outlined,
            label: 'Edit Contact',
            onTap: () => go(const EditContactScreen())),
        _MenuTile(
            icon: Icons.block,
            label: 'Blocked sellers',
            onTap: () => go(const BlockedScreen())),
        _MenuTile(
            icon: Icons.logout,
            label: 'Log Out',
            color: Colors.red,
            onTap: () => supabase.auth.signOut()),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  const _MenuTile(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final c = color ?? cs.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Material(
        color: cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: cs.outlineVariant)),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: color == null
                        ? cs.primaryContainer
                        : Colors.red.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: color ?? cs.primary),
                ),
                const SizedBox(width: 16),
                Expanded(
                    child: Text(label,
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: c))),
                Icon(Icons.chevron_right, color: c),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
