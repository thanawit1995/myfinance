import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/services/notification_config.dart';
import '../../../../core/services/notification_schedule_planner.dart';
import '../../../../core/services/notification_service.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../l10n/app_localizations.dart';

/// Settings screen for managing Android Local Push Notifications:
/// master switch, credit card due reminders, recurring bill alerts,
/// insurance premium reminders, daily expense logging reminder,
/// test notification button, and live upcoming schedule preview.
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  NotificationConfig _config = const NotificationConfig();
  List<ScheduledNotificationItem> _upcoming = const [];
  bool _isLoading = true;
  bool _isSyncing = false;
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

  Future<void> _resyncNow() async {
    final l10n = AppLocalizations.of(context)!;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    setState(() => _isSyncing = true);
    final db = ref.read(databaseProvider);
    final count = await NotificationService.resyncFromDatabase(
      db,
      isThai: isThai,
      configOverride: _config,
      requestPermissionIfEnabled: true,
    );
    final items = await NotificationService.loadUpcomingPreview(
      db,
      isThai: isThai,
      configOverride: _config,
    );
    if (!mounted) return;
    setState(() {
      _upcoming = items;
      _isSyncing = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.notificationResynced(count))),
    );
  }

  String _formatTime(int h, int m) {
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  String _formatScheduleDate(DateTime dt, bool isThai) {
    final month = DateFormat.MMM(isThai ? 'th' : 'en').format(dt);
    final time = _formatTime(dt.hour, dt.minute);
    return '${dt.day} $month ${dt.year} • $time';
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case ScheduledNotificationItem.categoryCreditCard:
        return Icons.credit_card_rounded;
      case ScheduledNotificationItem.categoryRecurring:
        return Icons.event_repeat_rounded;
      case ScheduledNotificationItem.categoryInsurance:
        return Icons.shield_outlined;
      default:
        return Icons.edit_notifications_outlined;
    }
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
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
            height: 1.3,
          ),
        ),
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
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
                    children: [
                      if (!isAndroid) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: isDark ? 0.16 : 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.35),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline_rounded,
                                  size: 18, color: accent),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  l10n.notificationAndroidOnlyNote,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 12.5,
                                    color: VaultTheme.primaryText(context),
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // 1. Master Toggle Card
                      _buildCard(
                        context,
                        children: [
                          SwitchListTile.adaptive(
                            key: const Key('notif_master_switch'),
                            value: _config.enabled,
                            activeTrackColor: accent,
                            title: Text(
                              l10n.notificationMasterToggle,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: VaultTheme.primaryText(context),
                              ),
                            ),
                            subtitle: Text(
                              l10n.notificationMasterToggleDesc,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 12,
                                color: VaultTheme.secondaryText(context),
                                height: 1.3,
                              ),
                            ),
                            onChanged: (val) => _updateConfig(
                              _config.copyWith(enabled: val),
                              askPermission: val,
                            ),
                          ),
                        ],
                      ),

                      if (_config.enabled) ...[
                        const SizedBox(height: 14),

                        // 2. Category Schedules
                        _buildCard(
                          context,
                          children: [
                            // Credit Cards
                            _buildCategoryRow(
                              context: context,
                              switchKey: const Key('notif_cc_switch'),
                              icon: Icons.credit_card_rounded,
                              iconColor: VaultTheme.negative(context),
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
                            Divider(height: 1, color: border),

                            // Recurring Bills
                            _buildCategoryRow(
                              context: context,
                              switchKey: const Key('notif_recurring_switch'),
                              icon: Icons.event_repeat_rounded,
                              iconColor: isDark
                                  ? const Color(0xFF60A5FA)
                                  : const Color(0xFF2563EB),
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
                            Divider(height: 1, color: border),

                            // Insurance Policies
                            _buildCategoryRow(
                              context: context,
                              switchKey: const Key('notif_insurance_switch'),
                              icon: Icons.shield_outlined,
                              iconColor: VaultTheme.positive(context),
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
                            Divider(height: 1, color: border),

                            // Bill & Due Date Time
                            ListTile(
                              leading: Icon(Icons.schedule_rounded,
                                  color: VaultTheme.secondaryText(context)),
                              title: Text(
                                l10n.notificationBillTimeTitle,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: VaultTheme.primaryText(context),
                                ),
                              ),
                              trailing: _buildTimeBadge(
                                context,
                                _formatTime(
                                  _config.billReminderHour,
                                  _config.billReminderMinute,
                                ),
                              ),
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
                            ),
                            Divider(height: 1, color: border),

                            // Daily Expense Logging Reminder
                            SwitchListTile.adaptive(
                              key: const Key('notif_daily_switch'),
                              value: _config.dailyReminderEnabled,
                              activeTrackColor: accent,
                              secondary: Icon(
                                Icons.edit_notifications_outlined,
                                color: accent,
                              ),
                              title: Text(
                                l10n.notificationDailyTitle,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: VaultTheme.primaryText(context),
                                ),
                              ),
                              subtitle: Text(
                                l10n.notificationDailyDesc,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 12,
                                  color: VaultTheme.secondaryText(context),
                                ),
                              ),
                              onChanged: (v) => _updateConfig(
                                _config.copyWith(dailyReminderEnabled: v),
                              ),
                            ),
                            if (_config.dailyReminderEnabled)
                              ListTile(
                                contentPadding: const EdgeInsets.only(
                                  left: 56,
                                  right: 16,
                                  bottom: 4,
                                ),
                                title: Text(
                                  l10n.notificationReminderTime,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 13,
                                    color: VaultTheme.secondaryText(context),
                                  ),
                                ),
                                trailing: _buildTimeBadge(
                                  context,
                                  _formatTime(
                                    _config.dailyReminderHour,
                                    _config.dailyReminderMinute,
                                  ),
                                ),
                                onTap: () => _pickTime(
                                  initialHour: _config.dailyReminderHour,
                                  initialMinute: _config.dailyReminderMinute,
                                  onPicked: (h, m) => _updateConfig(
                                    _config.copyWith(
                                      dailyReminderHour: h,
                                      dailyReminderMinute: m,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),

                        const SizedBox(height: 14),

                        // 3. Action Buttons (Test + Resync)
                        Row(
                          children: [
                            Expanded(
                              child: Material(
                                color: accent,
                                borderRadius: BorderRadius.circular(12),
                                child: InkWell(
                                  key: const Key('notif_test_btn'),
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: _sendTestNotification,
                                  child: Container(
                                    height: 46,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12),
                                    alignment: Alignment.center,
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.notifications_active_outlined,
                                          size: 18,
                                          color: isDark
                                              ? const Color(0xFF161311)
                                              : Colors.white,
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            l10n.notificationSendTestButton,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: VaultTheme.fontFamily,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                              color: isDark
                                                  ? const Color(0xFF161311)
                                                  : Colors.white,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Material(
                              color: VaultTheme.surface(context),
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                key: const Key('notif_resync_btn'),
                                borderRadius: BorderRadius.circular(12),
                                onTap: _isSyncing ? null : _resyncNow,
                                child: Container(
                                  height: 46,
                                  width: 48,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: border),
                                  ),
                                  child: _isSyncing
                                      ? SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: accent,
                                          ),
                                        )
                                      : Icon(Icons.sync_rounded,
                                          size: 20, color: accent),
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // 4. Upcoming Schedule Preview
                        _buildCard(
                          context,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 14, 16, 10),
                              child: Text(
                                l10n.notificationUpcomingHeader(_upcoming.length),
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: VaultTheme.primaryText(context),
                                ),
                              ),
                            ),
                            Divider(height: 1, color: border),
                            if (_upcoming.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(20),
                                child: Text(
                                  l10n.notificationUpcomingEmpty,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 13,
                                    color: VaultTheme.secondaryText(context),
                                  ),
                                ),
                              )
                            else
                              for (int i = 0; i < _upcoming.length; i++) ...[
                                Builder(
                                  builder: (context) {
                                    final item = _upcoming[i];
                                    final col = _categoryColor(
                                      context,
                                      item.category,
                                    );
                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            width: 34,
                                            height: 34,
                                            decoration: BoxDecoration(
                                              color: col.withValues(
                                                alpha: isDark ? 0.22 : 0.12,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            alignment: Alignment.center,
                                            child: Icon(
                                              _categoryIcon(item.category),
                                              size: 18,
                                              color: col,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  item.title,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        VaultTheme.fontFamily,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    color:
                                                        VaultTheme.primaryText(
                                                      context,
                                                    ),
                                                    height: 1.3,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  item.body,
                                                  style: TextStyle(
                                                    fontFamily:
                                                        VaultTheme.fontFamily,
                                                    fontSize: 12,
                                                    color:
                                                        VaultTheme.secondaryText(
                                                      context,
                                                    ),
                                                    height: 1.3,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  item.repeatsDaily
                                                      ? '${_formatScheduleDate(item.scheduledAt, isThai)} • ${l10n.notificationDailyRepeatLabel}'
                                                      : _formatScheduleDate(
                                                          item.scheduledAt,
                                                          isThai,
                                                        ),
                                                  style: VaultTheme.tabular(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: col,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                                if (i < _upcoming.length - 1)
                                  Divider(
                                    height: 1,
                                    color: border.withValues(alpha: 0.65),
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
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: VaultTheme.border(context), width: 0.9),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _buildTimeBadge(BuildContext context, String label) {
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.20 : 0.11),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.35), width: 0.7),
      ),
      child: Text(
        label,
        style: VaultTheme.tabular(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: accent,
        ),
      ),
    );
  }

  Widget _buildCategoryRow({
    required BuildContext context,
    required Key switchKey,
    required IconData icon,
    required Color iconColor,
    required String title,
    required bool enabled,
    required ValueChanged<bool> onToggle,
    required List<int> daysOptions,
    required int selectedDays,
    required ValueChanged<int> onSelectDays,
    required AppLocalizations l10n,
  }) {
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile.adaptive(
          key: switchKey,
          value: enabled,
          activeTrackColor: accent,
          secondary: Icon(icon, color: iconColor),
          title: Text(
            title,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: VaultTheme.primaryText(context),
            ),
          ),
          onChanged: onToggle,
        ),
        if (enabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(56, 0, 14, 12),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: daysOptions.map((d) {
                final isSelected = d == selectedDays;
                final label = d == 0
                    ? l10n.notificationSameDayOnly
                    : l10n.notificationDaysBefore(d);
                return ChoiceChip(
                  selected: isSelected,
                  label: Text(
                    label,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? accent
                          : VaultTheme.secondaryText(context),
                      height: 1.2,
                    ),
                  ),
                  selectedColor: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                  side: BorderSide(
                    color: isSelected
                        ? accent.withValues(alpha: 0.65)
                        : VaultTheme.border(context),
                  ),
                  backgroundColor: VaultTheme.background(context),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => onSelectDays(d),
                );
              }).toList(),
            ),
          ),
      ],
    );
  }
}
