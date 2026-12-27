/// Manages AppLock pause/resume lifecycle state so Android system overlays
/// (such as BiometricPrompt) do not re-trigger app locking on dismiss.
class AppLockResumePolicy {
  final DateTime Function() now;
  final Duration graceWindow;

  bool isPromptingUnlock = false;
  DateTime? pausedAt;
  DateTime? lastUnlockedAt;

  AppLockResumePolicy({
    DateTime Function()? now,
    this.graceWindow = const Duration(seconds: 3),
  }) : now = now ?? DateTime.now;

  void onPaused() {
    // Ignore lifecycle pause transitions triggered by our own unlock / BiometricPrompt dialog.
    if (isPromptingUnlock) return;
    pausedAt ??= now();
  }

  bool shouldCheckLockOnResume() {
    if (isPromptingUnlock) return false;
    final unlockedAt = lastUnlockedAt;
    if (unlockedAt != null && now().difference(unlockedAt) < graceWindow) {
      pausedAt = null;
      return false;
    }
    return true;
  }

  bool shouldLockForElapsedTimeout(int timeoutMinutes) {
    final paused = pausedAt;
    if (paused == null) return false;
    return now().difference(paused).inMinutes >= timeoutMinutes;
  }

  /// Clears [pausedAt] after a resume check completes without locking so a
  /// brief earlier backgrounding never lingers and causes a premature lock later.
  void onResumeChecked({required bool locked}) {
    if (!locked) {
      pausedAt = null;
    }
  }

  void beginUnlockPrompt() {
    isPromptingUnlock = true;
  }

  void onUnlocked() {
    lastUnlockedAt = now();
    pausedAt = null;
  }

  void endUnlockPrompt({required bool unlocked}) {
    if (unlocked) {
      onUnlocked();
    }
    isPromptingUnlock = false;
  }
}
