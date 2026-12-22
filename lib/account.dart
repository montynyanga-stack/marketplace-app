import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'demo_seed.dart';
import 'social.dart';
import 'legal.dart';
import 'launch_banner.dart';
import 'profile.dart';
import 'verification.dart';
import 'support.dart';
import 'requests.dart';
import 'onboarding.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'theme.dart';
import 'my_listings.dart';
import 'chat.dart';
import 'edit_contact.dart';
import 'edit_profile.dart';
import 'blocked.dart';
import 'chat_media.dart';
import 'favourites.dart';

class AccountTab extends StatefulWidget {
  const AccountTab({super.key});

  @override
  State<AccountTab> createState() => _AccountTabState();
}

class _AccountTabState extends State<AccountTab> {
  String name = '';
  String email = '';
  String business = '';
  String? avatarPath;
  bool savingPhoto = false;

  String? get avatarUrl => (avatarPath == null || avatarPath!.isEmpty)
      ? null
      : supabase.storage.from('avatars').getPublicUrl(avatarPath!);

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
          .select('full_name, avatar_path, business_name')
          .eq('id', user.id)
          .maybeSingle();
      if (mounted) {
        setState(() {
          name = (row?['full_name'] as String?) ?? 'My account';
          business = (row?['business_name'] as String?) ?? '';
          avatarPath = row?['avatar_path'] as String?;
          email = user.email ?? '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => name = 'My account');
    }
  }

  Future<void> changePhoto() async {
    final f = await chooseImage(context);
    if (f == null || !mounted) return;
    setState(() => savingPhoto = true);
    try {
      final bytes = await f.readAsBytes();
      final me = supabase.auth.currentUser!.id;
      final png = f.name.toLowerCase().endsWith('.png');
      final path =
          '$me/${DateTime.now().millisecondsSinceEpoch}.${png ? 'png' : 'jpg'}';
      await supabase.storage.from('avatars').uploadBinary(
            path,
            bytes,
            fileOptions:
                FileOptions(contentType: png ? 'image/png' : 'image/jpeg'),
          );
      await supabase.rpc('set_avatar', params: {'p_path': path});
      if (mounted) setState(() => avatarPath = path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            duration: const Duration(seconds: 15),
            content: Text('PHOTO failed: $e')));
      }
    } finally {
      if (mounted) setState(() => savingPhoto = false);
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
                          icon: Icon(LucideIcons.smartphone),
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

  void go(Widget screen) => Navigator.push(
          context, MaterialPageRoute(builder: (_) => screen))
      .then((_) => loadProfile());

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
                    icon: const Icon(LucideIcons.settings2, size: 28),
                    tooltip: 'Appearance',
                    onPressed: openAppearance,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: changePhoto,
                child: Stack(children: [
                  CircleAvatar(
                    radius: 48,
                    backgroundColor: cs.surface,
                    backgroundImage:
                        avatarUrl == null ? null : NetworkImage(avatarUrl!),
                    child: savingPhoto
                        ? const CircularProgressIndicator(strokeWidth: 2)
                        : (avatarUrl == null
                            ? Icon(LucideIcons.userRound, size: 56, color: cs.primary)
                            : null),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: CircleAvatar(
                      radius: 16,
                      backgroundColor: cs.primary,
                      child: Icon(LucideIcons.camera,
                          size: 16, color: cs.onPrimary),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              Text(name,
                  style: const TextStyle(
                      fontSize: 22, fontWeight: FontWeight.bold)),
              if (business.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(business, style: const TextStyle(fontSize: 15)),
              ],
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(LucideIcons.mail, size: 18),
                  const SizedBox(width: 6),
                  Flexible(
                      child: Text(email, overflow: TextOverflow.ellipsis)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Align(alignment: Alignment.centerLeft, child: FoundingBadge()),
        const SizedBox(height: 12),
        // Testing tools: only accounts listed in public.app_admins see this.
        ValueListenableBuilder<bool>(
          valueListenable: adminNotifier,
          builder: (_, isAdmin, __) => isAdmin
              ? _MenuTile(
                  icon: Icons.auto_awesome_outlined,
                  label: 'Demo listings (testing)',
                  onTap: () => go(const DemoSeedScreen()))
              : const SizedBox.shrink(),
        ),
        _MenuTile(
            icon: LucideIcons.heart,
            label: 'Favourites',
            onTap: () => go(const FavouritesScreen())),
        _MenuTile(
            icon: LucideIcons.store,
            label: 'My Listings',
            onTap: () => go(const MyListingsScreen())),
        _MenuTile(
            icon: LucideIcons.messageCircle,
            label: 'Messages',
            onTap: () => go(const InboxScreen())),
        _MenuTile(
            icon: LucideIcons.userRound,
            label: 'My Profile',
            onTap: () => go(ProfileScreen(userId: supabase.auth.currentUser!.id))),
        _MenuTile(
            icon: LucideIcons.megaphone,
            label: 'My requests',
            onTap: () => go(const WantedScreen(mine: true))),
        _MenuTile(
            icon: Icons.tour_outlined,
            label: 'App tour',
            onTap: () => go(const OnboardingScreen())),
        _MenuTile(
            icon: Icons.gavel_outlined,
            label: 'Terms, Privacy & Rules',
            onTap: () => go(const LegalScreen())),
        _MenuTile(
            icon: LucideIcons.headset,
            label: 'Support',
            onTap: () => go(const SupportScreen())),
        ValueListenableBuilder<bool>(
          valueListenable: adminNotifier,
          builder: (_, isAdmin, __) => isAdmin
              ? _MenuTile(
                  icon: Icons.inbox_outlined,
                  label: 'Support inbox (admin)',
                  onTap: () => go(const SupportInboxScreen()))
              : const SizedBox.shrink(),
        ),
        _MenuTile(
            icon: LucideIcons.shieldCheck,
            label: 'Get verified',
            onTap: () => go(const VerifyScreen())),
        _MenuTile(
            icon: Icons.badge_outlined,
            label: 'Edit Profile',
            onTap: () => go(const EditProfileScreen())),
        _MenuTile(
            icon: LucideIcons.phone,
            label: 'Edit Contact',
            onTap: () => go(const EditContactScreen())),
        _MenuTile(
            icon: LucideIcons.ban,
            label: 'Blocked sellers',
            onTap: () => go(const BlockedScreen())),
        _MenuTile(
            icon: LucideIcons.logOut,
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
                Icon(LucideIcons.chevronRight, color: c),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
