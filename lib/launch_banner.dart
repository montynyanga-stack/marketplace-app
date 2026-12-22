import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Small "Founding Member" badge.
class FoundingBadge extends StatelessWidget {
  const FoundingBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [Color(0xFF7A3E12), Color(0xFFE29433)]),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(LucideIcons.award, size: 15, color: Colors.white),
        SizedBox(width: 5),
        Text('Founding Member',
            style: TextStyle(
                color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

bool _bannerDismissed = false;

/// "Launch Access" banner shown at the top of the feed. Can be closed.
class LaunchBanner extends StatefulWidget {
  const LaunchBanner({super.key});

  @override
  State<LaunchBanner> createState() => _LaunchBannerState();
}

class _LaunchBannerState extends State<LaunchBanner> {
  @override
  Widget build(BuildContext context) {
    if (_bannerDismissed) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 2, 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF7A3E12), Color(0xFFB8641C), Color(0xFFE29433)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.25)),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF7A3E12).withOpacity(0.25),
              blurRadius: 18,
              offset: const Offset(0, 8)),
        ],
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(LucideIcons.award, color: Colors.white, size: 22),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Launch Access: free for a limited time',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700)),
            SizedBox(height: 4),
            Text(
                "You're a Founding Member. Savanna is too good to stay free, so enjoy it while it lasts.",
                style: TextStyle(color: Colors.white, fontSize: 12, height: 1.3)),
          ]),
        ),
        IconButton(
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          tooltip: 'Dismiss',
          onPressed: () => setState(() => _bannerDismissed = true),
          icon: const Icon(LucideIcons.x, color: Colors.white, size: 20),
        ),
      ]),
    );
  }
}
