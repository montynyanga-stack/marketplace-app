import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'common.dart';
import 'reset_password.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final nameCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final passCtrl = TextEditingController();
  bool isLogin = true;
  bool loading = false;
  String? error;
  String? info;

  @override
  void dispose() {
    nameCtrl.dispose();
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
    if (!isLogin && name.isEmpty) {
      setState(() => error = 'Enter your name.');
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
          data: {'full_name': name},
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isLogin ? 'Welcome back' : 'Create account',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 24),
                if (!isLogin) ...[
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Full name', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                      labelText: 'Email', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                      labelText: 'Password', border: OutlineInputBorder()),
                ),
                if (info != null) ...[
                  const SizedBox(height: 12),
                  Text(info!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.primary)),
                ],
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: loading ? null : submit,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: loading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(isLogin ? 'Log in' : 'Sign up'),
                  ),
                ),
                if (isLogin)
                  TextButton(
                    onPressed: loading
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => ResetPasswordScreen(
                                    email: emailCtrl.text.trim()))),
                    child: const Text('Forgot password?'),
                  ),
                TextButton(
                  onPressed: loading
                      ? null
                      : () => setState(() {
                            isLogin = !isLogin;
                            error = null;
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
    );
  }
}
