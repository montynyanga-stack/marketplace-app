import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

const _yangoPackage = 'com.yandex.yango';
final _playUrl =
    Uri.parse('https://play.google.com/store/apps/details?id=$_yangoPackage');
final _webUrl = Uri.parse('https://yango.com/en_int/');
// Browsers cannot see which apps are installed, so on the web version we
// ask Android to open Yango through an intent link.
final _webIntent = Uri.parse(
    'intent://#Intent;action=android.intent.action.MAIN;category=android.intent.category.LAUNCHER;package=$_yangoPackage;end');

/// "Hire Rider": opens the Yango app. There are no riders registered in
/// Savanna yet, so buyers are sent to Yango.
class HireRiderButton extends StatelessWidget {
  const HireRiderButton({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () => hireRider(context),
        icon: const Icon(LucideIcons.bike, size: 20),
        label: const Text('Hire a rider for delivery'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(46),
          foregroundColor: Theme.of(context).colorScheme.primary,
          backgroundColor:
              Theme.of(context).colorScheme.primary.withOpacity(0.06),
        ),
      ),
    );
  }
}

Future<bool> _openInstalledApp() async {
  try {
    final intent = AndroidIntent(
      action: 'android.intent.action.MAIN',
      category: 'android.intent.category.LAUNCHER',
      package: _yangoPackage,
      flags: <int>[0x10000000], // FLAG_ACTIVITY_NEW_TASK
    );
    if (await intent.canResolveActivity() != true) return false;
    await intent.launch();
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> hireRider(BuildContext context) async {
  if (!kIsWeb) {
    // Android app: open Yango if it is installed.
    if (await _openInstalledApp()) return;
    if (!context.mounted) return;
    await _choices(context, web: false);
  } else {
    await _choices(context, web: true);
  }
}

Future<void> _open(BuildContext context, Uri url, {bool self = false}) async {
  try {
    final ok = await launchUrl(url,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: self ? '_self' : '_blank');
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not open that.')));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not open that.')));
    }
  }
}

Future<void> _choices(BuildContext context, {required bool web}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              web
                  ? 'Hire a rider with Yango'
                  : 'Yango is not installed on this phone',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          if (web)
            ListTile(
              leading: const Icon(LucideIcons.externalLink),
              title: const Text('Open the Yango app'),
              subtitle: const Text('If you have it installed'),
              onTap: () {
                Navigator.pop(ctx);
                _open(context, _webIntent, self: true);
              },
            ),
          ListTile(
            leading: const Icon(LucideIcons.globe),
            title: const Text('Open Yango in the browser'),
            onTap: () {
              Navigator.pop(ctx);
              _open(context, _webUrl);
            },
          ),
          ListTile(
            leading: const Icon(LucideIcons.store),
            title: const Text('Get Yango on Google Play'),
            onTap: () {
              Navigator.pop(ctx);
              _open(context, _playUrl);
            },
          ),
        ]),
      ),
    ),
  );
}
