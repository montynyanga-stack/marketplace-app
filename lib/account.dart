import 'referral.dart';
import 'orders.dart';
import 'referral_admin.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'demo_seed.dart';
import 'social.dart';
import 'legal.dart';
import 'launch_banner.dart';
import 'profile.dart';
import 'verification.dart';
import 'support.dart';
import 'phone_otp.dart';
import 'notification_settings.dart';
import 'requests.dart';
import 'onboarding.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'design.dart';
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
                          icon: Icon(LucideIcons.sun),
                          label: Text('Light')),
                      ButtonSegment(
                          value: ThemeMode.dark,
                          icon: Icon(LucideIcons.moon),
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
    final c = context.sv;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(
          padding: EdgeInsets.fromLTRB(
              20, MediaQuery.of(context).padding.top + 8, 8, 28),
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.elliptical(300, 36),
              bottomRight: Radius.elliptical(300, 36),
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Account',
                      style: SvText.screenTitle.copyWith(
                          fontSize: 25, color: c.textPrimary)),
                  IconButton(
                    icon: const Icon(LucideIcons.settings2, size: 23),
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
                    radius: 44,
                    backgroundColor: cs.surface,
                    backgroundImage:
                        avatarUrl == null ? null : NetworkImage(avatarUrl!),
                    child: savingPhoto
                        ? const CircularProgressIndicator(strokeWidth: 2)
                        : (avatarUrl == null
                            ? Icon(LucideIcons.userRound, size: 46, color: c.brandPrimary)
                            : null),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: CircleAvatar(
                      radius: 15,
                      backgroundColor: cs.primary,
                      child: Icon(LucideIcons.camera,
                          size: 16, color: cs.onPrimary),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              Text(name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      color: c.textPrimary)),
              if (business.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(business,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary)),
              ],
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LucideIcons.mail, size: 14, color: c.textSecondary),
                  const SizedBox(width: 6),
                  Flexible(
                      child: Text(email,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12.5, color: c.textSecondary))),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Sp.x16),
        const Padding(
            padding: EdgeInsets.symmetric(horizontal: Sp.page),
            child: Align(
                alignment: Alignment.centerLeft, child: FoundingBadge())),
        const _Group('Selling'),
        _MenuTile(
            icon: LucideIcons.store,
            label: 'My Listings',
            onTap: () => go(const MyListingsScreen())),
        _MenuTile(
            icon: LucideIcons.package,
            label: 'My orders',
            onTap: () => go(const MyOrdersScreen())),
        _MenuTile(
            icon: LucideIcons.megaphone,
            label: 'My requests',
            onTap: () => go(const WantedScreen(mine: true))),
        const _Group('Social and saved'),
        _MenuTile(
            icon: LucideIcons.heart,
            label: 'Favourites',
            onTap: () => go(const FavouritesScreen())),
        _MenuTile(
            icon: LucideIcons.messageCircle,
            label: 'Messages',
            onTap: () => go(const InboxScreen())),
        const _Group('Account'),
        _MenuTile(
            icon: LucideIcons.userRound,
            label: 'My Profile',
            onTap: () => go(ProfileScreen(userId: supabase.auth.currentUser!.id))),
        _MenuTile(
            icon: LucideIcons.pencil,
            label: 'Edit Profile',
            onTap: () => go(const EditProfileScreen())),
        _MenuTile(
            icon: LucideIcons.phone,
            label: 'Edit Contact',
            onTap: () => go(const EditContactScreen())),
        const _Group('Trust and help'),
        _MenuTile(
            icon: LucideIcons.shieldCheck,
            label: 'Get verified',
            onTap: () => go(const VerifyScreen())),
        _MenuTile(
            icon: Icons.phone_android,
            label: supabase.auth.currentUser?.phoneConfirmedAt != null
                ? 'Phone number verified'
                : 'Verify phone number',
            onTap: () {
              if (supabase.auth.currentUser?.phoneConfirmedAt != null) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Your phone number is already verified.')));
              } else {
                go(const PhoneEntryScreen(purpose: OtpPurpose.verifyPhone));
              }
            }),
        _MenuTile(
            icon: Icons.notifications_outlined,
            label: 'Notification settings',
            onTap: () => go(const NotificationSettingsScreen())),
        _MenuTile(
            icon: LucideIcons.headset,
            label: 'Support',
            onTap: () => go(const SupportScreen())),
        _MenuTile(
            icon: LucideIcons.ban,
            label: 'Blocked sellers',
            onTap: () => go(const BlockedScreen())),
        _MenuTile(
            icon: LucideIcons.fileText,
            label: 'Terms, Privacy & Rules',
            onTap: () => go(const LegalScreen())),
        _MenuTile(
            icon: LucideIcons.gift,
            label: 'Refer and earn',
            onTap: () => go(const ReferralScreen())),
        _MenuTile(
            icon: LucideIcons.compass,
            label: 'App tour',
            onTap: () => go(const OnboardingScreen())),
        // Admin tools: only accounts listed in public.app_admins see these.
        ValueListenableBuilder<bool>(
          valueListenable: adminNotifier,
          builder: (_, isAdmin, __) => isAdmin
              ? _MenuTile(
                  icon: LucideIcons.sparkles,
                  label: 'Demo listings (testing)',
                  onTap: () => go(const DemoSeedScreen()))
              : const SizedBox.shrink(),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: adminNotifier,
          builder: (_, isAdmin, __) => isAdmin
              ? _MenuTile(
                  icon: LucideIcons.inbox,
                  label: 'Support inbox (admin)',
                  onTap: () => go(const SupportInboxScreen()))
              : const SizedBox.shrink(),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: adminNotifier,
          builder: (_, isAdmin, __) => isAdmin
              ? _MenuTile(
                  icon: LucideIcons.banknote,
                  label: 'Referral approvals (admin)',
                  onTap: () => go(const ReferralAdminScreen()))
              : const SizedBox.shrink(),
        ),
        const SizedBox(height: Sp.x16),
        _MenuTile(
            icon: LucideIcons.logOut,
            label: 'Log Out',
            color: context.sv.error,
            onTap: () => supabase.auth.signOut()),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  final String label;
  const _Group(this.label);

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(Sp.page, Sp.x16, Sp.page, Sp.x4),
      child: Text(label,
          style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: context.sv.textMuted)));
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
    final sv = context.sv;
    final fg = color ?? sv.textPrimary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Sp.page, vertical: 3),
      child: SvCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color?.withOpacity(0.12) ?? sv.surfaceSubtle,
              borderRadius: BorderRadius.circular(Rd.chip),
            ),
            child: Icon(icon, size: 19, color: color ?? sv.brandPrimary),
          ),
          const SizedBox(width: Sp.x12),
          Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w500, color: fg))),
          Icon(LucideIcons.chevronRight, size: 17, color: sv.textMuted),
        ]),
      ),
    );
  }
}
