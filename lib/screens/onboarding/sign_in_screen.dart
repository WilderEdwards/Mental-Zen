import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/core/widgets/page_header.dart';
import 'package:mental_zen/providers/app_providers.dart';

/// Wireframe 02: Sign in / Create account / Reset password.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key, this.isNewAccount = false});

  final bool isNewAccount;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _emailController = TextEditingController(text: 'adi@student.gsu.edu');
  final _passwordController = TextEditingController(text: 'mentalzen123');
  late bool _isNewAccount;

  @override
  void initState() {
    super.initState();
    _isNewAccount = widget.isNewAccount;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = await ref.read(authProvider.notifier).signIn(
          email: _emailController.text,
          password: _passwordController.text,
          isNewAccount: _isNewAccount,
        );
    if (!mounted || !ok) return;
    final user = ref.read(authProvider).user;
    if (user != null && !user.hasCompletedSetup) {
      context.go('/setup');
    } else {
      context.go('/today');
    }
  }

  Future<void> _google() async {
    final ok = await ref.read(authProvider.notifier).signInWithGoogle();
    if (!mounted || !ok) return;
    final user = ref.read(authProvider).user;
    if (user != null && !user.hasCompletedSetup) {
      context.go('/setup');
    } else {
      context.go('/today');
    }
  }

  Future<void> _resetPassword() async {
    final err = await ref
        .read(authProvider.notifier)
        .sendPasswordReset(_emailController.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err ?? 'Password reset link sent to ${_emailController.text.trim()}.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            PageHeader(
              title: _isNewAccount ? 'Create account' : 'Sign in',
              helpTitle: 'Account Sign In',
              helpText:
                  'Sign in with your email and password to keep your mood logs and journal private to your account. You can also reset your password here.',
              onBack: () => context.go('/'),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 40,
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: 'Email address',
                                hintText: 'you@example.com',
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _passwordController,
                              obscureText: true,
                              decoration: const InputDecoration(
                                labelText: 'Password',
                                hintText: 'At least 6 characters',
                              ),
                            ),
                            if (auth.errorMessage != null) ...[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.background,
                                  borderRadius: BorderRadius.circular(12),
                                  border:
                                      Border.all(color: AppColors.secondary),
                                ),
                                child: Text(
                                  auth.errorMessage!,
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 24),
                            ElevatedButton(
                              onPressed: auth.isLoading ? null : _submit,
                              child: auth.isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppColors.background,
                                      ),
                                    )
                                  : Text(_isNewAccount
                                      ? 'Create account'
                                      : 'Sign in'),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: auth.isLoading ? null : _google,
                              child: const Text('Continue with Google'),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(
                                  onPressed: () {
                                    setState(
                                        () => _isNewAccount = !_isNewAccount);
                                  },
                                  child: Text(
                                    _isNewAccount
                                        ? 'I have an account'
                                        : 'Create account',
                                    style: const TextStyle(
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: _resetPassword,
                                  child: const Text(
                                    'Reset password',
                                    style: TextStyle(
                                      color: AppColors.secondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
