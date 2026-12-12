import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../security/auth_provider.dart';
import '../theme/vault_theme.dart';

class PinLockDialog extends ConsumerStatefulWidget {
  final VoidCallback onUnlocked;
  final String title;
  final bool canCancel;
  final bool autoTriggerBiometric;

  const PinLockDialog({
    super.key,
    required this.onUnlocked,
    this.title = 'กรุณาใส่รหัส PIN 6 หลัก',
    this.canCancel = true,
    this.autoTriggerBiometric = true,
  });

  static Future<bool> show(
    BuildContext context, {
    bool canCancel = true,
    String? title,
    bool autoTriggerBiometric = true,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: canCancel,
      builder: (ctx) => PopScope(
        canPop: canCancel,
        child: PinLockDialog(
          onUnlocked: () => Navigator.of(ctx).pop(true),
          canCancel: canCancel,
          title: title ?? 'กรุณาใส่รหัส PIN 6 หลัก',
          autoTriggerBiometric: autoTriggerBiometric,
        ),
      ),
    );
    return result ?? false;
  }

  @override
  ConsumerState<PinLockDialog> createState() => _PinLockDialogState();
}

class _PinLockDialogState extends ConsumerState<PinLockDialog> {
  String _enteredPin = '';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.autoTriggerBiometric) {
      _tryBiometric();
    }
  }

  Future<void> _tryBiometric() async {
    final authService = ref.read(authServiceProvider);
    final enabled = await authService.isBiometricsEnabled();
    if (enabled) {
      final success = await authService.authenticateBiometric();
      if (success && mounted) {
        widget.onUnlocked();
      }
    }
  }

  void _onKeyPress(String key) {
    final authService = ref.read(authServiceProvider);
    if (authService.isLockedOut) {
      setState(() {
        _errorMessage = 'ใส่รหัสผิดเกินกำหนด กรุณารอ ${authService.remainingLockoutSeconds} วินาที';
      });
      return;
    }

    if (_enteredPin.length < 6) {
      setState(() {
        _enteredPin += key;
        _errorMessage = null;
      });

      if (_enteredPin.length == 6) {
        _verifyPin();
      }
    }
  }

  void _onBackspace() {
    if (_enteredPin.isNotEmpty) {
      setState(() {
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
        _errorMessage = null;
      });
    }
  }

  Future<void> _verifyPin() async {
    final authService = ref.read(authServiceProvider);
    if (authService.isLockedOut) {
      setState(() {
        _enteredPin = '';
        _errorMessage = 'ใส่รหัสผิดเกินกำหนด กรุณารอ ${authService.remainingLockoutSeconds} วินาที';
      });
      return;
    }

    final isCorrect = await authService.verifyPin(_enteredPin);

    if (isCorrect) {
      if (mounted) {
        widget.onUnlocked();
      }
    } else {
      setState(() {
        _enteredPin = '';
        if (authService.isLockedOut) {
          _errorMessage = 'ใส่รหัสผิดเกิน 5 ครั้ง กรุณารอ ${authService.remainingLockoutSeconds} วินาที';
        } else {
          _errorMessage = 'รหัส PIN ไม่ถูกต้อง กรุณาลองใหม่อีกครั้ง';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final surface = VaultTheme.surface(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final negative = VaultTheme.negative(context);
    final isDark = VaultTheme.isDark(context);

    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          final char = event.character;
          if (char != null && RegExp(r'^[0-9]$').hasMatch(char)) {
            _onKeyPress(char);
            return KeyEventResult.handled;
          } else if (event.logicalKey == LogicalKeyboardKey.backspace) {
            _onBackspace();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: SafeArea(
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Material(
              color: surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: BorderSide(color: border.withValues(alpha: isDark ? 0.7 : 0.85), width: 0.9),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: isDark ? 0.2 : 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.lock_outline, size: 30, color: accent),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          widget.title,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: primaryText,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(6, (index) {
                            final isFilled = index < _enteredPin.length;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              margin: const EdgeInsets.symmetric(horizontal: 8),
                              width: 15,
                              height: 15,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isFilled ? accent : Colors.transparent,
                                border: Border.all(
                                  color: isFilled
                                      ? accent
                                      : VaultTheme.mutedText(context).withValues(alpha: 0.65),
                                  width: 1.8,
                                ),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 22,
                          child: _errorMessage != null
                              ? Text(
                                  _errorMessage!,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    color: negative,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  textAlign: TextAlign.center,
                                )
                              : null,
                        ),
                        const SizedBox(height: 14),
                        _buildRow(['1', '2', '3']),
                        const SizedBox(height: 12),
                        _buildRow(['4', '5', '6']),
                        const SizedBox(height: 12),
                        _buildRow(['7', '8', '9']),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            SizedBox(
                              width: 64,
                              height: 64,
                              child: IconButton(
                                icon: Icon(Icons.fingerprint, size: 28, color: accent),
                                onPressed: _tryBiometric,
                                tooltip: 'สแกนลายนิ้วมือ',
                              ),
                            ),
                            _buildKey('0'),
                            SizedBox(
                              width: 64,
                              height: 64,
                              child: IconButton(
                                icon: Icon(
                                  Icons.backspace_outlined,
                                  size: 24,
                                  color: secondaryText,
                                ),
                                onPressed: _onBackspace,
                                tooltip: 'ลบ',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (widget.canCancel)
                          TextButton.icon(
                            icon: Icon(Icons.arrow_back, size: 18, color: secondaryText),
                            label: Text(
                              'ยกเลิก / ย้อนกลับ',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                color: secondaryText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onPressed: () => Navigator.of(context).pop(false),
                          ),
                      ],
                    ),
                  ),
                  if (widget.canCancel)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: IconButton(
                        icon: Icon(Icons.close, color: secondaryText),
                        tooltip: 'ปิดหน้าต่าง',
                        onPressed: () => Navigator.of(context).pop(false),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRow(List<String> keys) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: keys.map((k) => _buildKey(k)).toList(),
    );
  }

  Widget _buildKey(String text) {
    final isDark = VaultTheme.isDark(context);
    return SizedBox(
      width: 64,
      height: 64,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          shape: const CircleBorder(),
          padding: EdgeInsets.zero,
          backgroundColor: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.55 : 0.45),
          foregroundColor: VaultTheme.primaryText(context),
          side: BorderSide(
            color: VaultTheme.border(context).withValues(alpha: isDark ? 0.8 : 0.9),
            width: 0.9,
          ),
        ),
        onPressed: () => _onKeyPress(text),
        child: Text(
          text,
          style: VaultTheme.tabular(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: VaultTheme.primaryText(context),
          ),
        ),
      ),
    );
  }
}
