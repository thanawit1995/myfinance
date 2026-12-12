import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/security/app_lock_resume_policy.dart';

void main() {
  group('AppLockResumePolicy', () {
    test('ignores Android BiometricPrompt pause/resume loop even when timeoutMinutes is 0', () {
      var fakeNow = DateTime(2026, 12, 12, 13, 0, 0);
      final policy = AppLockResumePolicy(now: () => fakeNow);

      // 1. User leaves the app for 5 minutes -> genuine pause recorded
      policy.onPaused();
      fakeNow = fakeNow.add(const Duration(minutes: 5));

      // 2. User returns to the app -> resume triggers unlock prompt
      expect(policy.shouldCheckLockOnResume(), isTrue);
      expect(policy.shouldLockForElapsedTimeout(0), isTrue);

      // 3. System BiometricPrompt opens -> Android sends AppLifecycleState.paused
      policy.beginUnlockPrompt();
      fakeNow = fakeNow.add(const Duration(seconds: 1));
      policy.onPaused(); // Must NOT overwrite or set pausedAt while prompting!

      // 4. User scans fingerprint successfully -> dialog dismisses -> Android sends resumed
      fakeNow = fakeNow.add(const Duration(seconds: 1));
      policy.endUnlockPrompt(unlocked: true);

      // Immediate resumed callback from BiometricPrompt dismissal must NOT re-lock
      expect(policy.shouldCheckLockOnResume(), isFalse);
      expect(policy.shouldLockForElapsedTimeout(0), isFalse);
    });

    test('locks again normally after backgrounding past graceWindow and timeout', () {
      var fakeNow = DateTime(2026, 12, 12, 13, 0, 0);
      final policy = AppLockResumePolicy(now: () => fakeNow);

      policy.beginUnlockPrompt();
      policy.endUnlockPrompt(unlocked: true);

      // Leave the app cleanly after grace window
      fakeNow = fakeNow.add(const Duration(seconds: 5));
      policy.onPaused();
      fakeNow = fakeNow.add(const Duration(minutes: 2));

      expect(policy.shouldCheckLockOnResume(), isTrue);
      expect(policy.shouldLockForElapsedTimeout(1), isTrue);
      expect(policy.shouldLockForElapsedTimeout(5), isFalse);
    });
  });
}
