import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/sync/auth_service.dart';
import '../../core/theme/vault_theme.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _loading = false;
  String? _error;

  Future<void> _signInWithGoogle() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authServiceProvider).signInWithGoogle();
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _signOut() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authServiceProvider).signOut();
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _continueToApp() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacementNamed('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final accent = VaultTheme.accent(context);
    final positive = VaultTheme.positive(context);
    final user = ref.watch(currentUserProvider);
    final isLoggedIn = user != null;

    ref.listen<User?>(currentUserProvider, (prev, next) {
      if (prev == null && next != null && mounted) {
        setState(() {
          _loading = false;
          _error = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: positive,
            content: Text(
              isThai
                  ? 'เข้าสู่ระบบด้วย Google สำเร็จ (${next.email ?? "Google Account"})'
                  : 'Signed in with Google successfully (${next.email ?? "Google Account"})',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
            ),
          ),
        );
      }
    });

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.background(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          isThai ? 'บัญชี Google & ซิงค์ข้อมูล' : 'Google Account & Sync',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: (isLoggedIn ? positive : accent).withValues(alpha: 0.4),
                        width: 2,
                      ),
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Icon(
                          Icons.account_balance_wallet_rounded,
                          size: 42,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'OURS',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.8,
                      color: VaultTheme.primaryText(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isThai
                        ? 'เข้าสู่ระบบเพื่อสำรองและซิงค์ข้อมูลข้ามอุปกรณ์อัตโนมัติ'
                        : 'Sign in to automatically backup and sync data across devices',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      color: VaultTheme.secondaryText(context),
                      fontSize: 13.5,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),

                  if (isLoggedIn) ...[
                    Container(
                      key: const Key('login_success_card'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: VaultTheme.surface(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: positive.withValues(alpha: isDark ? 0.55 : 0.45),
                          width: 1.2,
                        ),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: positive.withValues(alpha: isDark ? 0.22 : 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.check_circle_rounded,
                              color: positive,
                              size: 34,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            isThai ? 'เข้าสู่ระบบสำเร็จ' : 'Signed In Successfully',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: positive,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: positive.withValues(alpha: isDark ? 0.14 : 0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              user.email ?? 'Google Account',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: VaultTheme.primaryText(context),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            isThai
                                ? 'บัญชี Google เชื่อมต่อแล้ว ระบบซิงค์คลาวด์อัตโนมัติพร้อมทำงาน'
                                : 'Your Google account is connected and automatic cloud sync is active.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 12.5,
                              color: VaultTheme.secondaryText(context),
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: positive,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onPressed: _continueToApp,
                              icon: const Icon(Icons.arrow_forward_rounded, size: 19),
                              label: Text(
                                isThai ? 'กลับไปใช้งานแอป' : 'Continue to App',
                                style: const TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: _loading ? null : _signOut,
                            icon: Icon(Icons.logout_rounded, size: 17, color: VaultTheme.negative(context)),
                            label: Text(
                              isThai ? 'ออกจากระบบ' : 'Sign Out',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                color: VaultTheme.negative(context),
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    Container(
                      key: const Key('login_prompt_card'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: VaultTheme.surface(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: VaultTheme.border(context)),
                      ),
                      child: Column(
                        children: [
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: isDark ? Colors.white : VaultTheme.primaryText(context),
                                foregroundColor: isDark ? Colors.black87 : Colors.white,
                                minimumSize: const Size(0, 48),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              onPressed: _loading ? null : _signInWithGoogle,
                              icon: _loading
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: isDark ? Colors.black87 : Colors.white,
                                      ),
                                    )
                                  : Image.asset(
                                      'assets/images/google_logo.png',
                                      width: 20,
                                      height: 20,
                                      errorBuilder: (_, _, _) => const Icon(Icons.login_rounded, size: 20),
                                    ),
                              label: Text(
                                _loading
                                    ? (isThai
                                        ? 'กำลังเปิดหน้าต่างเข้าสู่ระบบ Google...'
                                        : 'Opening Google Sign-In...')
                                    : (isThai ? 'เข้าสู่ระบบด้วย Google' : 'Sign in with Google'),
                                style: const TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: VaultTheme.negative(context).withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _error!,
                                style: TextStyle(
                                  color: VaultTheme.negative(context),
                                  fontSize: 12,
                                  fontFamily: VaultTheme.fontFamily,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          Divider(color: VaultTheme.border(context), height: 1),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _continueToApp,
                            child: Text(
                              isThai ? 'ข้ามและใช้งานแบบออฟไลน์' : 'Continue offline (no sync)',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                color: VaultTheme.secondaryText(context),
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Text(
                            isThai
                                ? 'โหมดออฟไลน์: ข้อมูลอยู่เฉพาะในอุปกรณ์นี้'
                                : 'Offline mode: data stays on this device only',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              color: VaultTheme.mutedText(context),
                              fontSize: 11.5,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
