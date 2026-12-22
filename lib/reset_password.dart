import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'design.dart';

class ResetPasswordScreen extends StatefulWidget {
  final String email;
  const ResetPasswordScreen({super.key, this.email = ''});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  late final TextEditingController emailCtrl =
      TextEditingController(text: widget.email);
  final codeCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  bool codeSent = false;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    emailCtrl.dispose();
    codeCtrl.dispose();
    passCtrl.dispose();
    super.dispose();
  }

  Future<void> sendCode() async {
    final email = emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => error = 'Enter your email address.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await supabase.auth.resetPasswordForEmail(email);
      if (mounted) setState(() => codeSent = true);
    } on AuthException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (e) {
      if (mounted) setState(() => error = 'Could not send the code. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> confirm() async {
    final code = codeCtrl.text.trim();
    final pass = passCtrl.text;
    if (code.isEmpty) {
      setState(() => error = 'Enter the code from your email.');
      return;
    }
    if (pass.length < 6) {
      setState(() => error = 'New password must be 6+ characters.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await supabase.auth.verifyOTP(
        email: emailCtrl.text.trim(),
        token: code,
        type: OtpType.recovery,
      );
      await supabase.auth.updateUser(UserAttributes(password: pass));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Password changed.')));
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } on AuthException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (e) {
      if (mounted) setState(() => error = 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool hidePass = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            codeSent
                ? 'We sent a code to your email. Enter it below with a new password.'
                : 'Enter your email and we will send you a code.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: emailCtrl,
            enabled: !codeSent,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
                labelText: 'Email', prefixIcon: Icon(LucideIcons.mail)),
          ),
          if (codeSent) ...[
            const SizedBox(height: 12),
            TextField(
              controller: codeCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Code from email',
                  prefixIcon: Icon(LucideIcons.keyRound)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: passCtrl,
              obscureText: hidePass,
              decoration: InputDecoration(
                  labelText: 'New password',
                  prefixIcon: const Icon(LucideIcons.lockKeyhole),
                  suffixIcon: IconButton(
                    tooltip: hidePass ? 'Show password' : 'Hide password',
                    icon: Icon(
                        hidePass ? LucideIcons.eye : LucideIcons.eyeOff),
                    onPressed: () => setState(() => hidePass = !hidePass),
                  )),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: busy ? null : (codeSent ? confirm : sendCode),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(busy
                  ? 'Please wait...'
                  : (codeSent ? 'Change password' : 'Send code')),
            ),
          ),
          if (codeSent)
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                        codeSent = false;
                        error = null;
                      }),
              child: const Text('Use a different email'),
            ),
        ],
      ),
    );
  }
}
