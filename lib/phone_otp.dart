import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'phone.dart';

enum OtpPurpose { login, verifyPhone }

/// Supabase Auth creates, sends and checks the code. Savanna never sees or
/// stores it.
Future<void> _sendCode(String e164, OtpPurpose purpose) async {
  if (purpose == OtpPurpose.login) {
    // Never create an account from the login screen.
    await supabase.auth.signInWithOtp(phone: e164, shouldCreateUser: false);
  } else {
    await supabase.auth.updateUser(UserAttributes(phone: e164));
  }
}

/// Offers phone verification once per account, right after the app tour.
Future<void> maybeAskVerifyPhone(BuildContext context) async {
  try {
    final user = supabase.auth.currentUser;
    if (user == null || user.phoneConfirmedAt != null) return;
    final p = await SharedPreferences.getInstance();
    final key = 'phone_prompted_${user.id}';
    if (p.getBool(key) == true) return;
    await p.setBool(key, true);
    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) =>
              const PhoneEntryScreen(purpose: OtpPurpose.verifyPhone)),
    );
  } catch (_) {}
}

class PhoneEntryScreen extends StatefulWidget {
  final OtpPurpose purpose;
  const PhoneEntryScreen({super.key, required this.purpose});

  @override
  State<PhoneEntryScreen> createState() => _PhoneEntryScreenState();
}

class _PhoneEntryScreenState extends State<PhoneEntryScreen> {
  final ctrl = TextEditingController();
  bool busy = false;
  String? error;

  bool get login => widget.purpose == OtpPurpose.login;

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final e164 = toZambianE164(ctrl.text);
    if (e164 == null) {
      setState(() => error =
          'Enter a valid Zambian mobile number (Airtel, MTN or Zamtel).');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await _sendCode(e164, widget.purpose);
      if (!mounted) return;
      setState(() => busy = false);
      await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => OtpScreen(phone: e164, purpose: widget.purpose)),
      );
    } catch (_) {
      if (!mounted) return;
      // The same message for every failure, so nobody can probe which
      // numbers have accounts.
      setState(() {
        busy = false;
        error = 'Could not send a code. Check the number and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
          title: Text(login ? 'Log in with phone' : 'Verify your phone')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        Icon(Icons.sms_outlined, size: 56, color: cs.primary),
        const SizedBox(height: 16),
        Text(
            login
                ? 'Enter your mobile number'
                : 'Verify your phone number',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Text(
            login
                ? 'We will text you a 6-digit code. It only works for numbers already linked to a Savanna account.'
                : 'We will text a 6-digit code to confirm this number is yours. It keeps Savanna safe and lets you log in with a code.',
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
        const SizedBox(height: 22),
        TextField(
          controller: ctrl,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
          ],
          decoration: const InputDecoration(
              labelText: 'Mobile number',
              hintText: '0977 123 456',
              helperText: 'Zambian number: Airtel, MTN or Zamtel',
              prefixIcon: Icon(Icons.phone_android),
              border: OutlineInputBorder()),
          onSubmitted: (_) => busy ? null : send(),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(error!, style: TextStyle(color: cs.error)),
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: busy ? null : send,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Send code', style: TextStyle(fontSize: 16)),
          ),
        ),
        if (!login)
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Not now')),
      ]),
    );
  }
}

class OtpScreen extends StatefulWidget {
  final String phone; // +260...
  final OtpPurpose purpose;
  const OtpScreen({super.key, required this.phone, required this.purpose});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  static const cooldown = 60;
  final ctrl = TextEditingController();
  Timer? timer;
  int left = cooldown;
  bool busy = false, resending = false;
  String? error;

  @override
  void initState() {
    super.initState();
    startTimer();
  }

  @override
  void dispose() {
    timer?.cancel();
    ctrl.dispose();
    super.dispose();
  }

  void startTimer() {
    timer?.cancel();
    setState(() => left = cooldown);
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (left <= 1) {
        t.cancel();
        setState(() => left = 0);
      } else {
        setState(() => left--);
      }
    });
  }

  Future<void> verify() async {
    final code = ctrl.text.trim();
    if (code.length != 6) {
      setState(() => error = 'Enter the 6-digit code.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await supabase.auth.verifyOTP(
        phone: widget.phone,
        token: code,
        type: widget.purpose == OtpPurpose.login
            ? OtpType.sms
            : OtpType.phoneChange,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final nav = Navigator.of(context);
      if (widget.purpose == OtpPurpose.verifyPhone) {
        messenger.showSnackBar(
            const SnackBar(content: Text('Phone number verified')));
      }
      // Logging in switches the app to Home by itself (AuthGate).
      nav.popUntil((r) => r.isFirst);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        busy = false;
        error = 'That code is wrong or has expired.';
      });
    }
  }

  Future<void> resend() async {
    setState(() {
      resending = true;
      error = null;
    });
    try {
      await _sendCode(widget.phone, widget.purpose);
      if (mounted) startTimer();
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not send a new code. Try again soon.');
      }
    } finally {
      if (mounted) setState(() => resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Enter code')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        Icon(Icons.lock_outline, size: 56, color: cs.primary),
        const SizedBox(height: 16),
        const Text('Verify your phone number',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Text('We sent a 6-digit code to ${maskPhone(widget.phone)}',
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
        const SizedBox(height: 24),
        TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: const TextStyle(
              fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: 10),
          decoration: const InputDecoration(
              counterText: '', border: OutlineInputBorder()),
          onChanged: (v) {
            if (v.length == 6 && !busy) verify();
          },
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(error!,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.error)),
          ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: busy ? null : verify,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Verify', style: TextStyle(fontSize: 16)),
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: (left > 0 || resending) ? null : resend,
          child: Text(left > 0 ? 'Resend code in ${left}s' : 'Resend code'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Change number'),
        ),
      ]),
    );
  }
}
