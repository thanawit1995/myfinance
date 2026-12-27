import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import '../database/database_provider.dart';
import '../security/app_lock_resume_policy.dart';
import '../security/auth_provider.dart';
import '../services/notification_schedule_planner.dart';
import '../services/notification_service.dart';
import '../services/share_intent_service.dart';
import '../services/widget_service.dart';
import '../sync/sync_service.dart';
import '../theme/app_theme_style.dart';
import '../theme/vault_theme.dart';
import '../utils/web_safe_area.dart';
import 'pin_lock_dialog.dart';
import '../../features/accounts/presentation/credit_card_summary_screen.dart';
import '../../features/auth/sync_status_widget.dart';
import '../../features/budget/data/special_project_mode_provider.dart';
import '../../features/home/presentation/vault_home_screen.dart';
import '../../features/insurance/presentation/insurance_policies_screen.dart';
import '../../features/money/presentation/money_screen.dart';
import '../../features/investments/data/market_price_sync_controller.dart';
import '../../features/investments/presentation/portfolio_screen.dart';
import '../../features/plan/presentation/plan_screen.dart';
import '../../features/recurring/presentation/recurring_rules_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/slip_scanner/domain/slip_parse_result.dart';
import '../../features/slip_scanner/presentation/slip_scan_review_sheet.dart';
import '../../features/transactions/presentation/quick_add_screen.dart';
import '../../l10n/app_localizations.dart';

class MainShell extends ConsumerStatefulWidget {
  final Locale currentLocale;
  final ValueChanged<Locale> onLocaleChanged;
  final ThemeMode currentThemeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final AppThemeStyle currentThemeStyle;
  final ValueChanged<AppThemeStyle>? onThemeStyleChanged;

