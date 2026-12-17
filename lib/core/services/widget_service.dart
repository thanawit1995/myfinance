import 'dart:io';
import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/material.dart';
import 'package:home_widget/home_widget.dart';
import '../../features/budget/data/special_project_mode_provider.dart';
import '../database/app_database.dart';
import '../database/daos/budgets_dao.dart';
import '../database/daos/categories_dao.dart';
import '../database/daos/projects_dao.dart';
import '../database/daos/transactions_dao.dart';
import '../theme/app_theme_style.dart';
import 'widget_config.dart';
import 'widget_snapshot_builder.dart';

class WidgetService {
  static const appGroupId = 'group.com.myfinance.myfinance';
  static const androidWidgetName4x1 = 'MyFinanceWidget4x1';
  static const androidWidgetName2x2 = 'MyFinanceWidget2x2';
  static const androidWidgetName4x2 = 'MyFinanceWidget4x2';
  static const quickAddUri = 'ours://widget/quick-add';

  /// Loads current budget/project/transaction state from SQLite and builds a [WidgetSnapshot].
  static Future<WidgetSnapshot> buildSnapshotFromDatabase({
    required BudgetsDao budgetsDao,
    required TransactionsDao transactionsDao,
    required CategoriesDao categoriesDao,
    required ProjectsDao projectsDao,
    required SpecialProjectModeState specialProjectState,
    required bool isThai,
    DateTime? now,
  }) async {
    final current = now ?? DateTime.now();
    final budgetOverview = await budgetsDao.getMonthlyBudgetOverview(
      current.year,
      current.month,
      upToDay: current.day,
    );

    ProjectStatus? activeProjectStatus;
    if (specialProjectState.isEnabled &&
        specialProjectState.activeProjectId != null) {
      try {
        final activeProjects = await projectsDao.getActiveProjects();
        final exists = activeProjects.any(
          (p) => p.id == specialProjectState.activeProjectId,
        );
        if (exists) {
          activeProjectStatus = await projectsDao.getProjectStatus(
            specialProjectState.activeProjectId!,
          );
        }
      } catch (_) {}
    }

    final recentTx = await transactionsDao.getRecentTransactions(limit: 20);
    final categories = await categoriesDao.getAllCategories();
    final categoriesById = <String, Category>{
      for (final c in categories) c.id: c,
    };

    return WidgetSnapshotBuilder.build(
      now: current,
      budgetOverview: budgetOverview,
      recentExpenseTransactions: recentTx,
      categoriesById: categoriesById,
      activeSpecialProject: activeProjectStatus,
      isThai: isThai,
    );
  }

  /// Pushes a prebuilt [WidgetSnapshot] and [WidgetConfig] to Android Home Screen widgets.
  static Future<void> syncSnapshot({
    required WidgetSnapshot snapshot,
    required WidgetConfig config,
    required AppThemeStyle themeStyle,
    required ThemeMode themeMode,
    required bool isDark,
  }) async {
    if (kIsWeb || !Platform.isAndroid) {
      return;
    }

    try {
      final rec1 = snapshot.recentItems.isNotEmpty ? snapshot.recentItems[0] : null;
      final rec2 = snapshot.recentItems.length > 1 ? snapshot.recentItems[1] : null;

      await HomeWidget.saveWidgetData<String>(
        'header_badge_text',
        snapshot.headerBadgeText,
      );
      await HomeWidget.saveWidgetData<String>(
        'compact_month_text',
        snapshot.compactMonthText,
      );
      await HomeWidget.saveWidgetData<String>(
        'status_pill_text',
        snapshot.statusPillText,
      );
      await HomeWidget.saveWidgetData<String>(
        'today_label',
        snapshot.todayLabel,
      );
      await HomeWidget.saveWidgetData<String>(
        'today_amount_text',
        snapshot.todayAmountText,
      );
      await HomeWidget.saveWidgetData<String>(
        'spent_budget_label',
        snapshot.spentBudgetLabel,
      );
      await HomeWidget.saveWidgetData<String>(
        'spent_budget_text',
        snapshot.spentBudgetText,
      );
      await HomeWidget.saveWidgetData<int>(
        'progress_percent',
        snapshot.percentUsed,
      );
      await HomeWidget.saveWidgetData<String>(
        'remaining_subtle_text',
        snapshot.remainingSubtleText,
      );
      await HomeWidget.saveWidgetData<String>(
        'health_state',
        snapshot.health.name,
      );
      await HomeWidget.saveWidgetData<String>(
        'recent_title',
        snapshot.recentSectionTitle,
      );
      await HomeWidget.saveWidgetData<String>(
        'recent1_title',
        rec1?.title ?? '',
      );
      await HomeWidget.saveWidgetData<String>(
        'recent1_amount',
        rec1?.amountText ?? '',
      );
      await HomeWidget.saveWidgetData<String>(
        'recent2_title',
        rec2?.title ?? '',
      );
      await HomeWidget.saveWidgetData<String>(
        'recent2_amount',
        rec2?.amountText ?? '',
      );
      await HomeWidget.saveWidgetData<bool>(
        'is_special_project',
        snapshot.isSpecialProject,
      );
      await HomeWidget.saveWidgetData<String>(
        'language',
        snapshot.isThai ? 'th' : 'en',
      );

      // Theme & appearance customization
      await HomeWidget.saveWidgetData<String>('theme_style', themeStyle.name);
      await HomeWidget.saveWidgetData<String>('theme_mode', themeMode.name);
      await HomeWidget.saveWidgetData<bool>('is_dark', isDark);
      await HomeWidget.saveWidgetData<String>('bg_mode', config.bgMode.name);
      await HomeWidget.saveWidgetData<String>(
        'custom_color_hex',
        config.customColorHex,
      );
      await HomeWidget.saveWidgetData<int>('opacity', config.opacity);
      await HomeWidget.saveWidgetData<String>('text_tone', config.textTone.name);

      await HomeWidget.updateWidget(
        name: androidWidgetName4x1,
        androidName: androidWidgetName4x1,
      );
      await HomeWidget.updateWidget(
        name: androidWidgetName2x2,
        androidName: androidWidgetName2x2,
      );
      await HomeWidget.updateWidget(
        name: androidWidgetName4x2,
        androidName: androidWidgetName4x2,
      );
    } catch (e) {
      debugPrint('Widget update error (ignored on unsupported platform): $e');
    }
  }

  /// Queries latest data from SQLite, syncs to Android widgets, and returns the snapshot.
  static Future<WidgetSnapshot> syncFromDatabase({
    required BudgetsDao budgetsDao,
    required TransactionsDao transactionsDao,
    required CategoriesDao categoriesDao,
    required ProjectsDao projectsDao,
    required SpecialProjectModeState specialProjectState,
    required AppThemeStyle themeStyle,
    required ThemeMode themeMode,
    required bool isDark,
    required bool isThai,
    WidgetConfig? overrideConfig,
    DateTime? now,
  }) async {
    final snapshot = await buildSnapshotFromDatabase(
      budgetsDao: budgetsDao,
      transactionsDao: transactionsDao,
      categoriesDao: categoriesDao,
      projectsDao: projectsDao,
      specialProjectState: specialProjectState,
      isThai: isThai,
      now: now,
    );
    final config = overrideConfig ?? await WidgetConfigStore.load();
    await syncSnapshot(
      snapshot: snapshot,
      config: config,
      themeStyle: themeStyle,
      themeMode: themeMode,
      isDark: isDark,
    );
    return snapshot;
  }
}
