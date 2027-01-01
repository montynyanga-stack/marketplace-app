import 'referral_rules.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'reset_password.dart';
import 'legal.dart';
import 'phone_otp.dart';

// Colours taken from the Savanna icon.
const _amber = Color(0xFFF04438);
const _deepBrown = Color(0xFF7D1020);
const _ink = Color(0xFF120903);

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final nameCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  bool hidePass = true;
  StreamSubscription<AuthState>? authSub;
  bool isLogin = true;
  bool agreed = false;
  bool loading = false;
  String? error;
  String? info;

  @override
  void initState() {
    super.initState();
    // Shows errors that come back from the Google sign-in page.
    authSub = supabase.auth.onAuthStateChange.listen((_) {},
        onError: (Object e) {
      if (mounted) {
        setState(() => error = 'Google sign-in did not finish. Try again.');
      }
    });
  }

  @override
  void dispose() {
    authSub?.cancel();
    confirmCtrl.dispose();
    nameCtrl.dispose();
    phoneCtrl.dispose();
    emailCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final email = emailCtrl.text.trim();
    final pass = passCtrl.text;
    final name = nameCtrl.text.trim();

    if (email.isEmpty || pass.length < 6) {
      setState(() => error = 'Enter an email and a password of 6+ characters.');
      return;
    }
    final phone = phoneCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (!isLogin && !isZambianMobile(phone)) {
      setState(() => error = 'Enter a valid Airtel, MTN or Zamtel number.');
      return;
    }
    if (!isLogin && name.isEmpty) {
      setState(() => error = 'Enter your name.');
      return;
    }

    if (!isLogin && !agreed) {
      setState(() => error = 'Please tick the box to accept the Terms, Privacy Policy and Community Rules.');
      return;
    }

    if (!isLogin && pass != confirmCtrl.text) {
      setState(() => error = 'The passwords do not match.');
      return;
    }

    setState(() {
      loading = true;
      error = null;
      info = null;
    });

    try {
      if (isLogin) {
        await supabase.auth.signInWithPassword(email: email, password: pass);
      } else {
        final res = await supabase.auth.signUp(
          email: email,
          password: pass,
          data: {'full_name': name, 'phone': phone},
        );
        if (res.session == null && mounted) {
          setState(() {
            isLogin = true;
            info = 'Check your email and tap the confirmation link. '
                'Then come back and log in.';
          });
        }
      }
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => error = e.message.toLowerCase().contains('not confirmed')
            ? 'Confirm your email first. Check your inbox and spam folder.'
            : e.message);
      }
    } catch (e) {
      if (mounted) setState(() => error = 'Something went wrong: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> google() async {
    setState(() {
      error = null;
      info = null;
    });
    try {
      await supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kIsWeb
            ? '${Uri.base.origin}${Uri.base.path}'
            : 'savanna://login-callback',
      );
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not open Google sign-in. Try again.');
      }
    }
  }

  InputDecoration field(String label, IconData icon, {Widget? suffix}) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final accent = dark ? _amber : _deepBrown;
    OutlineInputBorder line(Color c, double w) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide(color: c, width: w));
    return InputDecoration(
      labelText: label,
      floatingLabelStyle:
          TextStyle(color: accent, fontWeight: FontWeight.w700),
      prefixIcon: Icon(icon, color: accent),
      suffixIcon: suffix,
      filled: true,
      fillColor: cs.surfaceContainerLowest,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      enabledBorder: line(_amber, 2),
      focusedBorder: line(accent, 3),
    );
  }

  Widget passwordField(TextEditingController c, String label,
      {required bool last}) {
    return TextField(
      controller: c,
      obscureText: hidePass,
      textInputAction: last ? TextInputAction.done : TextInputAction.next,
      autofillHints: [
        isLogin ? AutofillHints.password : AutofillHints.newPassword
      ],
      onSubmitted: last && !loading ? (_) => submit() : null,
      decoration: field(
        label,
        LucideIcons.lockKeyhole,
        suffix: IconButton(
          tooltip: hidePass ? 'Show password' : 'Hide password',
          icon: Icon(hidePass
              ? LucideIcons.eye
              : LucideIcons.eyeOff),
          onPressed: () => setState(() => hidePass = !hidePass),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final cs = base.colorScheme.copyWith(
        primary:
            base.brightness == Brightness.dark ? _amber : _deepBrown);
    return Theme(
      data: base.copyWith(colorScheme: cs),
      child: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // The artwork has wide empty margins, so it is scaled up.
                    SizedBox(
                      height: 120,
                      child: Transform.scale(
                        scale: 2,
                        child: Image.asset('savanna-icon-foreground.png',
                            excludeFromSemantics: true),
                      ),
                    ),
                    const Text(
                      'Savanna',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: _amber,
                          fontSize: 36,
                          fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      isLogin ? 'Welcome back' : 'Create account',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: 30, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isLogin
                          ? 'Log in to Savanna to buy and sell'
                          : 'Join Savanna to buy and sell',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 28),
                    if (!isLogin) ...[
                      TextField(
                        controller: nameCtrl,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.name],
                        decoration: field('Full name', LucideIcons.userRound),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!isLogin) ...[
                      TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        decoration: field('Mobile number', LucideIcons.phone),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: field('Email', LucideIcons.mail),
                    ),
                    const SizedBox(height: 12),
                    passwordField(passCtrl, 'Password', last: isLogin),
                    if (!isLogin) ...[
                      const SizedBox(height: 12),
                      passwordField(confirmCtrl, 'Confirm password',
                          last: true),
                    ],
                    if (isLogin)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: loading
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => ResetPasswordScreen(
                                          email: emailCtrl.text.trim()))),
                          child: const Text('Forgot password?'),
                        ),
                      ),
                    if (isLogin)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: loading
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => const PhoneEntryScreen(
                                          purpose: OtpPurpose.login))),
                          child: const Text('Log in with a phone code'),
                        ),
                      ),
                    if (info != null) ...[
                      const SizedBox(height: 12),
                      Text(info!, style: TextStyle(color: cs.primary)),
                    ],
                    if (error != null) ...[
                      const SizedBox(height: 12),
                      Text(error!, style: TextStyle(color: cs.error)),
                    ],
                    if (!isLogin)
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Checkbox(
                          value: agreed,
                          activeColor: _amber,
                          checkColor: _ink,
                          onChanged: (v) => setState(() => agreed = v ?? false),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => const LegalScreen())),
                            child: const Padding(
                              padding: EdgeInsets.only(top: 12),
                              child: Text(
                                  'I agree to the Terms, Privacy Policy and Community Rules (tap to read)',
                                  style: TextStyle(
                                      fontSize: 13,
                                      decoration: TextDecoration.underline)),
                            ),
                          ),
                        ),
                      ]),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: loading ? null : submit,
                      style: FilledButton.styleFrom(
                          backgroundColor: _amber,
                          foregroundColor: _ink,
                          minimumSize: const Size.fromHeight(56),
                          textStyle: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800)),
                      child: loading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : Text(isLogin ? 'Log in' : 'Sign up'),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        const Expanded(
                            child: Divider(color: _amber, thickness: 2)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text('or',
                              style: TextStyle(color: cs.onSurfaceVariant)),
                        ),
                        const Expanded(
                            child: Divider(color: _amber, thickness: 2)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: loading ? null : google,
                      style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: _amber, width: 2),
                          minimumSize: const Size.fromHeight(56),
                          textStyle: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                      child: const Text('Continue with Google'),
                    ),
                    const SizedBox(height: 20),
                    TextButton(
                      onPressed: loading
                          ? null
                          : () => setState(() {
                                isLogin = !isLogin;
                                error = null;
                                confirmCtrl.clear();
                              }),
                      child: Text(isLogin
                          ? 'New here? Create an account'
                          : 'Have an account? Log in'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
