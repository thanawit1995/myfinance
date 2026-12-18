import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../database/app_database.dart';
import 'notification_config.dart';
import 'notification_schedule_planner.dart';

/// Platform-safe local push notification service for Android (OPPO Find X9).
///
/// On Windows, Web, and unit/widget tests, plugin calls are safely skipped
/// while [loadUpcomingPreview] remains fully functional across all platforms.
class NotificationService {
  NotificationService._();

  static const String _channelId = 'ours_finance_reminders';
  static const String _channelName = 'OURS Finance Reminders';
  static const String _channelDesc =
      'Credit card due dates, recurring bills, insurance premiums, and daily reminders';

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static final StreamController<String> _payloadController =
      StreamController<String>.broadcast();

  static bool _initialized = false;
  static String? _initialPayload;

  static Stream<String> get onNotificationTap => _payloadController.stream;

  static bool get isSupportedPlatform => !kIsWeb && Platform.isAndroid;

  /// Consumes any cold-start notification payload once (returns null afterwards).
  static String? consumeInitialPayload() {
    final p = _initialPayload;
    _initialPayload = null;
    return p;
  }

  /// Initializes timezone database and Android notification channels/listeners.
  static Future<void> initialize() async {
    if (_initialized || !isSupportedPlatform) return;
    try {
      tz_data.initializeTimeZones();
      try {
        tz.setLocalLocation(tz.getLocation('Asia/Bangkok'));
      } catch (_) {
        tz.setLocalLocation(tz.UTC);
      }

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidInit);

      await _plugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          final payload = response.payload;
          if (payload != null && payload.isNotEmpty) {
            _payloadController.add(payload);
          }
        },
      );

      final launchDetails = await _plugin.getNotificationAppLaunchDetails();
      final launchPayload = launchDetails?.notificationResponse?.payload;
      if (launchDetails?.didNotificationLaunchApp == true &&
          launchPayload != null &&
          launchPayload.isNotEmpty) {
        _initialPayload = launchPayload;
      }

      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService.initialize skipped: $e');
    }
  }

  /// Requests Android 13+ notification permission if applicable.
  static Future<bool> requestPermission() async {
    if (!isSupportedPlatform) return false;
    await initialize();
    try {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await androidPlugin?.requestNotificationsPermission();
      return granted ?? true;
    } catch (e) {
      debugPrint('NotificationService.requestPermission error: $e');
      return false;
    }
  }

  /// Queries current DB state and builds the upcoming notification schedule.
  /// Safe to call on all platforms (Android, Windows, Web, and tests).
  static Future<List<ScheduledNotificationItem>> loadUpcomingPreview(
    AppDatabase db, {
    required bool isThai,
    NotificationConfig? configOverride,
    DateTime? referenceNow,
  }) async {
    final config = configOverride ?? await NotificationConfig.load();
    if (!config.enabled) return const [];

    final activeAccounts = await db.accountsDao.getActiveAccounts();
    final ccInputs = <CreditCardDueInput>[];
    for (final acc in activeAccounts) {
      if (acc.accountType != 'credit_card') continue;
      int debt = 0;
      try {
        final summary = await db.creditCardDao.getSummary(acc.id);
        debt = summary?.totalDebtSatang ?? 0;
      } catch (_) {}
      ccInputs.add(
        CreditCardDueInput(
          accountId: acc.id,
          accountName: acc.name,
          dueDay: acc.dueDay,
          outstandingDebtSatang: debt,
        ),
      );
    }

    final recurringRules = await db.recurringTransactionsDao.getActiveRules();
    final insurancePolicies = await db.insuranceDao.getActivePolicies();

    return NotificationSchedulePlanner.planNotifications(
      config: config,
      creditCards: ccInputs,
      recurringRules: recurringRules,
      insurancePolicies: insurancePolicies,
      isThai: isThai,
      referenceNow: referenceNow,
    );
  }

  /// Cancels existing pending alerts and reschedules everything from DB on Android.
  /// Returns the number of scheduled alerts.
  static Future<int> resyncFromDatabase(
    AppDatabase db, {
    required bool isThai,
    NotificationConfig? configOverride,
    bool requestPermissionIfEnabled = false,
  }) async {
    final config = configOverride ?? await NotificationConfig.load();
    final items = await loadUpcomingPreview(
      db,
      isThai: isThai,
      configOverride: config,
    );

    if (!isSupportedPlatform) {
      return items.length;
    }

    await initialize();
    if (config.enabled && requestPermissionIfEnabled) {
      await requestPermission();
    }

    try {
      await _plugin.cancelAll();
      if (!config.enabled || items.isEmpty) return 0;

      const androidDetails = AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.high,
        priority: Priority.high,
      );
      const details = NotificationDetails(android: androidDetails);

      int scheduledCount = 0;
      final nowTz = tz.TZDateTime.now(tz.local);

      for (final item in items) {
        final targetTz = tz.TZDateTime.from(item.scheduledAt, tz.local);
        if (!targetTz.isAfter(nowTz)) continue;

        await _plugin.zonedSchedule(
          item.id,
          item.title,
          item.body,
          targetTz,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents:
              item.repeatsDaily ? DateTimeComponents.time : null,
          payload: item.payload,
        );
        scheduledCount++;
      }

      return scheduledCount;
    } catch (e) {
      debugPrint('NotificationService.resyncFromDatabase error: $e');
      return items.length;
    }
  }

  /// Fires an immediate test notification on Android. Returns true if sent.
  static Future<bool> showTestNotification({required bool isThai}) async {
    if (!isSupportedPlatform) return false;
    await initialize();
    final permitted = await requestPermission();
    if (!permitted) return false;

    const androidDetails = AndroidNotificationDetails(
      _channelId,
      _channelName,
      channelDescription: _channelDesc,
      importance: Importance.max,
      priority: Priority.high,
    );
    const details = NotificationDetails(android: androidDetails);

    await _plugin.show(
      NotificationSchedulePlanner.testNotificationId,
      isThai ? 'OURS พร้อมแจ้งเตือนแล้ว 🔔' : 'OURS Notifications Active 🔔',
      isThai
          ? 'ทดสอบสำเร็จ! แตะเพื่อเปิดหน้าบันทึกด่วนทันที'
          : 'Test successful! Tap to open Quick Add',
      details,
      payload: ScheduledNotificationItem.payloadQuickAdd,
    );
    return true;
  }
}
