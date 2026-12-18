import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/services/notification_config.dart';
import '../../../../core/services/notification_schedule_planner.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../l10n/app_localizations.dart';

/// Minimal, compact settings screen for managing Android Local Push
/// Notifications with inline dropdown lead times and a 3-item capped schedule preview.
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  static const int _defaultPreviewLimit = 3;

  NotificationConfig _config = const NotificationConfig();
  List<ScheduledNotificationItem> _upcoming = const [];
  bool _isLoading = true;
  bool _isSyncing = false;
  bool _showAllUpcoming = false;
  bool _didInit = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInit) {
      _didInit = true;
      _loadAll();
    }
  }

  Future<void> _loadAll() async {
    try {
      final cfg = await NotificationConfig.load();
      if (!mounted) return;
      final isThai = Localizations.localeOf(context).languageCode == 'th';
      final db = ref.read(databaseProvider);
      final items = await NotificationService.loadUpcomingPreview(
        db,
        isThai: isThai,
        configOverride: cfg,
      );
      if (!mounted) return;
      setState(() {
        _config = cfg;
        _upcoming = items;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _updateConfig(
    NotificationConfig next, {
    bool askPermission = false,
  }) async {
    setState(() {
      _config = next;
      _isSyncing = true;
    });
    await next.save();
    if (!mounted) return;

    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final db = ref.read(databaseProvider);
    await NotificationService.resyncFromDatabase(
      db,
      isThai: isThai,
      configOverride: next,
      requestPermissionIfEnabled: askPermission && next.enabled,
    );
    final items = await NotificationService.loadUpcomingPreview(
      db,
      isThai: isThai,
      configOverride: next,
    );
    if (!mounted) return;
    setState(() {
      _upcoming = items;
      _isSyncing = false;
    });
  }

  Future<void> _pickTime({
    required int initialHour,
    required int initialMinute,
    required void Function(int hour, int minute) onPicked,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initialHour, minute: initialMinute),
    );
    if (picked != null && mounted) {
      onPicked(picked.hour, picked.minute);
    }
  }

  Future<void> _sendTestNotification() async {
    final l10n = AppLocalizations.of(context)!;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final sent = await NotificationService.showTestNotification(isThai: isThai);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sent ? l10n.notificationTestSent : l10n.notificationTestAndroidOnly,
        ),
      ),
    );
  }

  String _formatTime(int h, int m) {
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  String _formatCompactDate(DateTime dt, bool isThai) {
    final month = DateFormat.MMM(isThai ? 'th' : 'en').format(dt);
    return '${dt.day} $month • ${_formatTime(dt.hour, dt.minute)}';
  }

  Color _categoryColor(BuildContext context, String category) {
    final isDark = VaultTheme.isDark(context);
    switch (category) {
      case ScheduledNotificationItem.categoryCreditCard:
        return VaultTheme.negative(context);
      case ScheduledNotificationItem.categoryRecurring:
        return isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
      case ScheduledNotificationItem.categoryInsurance:
        return VaultTheme.positive(context);
      default:
        return VaultTheme.accent(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);
    final isAndroid = NotificationService.isSupportedPlatform;

    final visibleUpcoming = _showAllUpcoming
        ? _upcoming
        : _upcoming.take(_defaultPreviewLimit).toList();

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.surface(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          l10n.notificationSettingsTitle,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 16.5,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
            height: 1.3,
          ),
        ),
        actions: [
          if (_isSyncing)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Center(
                child: SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: accent,
                  ),
                ),
              ),
            ),
          if (_config.enabled)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: TextButton.icon(
                key: const Key('notif_test_btn'),
                onPressed: _sendTestNotification,
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(44, 38),
                ),
                icon: const Icon(Icons.notifications_none_rounded, size: 17),
                label: Text(
                  l10n.notificationTestShort,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.75, color: border),
        ),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? Center(child: CircularProgressIndicator(color: accent))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                    children: [
                      if (!isAndroid) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8, left: 2, right: 2),
                          child: Text(
                            l10n.notificationAndroidOnlyNote,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 11.5,
                              color: VaultTheme.mutedText(context),
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],

                      // 1. Minimal Master Toggle
                      _buildCard(
                        context,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n.notificationMasterToggle,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: VaultTheme.primaryText(context),
                                    ),
                                  ),
                                ),
                                Switch.adaptive(
                                  key: const Key('notif_master_switch'),
                                  value: _config.enabled,
                                  activeTrackColor: accent,
                                  onChanged: (val) => _updateConfig(
                                    _config.copyWith(enabled: val),
                                    askPermission: val,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      if (_config.enabled) ...[
                        const SizedBox(height: 10),

                        // 2. Compact Notification Rules
                        _buildCard(
                          context,
                          children: [
                            _buildCompactCategoryRow(
                              context: context,
                              switchKey: const Key('notif_cc_switch'),
                              title: l10n.notificationCreditCardTitle,
                              enabled: _config.creditCardEnabled,
                              onToggle: (v) => _updateConfig(
                                _config.copyWith(creditCardEnabled: v),
                              ),
                              daysOptions: const [0, 1, 3, 5, 7],
                              selectedDays: _config.creditCardDaysBefore,
                              onSelectDays: (d) => _updateConfig(
                                _config.copyWith(creditCardDaysBefore: d),
                              ),
                              l10n: l10n,
                            ),
                            Divider(
                              height: 1,
                              thickness: 0.6,
                              color: border.withValues(alpha: 0.7),
                            ),
                            _buildCompactCategoryRow(
                              context: context,
                              switchKey: const Key('notif_recurring_switch'),
                              title: l10n.notificationRecurringTitle,
                              enabled: _config.recurringEnabled,
                              onToggle: (v) => _updateConfig(
                                _config.copyWith(recurringEnabled: v),
                              ),
                              daysOptions: const [0, 1, 3],
                              selectedDays: _config.recurringDaysBefore,
                              onSelectDays: (d) => _updateConfig(
                                _config.copyWith(recurringDaysBefore: d),
                              ),
                              l10n: l10n,
                            ),
                            Divider(
                              height: 1,
                              thickness: 0.6,
                              color: border.withValues(alpha: 0.7),
                            ),
                            _buildCompactCategoryRow(
                              context: context,
                              switchKey: const Key('notif_insurance_switch'),
                              title: l10n.notificationInsuranceTitle,
                              enabled: _config.insuranceEnabled,
                              onToggle: (v) => _updateConfig(
                                _config.copyWith(insuranceEnabled: v),
                              ),
                              daysOptions: const [0, 7, 14, 30],
                              selectedDays: _config.insuranceDaysBefore,
                              onSelectDays: (d) => _updateConfig(
                                _config.copyWith(insuranceDaysBefore: d),
                              ),
                              l10n: l10n,
                            ),
                            Divider(
                              height: 1,
                              thickness: 0.6,
                              color: border.withValues(alpha: 0.7),
                            ),

                            // Bill & Due Date Time (single minimal row)
                            InkWell(
                              onTap: () => _pickTime(
                                initialHour: _config.billReminderHour,
                                initialMinute: _config.billReminderMinute,
                                onPicked: (h, m) => _updateConfig(
                                  _config.copyWith(
                                    billReminderHour: h,
                                    billReminderMinute: m,
                                  ),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        l10n.notificationBillTimeTitle,
                                        style: TextStyle(
                                          fontFamily: VaultTheme.fontFamily,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w500,
                                          color: VaultTheme.primaryText(context),
                                        ),
                                      ),
                                    ),
                                    _buildInlineTimeChip(
                                      context,
                                      _formatTime(
                                        _config.billReminderHour,
                                        _config.billReminderMinute,
                                      ),
                                      accent,
                                      isDark,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Divider(
                              height: 1,
                              thickness: 0.6,
                              color: border.withValues(alpha: 0.7),
                            ),

                            // Daily Expense Logging Reminder (single compact row)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          l10n.notificationDailyTitle,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: VaultTheme.primaryText(
                                              context,
                                            ),
                                          ),
                                        ),
                                        if (_config.dailyReminderEnabled) ...[
                                          const SizedBox(height: 2),
                                          InkWell(
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            onTap: () => _pickTime(
                                              initialHour:
                                                  _config.dailyReminderHour,
                                              initialMinute:
                                                  _config.dailyReminderMinute,
                                              onPicked: (h, m) => _updateConfig(
                                                _config.copyWith(
                                                  dailyReminderHour: h,
                                                  dailyReminderMinute: m,
                                                ),
                                              ),
                                            ),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 2,
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    '${l10n.notificationReminderTime} ${_formatTime(_config.dailyReminderHour, _config.dailyReminderMinute)}',
                                                    style: VaultTheme.tabular(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: accent,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 2),
                                                  Icon(
                                                    Icons
                                                        .keyboard_arrow_down_rounded,
                                                    size: 15,
                                                    color: accent,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  Switch.adaptive(
                                    key: const Key('notif_daily_switch'),
                                    value: _config.dailyReminderEnabled,
                                    activeTrackColor: accent,
                                    onChanged: (v) => _updateConfig(
                                      _config.copyWith(
                                        dailyReminderEnabled: v,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 10),

                        // 3. Capped & Minimal Upcoming Schedule Preview
                        _buildCard(
                          context,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                14,
                                10,
                                14,
                                8,
                              ),
                              child: Text(
                                l10n.notificationUpcomingHeader(
                                  _upcoming.length,
                                ),
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: VaultTheme.secondaryText(context),
                                ),
                              ),
                            ),
                            Divider(
                              height: 1,
                              thickness: 0.6,
                              color: border.withValues(alpha: 0.7),
                            ),
                            if (visibleUpcoming.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 14,
                                ),
                                child: Text(
                                  l10n.notificationUpcomingEmpty,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 12.5,
                                    color: VaultTheme.mutedText(context),
                                  ),
                                ),
                              )
                            else
                              for (int i = 0; i < visibleUpcoming.length; i++) ...[
                                _buildMinimalUpcomingRow(
                                  context: context,
                                  item: visibleUpcoming[i],
                                  isThai: isThai,
                                ),
                                if (i < visibleUpcoming.length - 1)
                                  Divider(
                                    height: 1,
                                    thickness: 0.6,
                                    color: border.withValues(alpha: 0.5),
                                  ),
                              ],
                            if (_upcoming.length > _defaultPreviewLimit) ...[
                              Divider(
                                height: 1,
                                thickness: 0.6,
                                color: border.withValues(alpha: 0.7),
                              ),
                              InkWell(
                                key: const Key('notif_toggle_all_upcoming'),
                                onTap: () => setState(
                                  () => _showAllUpcoming = !_showAllUpcoming,
                                ),
                                child: Container(
                                  height: 40,
                                  alignment: Alignment.center,
                                  child: Text(
                                    _showAllUpcoming
                                        ? l10n.notificationShowLessUpcoming
                                        : l10n.notificationShowAllUpcoming(
                                            _upcoming.length,
                                          ),
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: accent,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildCard(BuildContext context, {required List<Widget> children}) {
    return Material(
      color: VaultTheme.surface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: VaultTheme.border(context), width: 0.8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _buildInlineTimeChip(
    BuildContext context,
    String label,
    Color accent,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: VaultTheme.tabular(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: accent,
        ),
      ),
    );
  }

  Widget _buildCompactCategoryRow({
    required BuildContext context,
    required Key switchKey,
    required String title,
    required bool enabled,
    required ValueChanged<bool> onToggle,
    required List<int> daysOptions,
    required int selectedDays,
    required ValueChanged<int> onSelectDays,
    required AppLocalizations l10n,
  }) {
    final accent = VaultTheme.accent(context);
    final selectedLabel = selectedDays == 0
        ? l10n.notificationSameDayOnly
        : l10n.notificationDaysBefore(selectedDays);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: VaultTheme.primaryText(context),
                  ),
                ),
                if (enabled) ...[
                  const SizedBox(height: 2),
                  PopupMenuButton<int>(
                    initialValue: selectedDays,
                    onSelected: onSelectDays,
                    padding: EdgeInsets.zero,
                    itemBuilder: (_) => daysOptions
                        .map(
                          (d) => PopupMenuItem<int>(
                            value: d,
                            child: Text(
                              d == 0
                                  ? l10n.notificationSameDayOnly
                                  : l10n.notificationDaysBefore(d),
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 13,
                                fontWeight: d == selectedDays
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              selectedLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 15,
                            color: accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Switch.adaptive(
            key: switchKey,
            value: enabled,
            activeTrackColor: accent,
            onChanged: onToggle,
          ),
        ],
      ),
    );
  }

  Widget _buildMinimalUpcomingRow({
    required BuildContext context,
    required ScheduledNotificationItem item,
    required bool isThai,
  }) {
    final col = _categoryColor(context, item.category);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: col, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: VaultTheme.primaryText(context),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _formatCompactDate(item.scheduledAt, isThai),
            style: VaultTheme.tabular(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: VaultTheme.mutedText(context),
            ),
          ),
        ],
      ),
    );
  }
}