  const MainShell({
    super.key,
    required this.currentLocale,
    required this.onLocaleChanged,
    required this.currentThemeMode,
    required this.onThemeModeChanged,
    this.currentThemeStyle = AppThemeStyle.vault,
    this.onThemeStyleChanged,
  });

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> with WidgetsBindingObserver {
  int _currentIndex = 0;
  int _moneyInitialTabIndex = 0;
  int _moneyActiveSubTab = 0;
  final List<({int tabIndex, int moneySubTab})> _navHistory = [];
  double _edgeDragDx = 0.0;
  final AppLockResumePolicy _lockPolicy = AppLockResumePolicy();
  DateTime? _lastBackPressTime;
  Timer? _dailySyncTimer;
  StreamSubscription<Uri?>? _widgetClickSub;
  StreamSubscription<String>? _notificationClickSub;
  StreamSubscription<SharedSlipImage>? _sharedImageSub;
  bool _pendingWidgetQuickAdd = false;
  bool _isOpeningQuickAddFromWidget = false;
  String? _pendingNotificationPayload;
  bool _isHandlingNotificationRoute = false;
  SharedSlipImage? _pendingSharedSlip;
  bool _isHandlingSharedSlip = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    if (!kIsWeb && Platform.isAndroid) {
      _widgetClickSub = HomeWidget.widgetClicked.listen(_handleWidgetLaunchUri);
      _notificationClickSub =
          NotificationService.onNotificationTap.listen(_handleNotificationTap);
      ShareIntentService.initialize();
      _sharedImageSub =
          ShareIntentService.onSharedImage.listen(_handleSharedSlipImage);
    }

    // Check PIN / Biometrics on app launch and process recurring rules
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _checkAppLockOnStartup();

      if (!kIsWeb && Platform.isAndroid && mounted) {
        try {
          final initialUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
          if (initialUri != null) {
            _pendingWidgetQuickAdd = true;
          }
        } catch (_) {}
        final launchPayload = NotificationService.consumeInitialPayload();
        if (launchPayload != null) {
          _pendingNotificationPayload = launchPayload;
        }
        final initialShared =
            await ShareIntentService.consumeInitialSharedImage();
        if (initialShared != null) {
          _pendingSharedSlip = initialShared;
        }
      }
      if (_pendingWidgetQuickAdd && mounted) {
        await _maybeOpenQuickAddFromWidget();
      } else if (_pendingSharedSlip != null && mounted) {
        await _maybeHandlePendingSharedSlip();
      } else if (_pendingNotificationPayload != null && mounted) {
        await _maybeRouteNotificationPayload();
      }

      try {
        final repaired = await ref.read(recurringTransactionsDaoProvider).repairErroneousAutoPostsAndAlignDates();
        bool isSyncing = false;
        try {
          final syncState = ref.read(syncServiceProvider);
          isSyncing = syncState.status == SyncStatus.syncing || syncState.isBackgroundSyncing;
        } catch (_) {}

        int posted = 0;
        if (!isSyncing) {
          posted = await ref.read(recurringTransactionsDaoProvider).processDueRules();
        }
        if ((repaired.isNotEmpty || posted > 0) && mounted) {
          ref.read(transactionsVersionProvider.notifier).state++;
        }
      } catch (e) {
        debugPrint('Error processing recurring rules: $e');
      }

      await _syncHomeWidget();
      await _syncNotifications();

      // Run once-per-day background market price auto-sync after startup cloud pull settles
      _runDailyAutoMarketPriceSync();
    });
  }

  @override
  void didUpdateWidget(covariant MainShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentLocale != widget.currentLocale ||
        oldWidget.currentThemeMode != widget.currentThemeMode ||
        oldWidget.currentThemeStyle != widget.currentThemeStyle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncHomeWidget();
        if (oldWidget.currentLocale != widget.currentLocale) {
          _syncNotifications();
        }
      });
    }
  }

  Future<void> _syncNotifications() async {
    if (!mounted || kIsWeb || !Platform.isAndroid) return;
    try {
      await NotificationService.resyncFromDatabase(
        ref.read(databaseProvider),
        isThai: widget.currentLocale.languageCode == 'th',
      );
    } catch (_) {}
  }

  void _handleNotificationTap(String payload) {
    _pendingNotificationPayload = payload;
    if (mounted) {
      _maybeRouteNotificationPayload();
    }
  }

  Future<void> _maybeRouteNotificationPayload() async {
    final payload = _pendingNotificationPayload;
    if (!mounted ||
        payload == null ||
        _isHandlingNotificationRoute ||
        _lockPolicy.isPromptingUnlock) {
      return;
    }
    _pendingNotificationPayload = null;
    _isHandlingNotificationRoute = true;
    try {
      final auth = ref.read(authServiceProvider);
      final isPinLockOn = await auth.isPinLockEnabled();
      if (isPinLockOn && !auth.isSessionUnlocked) {
        if (!mounted) return;
        await _promptAppUnlock(canCancel: false);
        if (!auth.isSessionUnlocked) return;
      }
      if (!mounted) return;

      Widget? target;
      switch (payload) {
        case ScheduledNotificationItem.payloadCreditCards:
          final accounts = await ref.read(accountsDaoProvider).getActiveAccounts();
          final firstCc =
              accounts.where((a) => a.accountType == 'credit_card').firstOrNull;
          if (firstCc != null) {
            target = CreditCardSummaryScreen(account: firstCc);
          } else {
            await _onTabSelected(1, moneyTabIndex: 1, recordHistory: false);
          }
          break;
        case ScheduledNotificationItem.payloadRecurring:
          target = const RecurringRulesScreen();
          break;
        case ScheduledNotificationItem.payloadInsurance:
          target = const InsurancePoliciesScreen();
          break;
        default:
          target = const QuickAddScreen(initialType: 'expense');
          break;
      }

      if (target != null && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => target!),
        );
      }
      if (mounted) {
        await _syncHomeWidget();
        await _syncNotifications();
      }
    } finally {
      _isHandlingNotificationRoute = false;
    }
  }

  Future<void> _syncHomeWidget() async {
    if (!mounted || kIsWeb || !Platform.isAndroid) return;
    try {
      await WidgetService.syncFromDatabase(
        budgetsDao: ref.read(budgetsDaoProvider),
        transactionsDao: ref.read(transactionsDaoProvider),
        categoriesDao: ref.read(categoriesDaoProvider),
        projectsDao: ref.read(projectsDaoProvider),
        specialProjectState: ref.read(specialProjectModeProvider),
        themeStyle: widget.currentThemeStyle,
        themeMode: widget.currentThemeMode,
        isDark: VaultTheme.isDark(context),
        isThai: widget.currentLocale.languageCode == 'th',
      );
    } catch (_) {}
  }

  void _handleWidgetLaunchUri(Uri? uri) {
    if (uri == null) return;
    _pendingWidgetQuickAdd = true;
    if (mounted) {
      _maybeOpenQuickAddFromWidget();
    }
  }

  Future<void> _maybeOpenQuickAddFromWidget() async {
    if (!mounted || _isOpeningQuickAddFromWidget || _lockPolicy.isPromptingUnlock) {
      return;
    }
    _pendingWidgetQuickAdd = false;
    _isOpeningQuickAddFromWidget = true;
    try {
      final auth = ref.read(authServiceProvider);
      final isPinLockOn = await auth.isPinLockEnabled();
      if (isPinLockOn && !auth.isSessionUnlocked) {
        if (!mounted) return;
        await _promptAppUnlock(canCancel: false);
        if (!auth.isSessionUnlocked) {
          return;
        }
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => const QuickAddScreen(initialType: 'expense'),
        ),
      );
      if (mounted) {
        setState(() {});
        await _syncHomeWidget();
      }
    } finally {
      _isOpeningQuickAddFromWidget = false;
    }
  }

  void _runDailyAutoMarketPriceSync() {
    _dailySyncTimer?.cancel();
    _dailySyncTimer = Timer(const Duration(seconds: 3), () async {
      if (!mounted) return;
      try {
        final updated = await ref.read(marketPriceSyncControllerProvider).syncOncePerDayIfNeeded();
        if (updated && mounted) {
          ref.read(transactionsVersionProvider.notifier).state++;
        }
      } catch (e) {
        debugPrint('Daily market price auto-sync skipped: $e');
      }
    });
  }

  void _handleSharedSlipImage(SharedSlipImage image) {
    _pendingSharedSlip = image;
    if (mounted) {
      _maybeHandlePendingSharedSlip();
    }
  }

  Future<void> _maybeHandlePendingSharedSlip() async {
    final shared = _pendingSharedSlip;
    if (!mounted ||
        shared == null ||
        _isHandlingSharedSlip ||
        _lockPolicy.isPromptingUnlock) {
      return;
    }
    _pendingSharedSlip = null;
    _isHandlingSharedSlip = true;
    try {
      final auth = ref.read(authServiceProvider);
      final isPinLockOn = await auth.isPinLockEnabled();
      if (isPinLockOn && !auth.isSessionUnlocked) {
        if (!mounted) return;
        await _promptAppUnlock(canCancel: false);
        if (!auth.isSessionUnlocked) return;
      }
      if (!mounted) return;

      final parsed = await SlipScanReviewSheet.show(
        context,
        imageBytes: shared.bytes,
        mimeType: shared.mimeType,
      );
      if (parsed == null || !mounted) return;

      final suggestedNote = SlipParseResult.buildSuggestedNote(parsed);
      final slipRefTag = SlipParseResult.buildSlipRefTag(parsed.transRef);
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => QuickAddScreen(
            initialType: parsed.transactionType,
            initialAmountSatang: parsed.amountSatang,
            initialDate: parsed.transactionDate,
            initialAccountId: parsed.matchedAccountId,
            initialCategoryId: parsed.suggestedCategoryId,
            initialNote: suggestedNote.isNotEmpty ? suggestedNote : null,
            initialFeeSatang: parsed.feeSatang > 0 ? parsed.feeSatang : null,
            initialTag: slipRefTag,
            isModal: true,
          ),
        ),
      );
      if (mounted) {
        await _syncHomeWidget();
      }
    } finally {
      _isHandlingSharedSlip = false;
    }
  }

  @override
  void dispose() {
    _dailySyncTimer?.cancel();
    _widgetClickSub?.cancel();
    _notificationClickSub?.cancel();
    _sharedImageSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _lockPolicy.onPaused();
    } else if (state == AppLifecycleState.resumed) {
      _checkResumeLock().then((_) {
        if (!mounted) return;
        if (_pendingWidgetQuickAdd) {
          _maybeOpenQuickAddFromWidget();
        } else if (_pendingSharedSlip != null) {
          _maybeHandlePendingSharedSlip();
        } else if (_pendingNotificationPayload != null) {
          _maybeRouteNotificationPayload();
        }
      });
      _syncHomeWidget();
      _syncNotifications();
      try {
        ref.read(syncServiceProvider.notifier).syncOnAppResumed();
      } catch (_) {}
    }
  }

  Future<void> _checkAppLockOnStartup() async {
    final auth = ref.read(authServiceProvider);
    final isPinLockOn = await auth.isPinLockEnabled();
    if (isPinLockOn && !auth.isSessionUnlocked && mounted) {
      await _promptAppUnlock(canCancel: false);
    }
  }

  Future<void> _checkResumeLock() async {
    if (!_lockPolicy.shouldCheckLockOnResume()) return;
    final auth = ref.read(authServiceProvider);
    final isPinLockOn = await auth.isPinLockEnabled();
    if (!isPinLockOn) return;

    final timeoutMinutes = await auth.getSessionTimeoutMinutes();
    final shouldLock = _lockPolicy.shouldLockForElapsedTimeout(timeoutMinutes);
    if (shouldLock) {
      auth.lockSession();
    }
    _lockPolicy.onResumeChecked(locked: shouldLock || !auth.isSessionUnlocked);

    if (!auth.isSessionUnlocked && mounted) {
      await _promptAppUnlock(canCancel: false);
    }
  }

  Future<void> _promptAppUnlock({bool canCancel = true}) async {
    if (_lockPolicy.isPromptingUnlock) return;
    _lockPolicy.beginUnlockPrompt();
    bool unlocked = false;
    try {
      final auth = ref.read(authServiceProvider);
      // 1. Try Biometrics first if enabled
      final isBioEnabled = await auth.isBiometricsEnabled();
      if (isBioEnabled) {
        final success = await auth.authenticateBiometric();
        if (success) {
          unlocked = true;
          if (mounted) setState(() {});
          return;
        }
      }

      // 2. Fall back to PIN dialog (do not auto-retrigger biometric immediately)
      if (!auth.isSessionUnlocked && mounted) {
        final pinOk = await PinLockDialog.show(
          context,
          canCancel: canCancel,
          autoTriggerBiometric: false,
        );
        if (pinOk || auth.isSessionUnlocked) {
          unlocked = true;
        }
      } else if (auth.isSessionUnlocked) {
        unlocked = true;
      }
    } finally {
      _lockPolicy.endUnlockPrompt(unlocked: unlocked);
      if (mounted) setState(() {});
    }
  }

  Future<void> _onTabSelected(
    int index, {
    int moneyTabIndex = 0,
    bool recordHistory = true,
  }) async {
    final auth = ref.read(authServiceProvider);
    final isPinLockOn = await auth.isPinLockEnabled();

    if (isPinLockOn && !auth.isSessionUnlocked) {
      if (!mounted) return;
      await _promptAppUnlock(canCancel: false);
      if (!auth.isSessionUnlocked) {
        return;
      }
    }

    if (recordHistory) {
      final currentSub = _currentIndex == 1 ? _moneyActiveSubTab : 0;
      final targetSub = index == 1 ? moneyTabIndex : 0;
      if (index != _currentIndex || targetSub != currentSub) {
        _navHistory.add((tabIndex: _currentIndex, moneySubTab: currentSub));
        if (_navHistory.length > 15) {
          _navHistory.removeAt(0);
        }
      }
    }

    setState(() {
      _currentIndex = index;
      if (index == 1) {
        _moneyInitialTabIndex = moneyTabIndex;
        _moneyActiveSubTab = moneyTabIndex;
      }
    });
  }

  bool _popTabHistory() {
    if (_navHistory.isNotEmpty) {
      final prev = _navHistory.removeLast();
      setState(() {
        _currentIndex = prev.tabIndex;
        if (prev.tabIndex == 1) {
          _moneyInitialTabIndex = prev.moneySubTab;
          _moneyActiveSubTab = prev.moneySubTab;
        }
      });
      return true;
    }
    if (_currentIndex != 0) {
      setState(() {
        _currentIndex = 0;
      });
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(transactionsVersionProvider, (prev, next) {
      if (prev != next && mounted) {
        _syncHomeWidget();
      }
    });
    ref.listen<SpecialProjectModeState>(specialProjectModeProvider, (prev, next) {
      if (prev != next && mounted) {
        _syncHomeWidget();
      }
    });
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 720;
    final l10n = AppLocalizations.of(context);
    final accentCol = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);

    final isLumi = VaultTheme.isLumi(context);
    final mediaBottom = MediaQuery.paddingOf(context).bottom;
    final webBottom = kIsWeb ? getWebSafeAreaBottom() : 0.0;
    // Sit snug against the bottom edge while preserving physical device bottom gesture insets
    final safeBottom = mediaBottom > 0 ? mediaBottom : (webBottom > 0 ? webBottom : 0.0);

    final activeScreen = switch (_currentIndex) {
      0 => VaultHomeScreen(
          onNavigateToMoney: () => _onTabSelected(1, moneyTabIndex: 0),
          onNavigateToInvest: () => _onTabSelected(2),
          onNavigateToBudget: () => _onTabSelected(1, moneyTabIndex: 2),
          onNavigateToCreditCards: () => _onTabSelected(1, moneyTabIndex: 1),
          onNavigateToPlan: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PlanScreen()),
            );
          },
          onOpenSettings: () => _onTabSelected(3),
        ),
      1 => MoneyScreen(
          initialTabIndex: _moneyInitialTabIndex,
          onTabChanged: (subIndex) {
            if (_moneyActiveSubTab != subIndex) {
              setState(() {
                _moneyActiveSubTab = subIndex;
              });
            }
          },
        ),
      2 => const PortfolioScreen(),
      _ => SettingsScreen(
          currentLocale: widget.currentLocale,
          onLocaleChanged: widget.onLocaleChanged,
          currentThemeMode: widget.currentThemeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
          currentThemeStyle: widget.currentThemeStyle,
          onThemeStyleChanged: widget.onThemeStyleChanged,
        ),
    };

    final bgCol = VaultTheme.background(context);
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: bgCol,
      systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    );

    final Widget shellLayout;

    if (isWide) {
      // Desktop layout with NavigationRail
      shellLayout = AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle,
        child: Scaffold(
          backgroundColor: VaultTheme.background(context),
          body: Row(
            children: [
              NavigationRail(
                minWidth: isLumi ? 92 : 76,
                backgroundColor: isLumi ? (isDark ? VaultTheme.surface(context) : const Color(0xFFFFF9F5)) : VaultTheme.surface(context),
                selectedIndex: _currentIndex,
                onDestinationSelected: _onTabSelected,
                labelType: NavigationRailLabelType.all,
                indicatorColor: isLumi
                    ? (isDark ? const Color(0xFFFF75A9).withValues(alpha: 0.25) : const Color(0xFFFFE5F2))
                    : accentCol.withValues(alpha: 0.15),
                indicatorShape: isLumi
                    ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))
                    : null,
                selectedIconTheme: IconThemeData(
                  color: isLumi ? (isDark ? const Color(0xFFFF75A9) : const Color(0xFFFF5B9A)) : accentCol,
                ),
                unselectedIconTheme: IconThemeData(
                  color: isLumi ? (isDark ? const Color(0xFFBDB2C4) : const Color(0xFF87767F)) : VaultTheme.secondaryText(context),
                ),
                selectedLabelTextStyle: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  color: isLumi ? (isDark ? const Color(0xFFFF75A9) : const Color(0xFFFF5B9A)) : accentCol,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
                unselectedLabelTextStyle: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  color: isLumi ? (isDark ? const Color(0xFFBDB2C4) : const Color(0xFF87767F)) : VaultTheme.secondaryText(context),
                  fontSize: 12,
                ),
                leading: Padding(
                  padding: EdgeInsets.symmetric(vertical: isLumi ? 14 : 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isLumi
                                ? const Color(0xFFFF5B9A).withValues(alpha: 0.35)
                                : accentCol.withValues(alpha: 0.35),
                            width: 1.5,
                          ),
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/app_logo.png',
                            width: 42,
                            height: 42,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              isLumi ? Icons.favorite_rounded : Icons.all_inclusive_rounded,
                              color: isLumi ? const Color(0xFFFF5B9A) : accentCol,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'OURS',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: isLumi ? 13 : 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: isLumi ? 0.8 : 1.5,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: isLumi
                              ? const Color(0xFFFF5B9A).withValues(alpha: 0.15)
                              : accentCol.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isLumi ? 'LUMI' : 'VAULT',
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: isLumi ? const Color(0xFFFF5B9A) : accentCol,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: isLumi ? const Color(0xFFFF5B9A) : accentCol,
                          foregroundColor: Colors.white,
                        ),
                        tooltip: l10n?.quickAddKeypad ?? 'Quick Add',
                        icon: const Icon(Icons.add, size: 20),
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const QuickAddScreen(initialType: 'expense'),
                            ),
                          );
                          if (mounted) setState(() {});
                        },
                      ),
                    ],
                  ),
                ),
                destinations: [
                  NavigationRailDestination(
                    icon: const Icon(Icons.home_outlined),
                    selectedIcon: const Icon(Icons.home_rounded),
                    label: Text(l10n?.home ?? 'Home'),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                    selectedIcon: const Icon(Icons.account_balance_wallet_rounded),
                    label: Text(l10n?.money ?? 'Money'),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.show_chart_rounded),
                    selectedIcon: const Icon(Icons.show_chart_rounded),
                    label: Text(l10n?.invest ?? 'Invest'),
                  ),
                  NavigationRailDestination(
                    icon: const Icon(Icons.more_horiz_rounded),
                    selectedIcon: const Icon(Icons.more_horiz_rounded),
                    label: Text(l10n?.more ?? 'More'),
                  ),
                ],
                trailing: const Padding(
                  padding: EdgeInsets.only(top: 24, bottom: 16),
                  child: SyncStatusWidget(),
                ),
              ),
              VerticalDivider(thickness: 0.75, width: 1, color: VaultTheme.border(context)),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
                  child: KeyedSubtree(
                    key: ValueKey<int>(_currentIndex),
                    child: activeScreen,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      // Mobile layout with Center Quick Add Button
      shellLayout = AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlayStyle,
        child: Scaffold(
          backgroundColor: VaultTheme.background(context),
          body: Stack(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
                child: KeyedSubtree(
                  key: ValueKey<int>(_currentIndex),
                  child: activeScreen,
                ),
              ),
              if (_navHistory.isNotEmpty || _currentIndex != 0)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  width: 22,
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragStart: (_) => _edgeDragDx = 0.0,
                    onHorizontalDragUpdate: (details) {
                      _edgeDragDx += details.delta.dx;
                    },
                    onHorizontalDragEnd: (details) {
                      final vx = details.primaryVelocity ?? 0.0;
                      if (vx > 250 || _edgeDragDx > 48) {
                        _popTabHistory();
                      }
                      _edgeDragDx = 0.0;
                    },
                  ),
                ),
            ],
          ),
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              color: VaultTheme.surface(context),
              border: Border(top: BorderSide(color: VaultTheme.border(context), width: 0.75)),
            ),
            child: SafeArea(
              top: false,
              bottom: false,
              child: SizedBox(
                height: 64 + safeBottom,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildNavItem(
                      context,
                      icon: Icons.home_outlined,
                      selectedIcon: Icons.home_rounded,
                      label: l10n?.home ?? 'Home',
                      isSelected: _currentIndex == 0,
                      onTap: () => _onTabSelected(0),
                      safeBottom: safeBottom,
                    ),
                    _buildNavItem(
                      context,
                      icon: Icons.account_balance_wallet_outlined,
                      selectedIcon: Icons.account_balance_wallet_rounded,
                      label: l10n?.money ?? 'Money',
                      isSelected: _currentIndex == 1,
                      onTap: () => _onTabSelected(1),
                      safeBottom: safeBottom,
                    ),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const QuickAddScreen(initialType: 'expense'),
                            ),
                          );
                          if (mounted) setState(() {});
                        },
                        child: Container(
                          color: Colors.transparent,
                          padding: EdgeInsets.only(bottom: safeBottom),
                          alignment: Alignment.center,
                          child: Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color: isLumi ? const Color(0xFFFF5B9A) : accentCol,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: (isLumi ? const Color(0xFFFF5B9A) : accentCol).withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.add,
                              color: Colors.white,
                              size: 28,
                            ),
                          ),
                        ),
                      ),
                    ),
                    _buildNavItem(
                      context,
                      icon: Icons.show_chart_rounded,
                      selectedIcon: Icons.show_chart_rounded,
                      label: l10n?.invest ?? 'Invest',
                      isSelected: _currentIndex == 2,
                      onTap: () => _onTabSelected(2),
                      safeBottom: safeBottom,
                    ),
                    _buildNavItem(
                      context,
                      icon: Icons.more_horiz_rounded,
                      selectedIcon: Icons.more_horiz_rounded,
                      label: l10n?.more ?? 'More',
                      isSelected: _currentIndex == 3,
                      onTap: () => _onTabSelected(3),
                      safeBottom: safeBottom,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

  final isThai = widget.currentLocale.languageCode == 'th';

  return PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, result) {
      if (didPop) return;
      if (_popTabHistory()) return;
      final now = DateTime.now();
      if (_lastBackPressTime == null || now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
        _lastBackPressTime = now;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isThai ? 'ปัดหรือกดย้อนกลับอีกครั้งเพื่อออกจากแอป' : 'Press or swipe back again to exit',
            ),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        SystemNavigator.pop();
      }
    },
    child: shellLayout,
  );
}

  Widget _buildNavItem(
    BuildContext context, {
    required IconData icon,
    required IconData selectedIcon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    required double safeBottom,
  }) {
    final accentCol = VaultTheme.accent(context);
    final isLumi = VaultTheme.isLumi(context);
    final activeColor = isLumi ? const Color(0xFFFF5B9A) : accentCol;
    final inactiveColor = VaultTheme.secondaryText(context);

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          color: Colors.transparent,
          padding: EdgeInsets.only(bottom: safeBottom),
          alignment: Alignment.center,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                decoration: BoxDecoration(
                  color: isSelected ? activeColor.withValues(alpha: 0.15) : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  isSelected ? selectedIcon : icon,
                  size: 24,
                  color: isSelected ? activeColor : inactiveColor,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                label,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 11.5,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? activeColor : inactiveColor,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
