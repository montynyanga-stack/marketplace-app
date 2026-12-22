import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _doneKey = 'onboarding_done_v1';

/// Shows the app tour once, the first time someone opens the app.
Future<void> maybeShowOnboarding(BuildContext context) async {
  try {
    final p = await SharedPreferences.getInstance();
    if (p.getBool(_doneKey) == true) return;
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
          fullscreenDialog: true, builder: (_) => const OnboardingScreen()),
    );
  } catch (_) {}
}

Future<void> _markDone() async {
  try {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_doneKey, true);
  } catch (_) {}
}

class _Page {
  final IconData icon;
  final String title, text;
  const _Page(this.icon, this.title, this.text);
}

const _pages = <_Page>[
  _Page(LucideIcons.store, 'Welcome to Savanna',
      'Zambia\'s marketplace with a social feel. Browse, sell and chat with people near you, all in one place.'),
  _Page(LucideIcons.house, 'Home and Market',
      'Home is your feed of new products. Market is where you search and filter by category to find exactly what you want.'),
  _Page(LucideIcons.tag, 'Sell in a minute',
      'Tap "What are you selling?" on Home, add photos, a name and a price. Sellers share their location to keep everyone safe, and verified sellers earn a blue tick.'),
  _Page(LucideIcons.megaphone, 'Can\'t find it? Request it',
      'Post what you need in "Wanted". Sellers who have it get a message and send you offers. You choose who to chat with.'),
  _Page(LucideIcons.shieldCheck, 'Chat and stay safe',
      'Chat with sellers inside the app and pay only when your item is delivered. Need help? Message Support from the Account tab.'),
];

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final ctrl = PageController();
  int index = 0;

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  Future<void> close() async {
    await _markDone();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final last = index == _pages.length - 1;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) close();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: close,
                child: Text(last ? 'Close' : 'Skip'),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: ctrl,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => index = i),
                itemBuilder: (_, i) {
                  final p = _pages[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 128,
                          height: 128,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                cs.primary,
                                const Color(0xFFC9A24A),
                              ],
                            ),
                          ),
                          child: Icon(p.icon, size: 60, color: Colors.white),
                        ),
                        const SizedBox(height: 32),
                        Text(p.title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontSize: 26, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 14),
                        Text(p.text,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 16,
                                height: 1.5,
                                color: cs.onSurfaceVariant)),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _pages.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == index ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == index
                          ? cs.primary
                          : cs.outlineVariant.withOpacity(0.8),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    if (last) {
                      close();
                    } else {
                      ctrl.nextPage(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(last ? 'Get started' : 'Next',
                        style: const TextStyle(fontSize: 16)),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
