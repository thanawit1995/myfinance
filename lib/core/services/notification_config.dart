import 'package:shared_preferences/shared_preferences.dart';

/// Device-local notification preferences persisted in [SharedPreferences].
class NotificationConfig {
  static const String _keyEnabled = 'notif_enabled_v1';
  static const String _keyCreditCardEnabled = 'notif_cc_enabled_v1';
  static const String _keyCreditCardDaysBefore = 'notif_cc_days_before_v1';
  static const String _keyRecurringEnabled = 'notif_rec_enabled_v1';
  static const String _keyRecurringDaysBefore = 'notif_rec_days_before_v1';
  static const String _keyInsuranceEnabled = 'notif_ins_enabled_v1';
  static const String _keyInsuranceDaysBefore = 'notif_ins_days_before_v1';
  static const String _keyDailyEnabled = 'notif_daily_enabled_v1';
  static const String _keyDailyHour = 'notif_daily_hour_v1';
  static const String _keyDailyMinute = 'notif_daily_minute_v1';
  static const String _keyBillHour = 'notif_bill_hour_v1';
  static const String _keyBillMinute = 'notif_bill_minute_v1';

  final bool enabled;
  final bool creditCardEnabled;
  final int creditCardDaysBefore;
  final bool recurringEnabled;
  final int recurringDaysBefore;
  final bool insuranceEnabled;
  final int insuranceDaysBefore;
  final bool dailyReminderEnabled;
  final int dailyReminderHour;
  final int dailyReminderMinute;
  final int billReminderHour;
  final int billReminderMinute;

  const NotificationConfig({
    this.enabled = true,
    this.creditCardEnabled = true,
    this.creditCardDaysBefore = 3,
    this.recurringEnabled = true,
    this.recurringDaysBefore = 1,
    this.insuranceEnabled = true,
    this.insuranceDaysBefore = 14,
    this.dailyReminderEnabled = true,
    this.dailyReminderHour = 21,
    this.dailyReminderMinute = 0,
    this.billReminderHour = 9,
    this.billReminderMinute = 0,
  });

  NotificationConfig copyWith({
    bool? enabled,
    bool? creditCardEnabled,
    int? creditCardDaysBefore,
    bool? recurringEnabled,
    int? recurringDaysBefore,
    bool? insuranceEnabled,
    int? insuranceDaysBefore,
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,
    int? billReminderHour,
    int? billReminderMinute,
  }) {
    return NotificationConfig(
      enabled: enabled ?? this.enabled,
      creditCardEnabled: creditCardEnabled ?? this.creditCardEnabled,
      creditCardDaysBefore: creditCardDaysBefore ?? this.creditCardDaysBefore,
      recurringEnabled: recurringEnabled ?? this.recurringEnabled,
      recurringDaysBefore: recurringDaysBefore ?? this.recurringDaysBefore,
      insuranceEnabled: insuranceEnabled ?? this.insuranceEnabled,
      insuranceDaysBefore: insuranceDaysBefore ?? this.insuranceDaysBefore,
      dailyReminderEnabled: dailyReminderEnabled ?? this.dailyReminderEnabled,
      dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
      dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,
      billReminderHour: billReminderHour ?? this.billReminderHour,
      billReminderMinute: billReminderMinute ?? this.billReminderMinute,
    );
  }

  static Future<NotificationConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    return NotificationConfig(
      enabled: prefs.getBool(_keyEnabled) ?? true,
      creditCardEnabled: prefs.getBool(_keyCreditCardEnabled) ?? true,
      creditCardDaysBefore:
          (prefs.getInt(_keyCreditCardDaysBefore) ?? 3).clamp(0, 14),
      recurringEnabled: prefs.getBool(_keyRecurringEnabled) ?? true,
      recurringDaysBefore:
          (prefs.getInt(_keyRecurringDaysBefore) ?? 1).clamp(0, 7),
      insuranceEnabled: prefs.getBool(_keyInsuranceEnabled) ?? true,
      insuranceDaysBefore:
          (prefs.getInt(_keyInsuranceDaysBefore) ?? 14).clamp(0, 30),
      dailyReminderEnabled: prefs.getBool(_keyDailyEnabled) ?? true,
      dailyReminderHour: (prefs.getInt(_keyDailyHour) ?? 21).clamp(0, 23),
      dailyReminderMinute: (prefs.getInt(_keyDailyMinute) ?? 0).clamp(0, 59),
      billReminderHour: (prefs.getInt(_keyBillHour) ?? 9).clamp(0, 23),
      billReminderMinute: (prefs.getInt(_keyBillMinute) ?? 0).clamp(0, 59),
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyEnabled, enabled);
    await prefs.setBool(_keyCreditCardEnabled, creditCardEnabled);
    await prefs.setInt(_keyCreditCardDaysBefore, creditCardDaysBefore);
    await prefs.setBool(_keyRecurringEnabled, recurringEnabled);
    await prefs.setInt(_keyRecurringDaysBefore, recurringDaysBefore);
    await prefs.setBool(_keyInsuranceEnabled, insuranceEnabled);
    await prefs.setInt(_keyInsuranceDaysBefore, insuranceDaysBefore);
    await prefs.setBool(_keyDailyEnabled, dailyReminderEnabled);
    await prefs.setInt(_keyDailyHour, dailyReminderHour);
    await prefs.setInt(_keyDailyMinute, dailyReminderMinute);
    await prefs.setInt(_keyBillHour, billReminderHour);
    await prefs.setInt(_keyBillMinute, billReminderMinute);
  }
}
