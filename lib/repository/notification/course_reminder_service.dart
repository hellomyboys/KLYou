// Copyright 2025 Hazuki Keatsu and contributors
// Copyright 2025 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

// Course reminder notification service implementation

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:watermeter/controller/classtable_controller.dart';
import 'package:watermeter/controller/class_schedule.dart';
import 'package:watermeter/controller/custom_class_controller.dart';
import 'package:watermeter/model/china_holidays.dart';
import 'package:watermeter/model/time_list.dart';
import 'package:watermeter/model/home_arrangement.dart';
import 'package:watermeter/model/xidian_ids/classtable.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/notification/notification_service.dart';
import 'package:watermeter/repository/localization.dart';
import 'package:watermeter/repository/preference.dart' as preference;
import 'package:watermeter/routing/routes.dart';
import 'package:watermeter/generated/translations.g.dart';

/// Course Reminder Service implementation
class CourseReminderService extends NotificationService
    with WidgetsBindingObserver {
  static final CourseReminderService _instance =
      CourseReminderService._internal(
        androidNotificationDetails: const AndroidNotificationDetails(
          'course_reminder',
          'Course Reminder',
          channelDescription:
              'Course reminder notifications for upcoming classes',
          importance: Importance.max,
          priority: Priority.max,
          audioAttributesUsage: AudioAttributesUsage.notification,
          playSound: true,
          enableVibration: true,
        ),
        darwinNotificationDetails: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          sound: 'default',
        ),
      );
  factory CourseReminderService() => _instance;
  CourseReminderService._internal({
    super.androidNotificationDetails,
    super.darwinNotificationDetails,
  }) {
    WidgetsBinding.instance.addObserver(this);
  }

  static const int _notificationIdPrefix = 10;
  static const int _stagedNotificationIdPrefix = 11;
  static const int _notificationIdBase = 10000000;

  // Configuration getters - encapsulate preference access
  bool get isEnabled =>
      preference.getBool(preference.Preference.enableCourseReminder);

  int get minutesBefore =>
      preference.getInt(preference.Preference.courseReminderMinutesBefore);

  int get daysToSchedule =>
      preference.getInt(preference.Preference.courseReminderDaysToSchedule);

  /// 上课提醒：上课那一刻再提醒一次。
  bool get enableClassStartReminder =>
      preference.getBool(preference.Preference.enableClassStartReminder);

  /// 下课提醒：下课前提醒一次。
  bool get enableClassEndReminder =>
      preference.getBool(preference.Preference.enableClassEndReminder);

  /// 下课提醒提前的分钟数，未设置时默认 10 分钟。
  int get classEndReminderMinutesBefore {
    final int value = preference.getInt(
      preference.Preference.classEndReminderMinutesBefore,
    );
    return value > 0 ? value : 10;
  }

  bool get _hasStagedReminderEnabled =>
      enableClassStartReminder || enableClassEndReminder;

  /// 节假日不打扰：放假期间不排任何课程提醒。
  bool get enableHolidayQuiet =>
      preference.getBool(preference.Preference.enableHolidayQuiet);

  Future<void> setEnableHolidayQuiet(bool value) async {
    await preference.setBool(preference.Preference.enableHolidayQuiet, value);
    if (isEnabled || _hasStagedReminderEnabled) {
      await validateAndUpdateNotifications();
    }
  }

  bool _isQuietDay(DateTime time) => enableHolidayQuiet && isChinaHoliday(time);

  String get lastLocale =>
      preference.getString(preference.Preference.notificationLastLocale);

  // Configuration setters with automatic notification update
  Future<void> setEnabled(bool value) async {
    if (value) {
      // Check permissions before enabling
      final hasNotificationPermission = await checkNotificationPermission();
      final hasExactAlarmPermission = await checkExactAlarmPermission();

      if (!hasNotificationPermission || !hasExactAlarmPermission) {
        log.info(
          '[CourseReminderService] Failed to enable due to no permission',
        );
        throw Exception(
          "[CourseReminderService] Failed to enable due to no permission",
        );
      }
    }
    await preference.setBool(preference.Preference.enableCourseReminder, value);
    if (value) {
      log.info('[CourseReminderService] Enabled, scheduling notifications');
      await scheduleNotificationsFromCourseData(
        daysToSchedule: daysToSchedule,
        minutesBefore: minutesBefore,
      );
    } else {
      log.info(
        '[CourseReminderService] Disabled, cancelling all notifications',
      );
      if (_hasStagedReminderEnabled) {
        // 分阶段提醒是独立开关，关掉课前提醒时只清掉课前那一批。
        await _cancelPreClassNotifications();
        await _rescheduleStagedReminders();
      } else {
        await cancelAllCourseNotifications();
      }
    }
  }

  Future<void> setMinutesBefore(int value) async {
    await preference.setInt(
      preference.Preference.courseReminderMinutesBefore,
      value,
    );
    if (isEnabled) {
      log.info(
        '[CourseReminderService] Minutes before changed to $value, updating notifications',
      );
      await validateAndUpdateNotifications();
    }
  }

  Future<void> setDaysToSchedule(int value) async {
    await preference.setInt(
      preference.Preference.courseReminderDaysToSchedule,
      value,
    );
    if (isEnabled) {
      log.info(
        '[CourseReminderService] Days to schedule changed to $value, updating notifications',
      );
      await validateAndUpdateNotifications();
    }
  }

  /// 分阶段提醒（上课提醒 / 下课提醒）的开关与提前时间。
  Future<void> setEnableClassStartReminder(bool value) async {
    if (value) await _ensureReminderPermission();
    await preference.setBool(
      preference.Preference.enableClassStartReminder,
      value,
    );
    await _rescheduleStagedReminders();
  }

  Future<void> setEnableClassEndReminder(bool value) async {
    if (value) await _ensureReminderPermission();
    await preference.setBool(
      preference.Preference.enableClassEndReminder,
      value,
    );
    await _rescheduleStagedReminders();
  }

  Future<void> setClassEndReminderMinutesBefore(int value) async {
    await preference.setInt(
      preference.Preference.classEndReminderMinutesBefore,
      value,
    );
    if (_hasStagedReminderEnabled) await _rescheduleStagedReminders();
  }

  Future<void> _ensureReminderPermission() async {
    final hasNotificationPermission = await checkNotificationPermission();
    final hasExactAlarmPermission = await checkExactAlarmPermission();
    if (!hasNotificationPermission || !hasExactAlarmPermission) {
      throw Exception(
        '[CourseReminderService] Failed to enable staged reminder due to no permission',
      );
    }
  }

  Future<void> _rescheduleStagedReminders() async {
    try {
      await _cancelStagedNotifications();
      if (_hasStagedReminderEnabled) {
        await scheduleStagedReminders(
          daysToSchedule: daysToSchedule > 0 ? daysToSchedule : 7,
        );
      }
    } catch (e, stackTrace) {
      log.error(
        '[CourseReminderService] Failed to reschedule staged reminders',
        e,
        stackTrace,
      );
    }
  }

  Future<void> _setLastLocale(String value) async {
    await preference.setString(
      preference.Preference.notificationLastLocale,
      value,
    );
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    super.didChangeLocales(locales);
    // When system locale changes while app is running, reschedule notifications
    // Note: This won't trigger on cold start, but scheduleNotificationsFromCourseData
    // already handles locale dynamically on each call
    log.info(
      '[CourseReminderService] [didChangeLocales] System locale changed, rescheduling notifications...',
    );

    // Check if notifications are enabled
    if (!isEnabled) {
      log.info(
        '[CourseReminderService] [didChangeLocales] Notifications not enabled, skipping reschedule',
      );
      return;
    }

    // Reschedule notifications with new locale (run asynchronously)
    _rescheduleNotificationsOnLocaleChange();
  }

  /// Internal method to reschedule notifications when locale changes
  Future<void> _rescheduleNotificationsOnLocaleChange() async {
    log.info(
      '[CourseReminderService] [_rescheduleNotificationsOnLocaleChange] Starting locale change reschedule...',
    );
    try {
      log.info(
        '[CourseReminderService] [_rescheduleNotificationsOnLocaleChange] Config: daysToSchedule=$daysToSchedule, minutesBefore=$minutesBefore',
      );

      log.info(
        '[CourseReminderService] [_rescheduleNotificationsOnLocaleChange] Cancelling all notifications...',
      );
      await cancelAllCourseNotifications();

      log.info(
        '[CourseReminderService] [_rescheduleNotificationsOnLocaleChange] Rescheduling notifications with new locale...',
      );
      await scheduleNotificationsFromCourseData(
        daysToSchedule: daysToSchedule,
        minutesBefore: minutesBefore,
      );

      log.info(
        '[CourseReminderService] [_rescheduleNotificationsOnLocaleChange] Locale change reschedule completed successfully',
      );
    } catch (e, stackTrace) {
      log.error(
        '[CourseReminderService] [_rescheduleNotificationsOnLocaleChange] Failed to reschedule notifications on locale change',
        e,
        stackTrace,
      );
    }
  }

  @override
  void handleNotificationTap(NotificationResponse response) {
    log.info(
      '[CourseReminderService] [handleNotificationTap] Notification tapped',
    );

    if (response.payload == null || response.payload!.isEmpty) {
      log.warning(
        '[CourseReminderService] [handleNotificationTap] No payload in notification',
      );
      return;
    }

    try {
      final Map<String, dynamic> payload = jsonDecode(response.payload!);
      final String? type = payload['type'];

      if (type != 'course_reminder') {
        log.warning(
          '[CourseReminderService] [handleNotificationTap] Unknown notification type: $type',
        );
        return;
      }

      final navigator = preference.debuggerKey.currentState;
      if (navigator != null) {
        navigator.push(Routes.resolveRoute(Routes.classTable));
        log.info(
          '[CourseReminderService] [handleNotificationTap] Navigated to class table',
        );
      } else {
        log.warning(
          '[CourseReminderService] [handleNotificationTap] Navigator not available',
        );
      }
    } catch (e, stackTrace) {
      log.error(
        '[CourseReminderService] [handleNotificationTap] Failed to parse notification payload',
        e,
        stackTrace,
      );
    }
  }

  /// Generate a stable notification ID from a unique key.
  ///
  /// IDs stay in the same numeric bucket so `isCourseReminderNotificationId`
  /// continues to work, while removing random collisions from parallel
  /// scheduling.
  int _generateNotificationId(String uniqueKey) =>
      _generateIdWithPrefix(uniqueKey, _notificationIdPrefix);

  int _generateStagedNotificationId(String uniqueKey) =>
      _generateIdWithPrefix(uniqueKey, _stagedNotificationIdPrefix);

  int _generateIdWithPrefix(String uniqueKey, int prefix) {
    const int fnvOffsetBasis = 0x811C9DC5;
    const int fnvPrime = 0x01000193;

    int hash = fnvOffsetBasis;
    for (final codeUnit in uniqueKey.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * fnvPrime) & 0x7fffffff;
    }

    final int minId = prefix * _notificationIdBase;
    return minId + (hash % _notificationIdBase);
  }

  static bool isCourseReminderNotificationId(int id) {
    final int minId = _notificationIdPrefix * _notificationIdBase;
    final int maxId = (_stagedNotificationIdPrefix + 1) * _notificationIdBase;
    return id >= minId && id < maxId;
  }

  static bool _isPreClassNotificationId(int id) =>
      id >= _notificationIdPrefix * _notificationIdBase &&
      id < (_notificationIdPrefix + 1) * _notificationIdBase;

  static bool _isStagedNotificationId(int id) =>
      id >= _stagedNotificationIdPrefix * _notificationIdBase &&
      id < (_stagedNotificationIdPrefix + 1) * _notificationIdBase;

  /// Calculate the start time of the class
  DateTime _calculateClassStartTime(
    DateTime semesterStartDate,
    int weekIndex,
    int weekday,
    int startClass,
  ) {
    DateTime weekStart = semesterStartDate.add(Duration(days: weekIndex * 7));
    DateTime classDate = weekStart.add(Duration(days: weekday - 1));

    String timeStr = timeList[(startClass - 1) * 2];
    List<String> timeParts = timeStr.split(':');
    int hour = int.parse(timeParts[0]);
    int minute = int.parse(timeParts[1]);

    return DateTime(
      classDate.year,
      classDate.month,
      classDate.day,
      hour,
      minute,
    );
  }

  String _getCurrentLocale() => Localization.fromPreference().resolved.string;

  bool get hasSchedulableReminderSourceData {
    final classTableData =
        ClassTableController.i.classTableComputedSignal.value;
    final hasClassTableData = classTableData.termStartDay.isNotEmpty;
    final hasCustomClassData =
        CustomClassController.i.customClassesSignal.value.isNotEmpty;

    return hasClassTableData || hasCustomClassData;
  }

  Future<void> _scheduleNotificationFromCustomCourseData({
    int daysToSchedule = 7,
    int minutesBefore = 5,
  }) async {
    log.info(
      '[CourseReminderService] [scheduleNotificationsFromCustomCourseData] Starting to schedule notifications (daysToSchedule: $daysToSchedule, minutesBefore: $minutesBefore)...',
    );
    try {
      final controller = CustomClassController.i;
      final classTableController = ClassTableController.i;

      final now = DateTime.now();
      final endDate = now.add(Duration(days: daysToSchedule));

      final data = controller.customClasses;

      if (data.isEmpty) {
        log.warning(
          '[CourseReminderService] [scheduleNotificationsFromCustomCourseData] CustomClass data is empty.',
        );
        return;
      }

      final tr = AppLocaleUtils.parse(_getCurrentLocale()).buildSync();
      int scheduledCount = 0;

      for (final customClass in data) {
        for (final timeRange in customClass.timeRanges) {
          final DateTime classStartTime = timeRange.startTime;

          if (classStartTime.isBefore(now) || classStartTime.isAfter(endDate)) {
            continue;
          }
          if (_isQuietDay(classStartTime)) continue;

          final DateTime notificationTime = classStartTime.subtract(
            Duration(minutes: minutesBefore),
          );

          if (notificationTime.isBefore(now)) {
            continue;
          }

          int weekIndex = 0;
          weekIndex = classTableController.getCurrentWeek(classStartTime);
          if (weekIndex < 0) {
            weekIndex = 0;
          }

          final int notificationId = _generateNotificationId(
            'custom|${customClass.id}|${timeRange.id}|'
            '${classStartTime.toIso8601String()}|$minutesBefore|$weekIndex',
          );

          String title = tr.courseReminder.title(name: customClass.name);

          String body = tr.courseReminder.body(time: minutesBefore.toString());

          if (customClass.classroom != null &&
              customClass.classroom!.isNotEmpty) {
            body +=
                '\n${tr.courseReminder.location(location: customClass.classroom!)}';
          }
          if (customClass.teacher != null && customClass.teacher!.isNotEmpty) {
            body +=
                '\n${tr.courseReminder.teacher(teacher: customClass.teacher!)}';
          }

          final Map<String, dynamic> payload = {
            'type': 'course_reminder',
            'className': customClass.name,
            'weekIndex': weekIndex,
          };

          await scheduleNotification(
            id: notificationId,
            title: title,
            body: body,
            scheduledTime: notificationTime,
            payload: jsonEncode(payload),
          );

          scheduledCount++;
        }
      }

      log.info(
        '[CourseReminderService] [scheduleNotificationsFromCustomCourseData] Scheduled $scheduledCount custom course reminder notifications',
      );
    } catch (e, stackTrace) {
      log.error(
        '[CourseReminderService] [scheduleNotificationsFromCustomCourseData] Failed to schedule custom course reminder notifications',
        e,
        stackTrace,
      );
    }
  }

  Future<void> _scheduleNotificationFromCourseData({
    int daysToSchedule = 7,
    int minutesBefore = 5,
  }) async {
    log.info(
      '[CourseReminderService] [scheduleNotificationsFromCourseData] Starting to schedule notifications (daysToSchedule: $daysToSchedule, minutesBefore: $minutesBefore)...',
    );
    try {
      final controller = ClassTableController.i;
      final ClassTableData data = controller.classTableComputedSignal.value;

      if (data.termStartDay.isEmpty) {
        log.warning(
          '[CourseReminderService] [scheduleNotificationsFromCourseData] Course data not available, cannot schedule notifications',
        );
        return;
      }

      DateTime semesterStartDate = DateTime.parse(data.termStartDay);
      DateTime now = DateTime.now();

      int currentWeek = controller.getCurrentWeek(now);
      if (currentWeek < 0) currentWeek = 0;

      DateTime endDate = now.add(Duration(days: daysToSchedule));
      int endWeek = controller.getCurrentWeek(endDate);
      if (endWeek >= data.semesterLength) {
        endWeek = data.semesterLength - 1;
      }

      log.info(
        '[CourseReminderService] [scheduleNotificationsFromCourseData] Scheduling from week $currentWeek to week $endWeek',
      );

      int scheduledCount = 0;

      final tr = AppLocaleUtils.parse(_getCurrentLocale()).buildSync();

      for (int weekIndex = currentWeek; weekIndex <= endWeek; weekIndex++) {
        for (var timeArrangement in data.timeArrangement) {
          if (weekIndex >= timeArrangement.weekList.length ||
              !timeArrangement.weekList[weekIndex]) {
            continue;
          }

          DateTime classStartTime = _calculateClassStartTime(
            semesterStartDate,
            weekIndex,
            timeArrangement.day,
            timeArrangement.start,
          );

          if (classStartTime.isBefore(now) || classStartTime.isAfter(endDate)) {
            continue;
          }
          if (_isQuietDay(classStartTime)) continue;

          DateTime notificationTime = classStartTime.subtract(
            Duration(minutes: minutesBefore),
          );

          if (notificationTime.isBefore(now)) {
            continue;
          }

          ClassDetail classDetail = data.getClassDetail(timeArrangement);

          int notificationId = _generateNotificationId(
            'course|${timeArrangement.index}|${classDetail.name}|'
            '${classStartTime.toIso8601String()}|$minutesBefore|$weekIndex',
          );

          String title = tr.courseReminder.title(name: classDetail.name);

          String body = tr.courseReminder.body(time: minutesBefore.toString());

          if (timeArrangement.classroom != null &&
              timeArrangement.classroom!.isNotEmpty) {
            body +=
                '\n${tr.courseReminder.location(location: timeArrangement.classroom!)}';
          }
          if (timeArrangement.teacher != null &&
              timeArrangement.teacher!.isNotEmpty) {
            body +=
                '\n${tr.courseReminder.teacher(teacher: timeArrangement.teacher!)}';
          }

          Map<String, dynamic> payload = {
            'type': 'course_reminder',
            'className': classDetail.name,
            'weekIndex': weekIndex,
          };

          await scheduleNotification(
            id: notificationId,
            title: title,
            body: body,
            scheduledTime: notificationTime,
            payload: jsonEncode(payload),
          );

          scheduledCount++;
        }
      }

      log.info(
        '[CourseReminderService] [scheduleNotificationsFromCourseData] Scheduled $scheduledCount course reminder notifications',
      );
      await _saveScheduleConfig(daysToSchedule, minutesBefore);
    } catch (e, stackTrace) {
      log.error(
        'Failed to schedule course reminder notifications',
        e,
        stackTrace,
      );
      rethrow;
    }
  }

  /// 按课表数据排提醒（课程表 + 自定义课程）。
  Future<void> scheduleNotificationsFromCourseData({
    int daysToSchedule = 7,
    int minutesBefore = 5,
  }) async {
    try {
      // 课程表、自定义课程、分阶段提醒一起排。
      await Future.wait([
        _scheduleNotificationFromCourseData(
          daysToSchedule: daysToSchedule,
          minutesBefore: minutesBefore,
        ),
        _scheduleNotificationFromCustomCourseData(
          daysToSchedule: daysToSchedule,
          minutesBefore: minutesBefore,
        ),
        if (_hasStagedReminderEnabled)
          scheduleStagedReminders(daysToSchedule: daysToSchedule),
      ]);
    } catch (e, stackTrace) {
      log.error(
        '[CourseReminderService] [scheduleNotificationsFromCourseData] Failed to schedule notifications from course data',
        e,
        stackTrace,
      );
    }
  }

  /// Validate and update the scheduled notification
  Future<void> validateAndUpdateNotifications() async {
    log.info(
      '[CourseReminderService] [validateAndUpdateNotifications] Validating scheduled notifications...',
    );
    try {
      // Check if notifications are enabled first
      if (!isEnabled && !_hasStagedReminderEnabled) {
        log.info(
          '[CourseReminderService] [validateAndUpdateNotifications] Notifications not enabled, skipping validation',
        );
        await cancelAllCourseNotifications();
        return;
      }

      if (!hasSchedulableReminderSourceData) {
        log.warning(
          '[CourseReminderService] [validateAndUpdateNotifications] No schedulable reminder source data available, cannot validate notifications',
        );
        return;
      }

      // Load configuration
      final config = await _loadScheduleConfig();
      final int daysToSchedule = config?['daysToSchedule'] ?? 7;
      final int minutesBefore = config?['minutesBefore'] ?? 5;

      // Check if locale has changed
      final currentLocale = _getCurrentLocale();
      final lastLocale = config?['lastLocale'] as String?;

      if (lastLocale != null && lastLocale != currentLocale) {
        log.info(
          '[CourseReminderService] [validateAndUpdateNotifications] Locale changed from $lastLocale to $currentLocale',
        );
      }

      // Simplified approach: cancel all and reschedule
      // This handles all cases: locale change, course updates, expired notifications, etc.
      log.info(
        '[CourseReminderService] [validateAndUpdateNotifications] Cancelling all existing notifications...',
      );
      await cancelAllCourseNotifications();

      log.info(
        '[CourseReminderService] [validateAndUpdateNotifications] Rescheduling notifications (daysToSchedule: $daysToSchedule, minutesBefore: $minutesBefore)...',
      );
      if (isEnabled) {
        // 课前提醒和分阶段提醒一起排。
        await scheduleNotificationsFromCourseData(
          daysToSchedule: daysToSchedule,
          minutesBefore: minutesBefore,
        );
      } else {
        // 只开了分阶段提醒。
        await scheduleStagedReminders(daysToSchedule: daysToSchedule);
      }

      final newCount = await getPendingCourseNotificationsCount();
      log.info(
        '[CourseReminderService] [validateAndUpdateNotifications] Successfully rescheduled $newCount notifications',
      );
    } catch (e, stackTrace) {
      log.error(
        '[CourseReminderService] [validateAndUpdateNotifications] Failed to validate and update notifications',
        e,
        stackTrace,
      );
    }
  }

  /// 分阶段提醒：上课那一刻的「上课提醒」和下课前 N 分钟的「下课提醒」。
  ///
  /// 数据源与课前提醒一致：课程表、自定义课程、考试、实验。
  Future<void> scheduleStagedReminders({int daysToSchedule = 7}) async {
    final bool startEnabled = enableClassStartReminder;
    final bool endEnabled = enableClassEndReminder;
    if (!startEnabled && !endEnabled) return;
    log.info(
      '[CourseReminderService] [scheduleStagedReminders] Starting '
      '(daysToSchedule: $daysToSchedule, start: $startEnabled, end: $endEnabled)...',
    );
    try {
      final now = DateTime.now();
      final endDate = now.add(Duration(days: daysToSchedule));
      final today = DateTime(now.year, now.month, now.day);
      final tr = AppLocaleUtils.parse(_getCurrentLocale()).buildSync();
      final int endMinutesBefore = classEndReminderMinutesBefore;
      int scheduledCount = 0;

      for (int offset = 0; offset <= daysToSchedule; offset++) {
        final day = DateTime(today.year, today.month, today.day + offset);
        if (_isQuietDay(day)) continue;
        for (final arrangement in classArrangementsOfDay(day)) {
          final start = arrangement.startTime;
          if (start.isAfter(endDate)) continue;

          if (startEnabled && start.isAfter(now)) {
            final id = _generateStagedNotificationId(
              'stage_start|${arrangement.name}|${arrangement.place}|$start',
            );
            await scheduleNotification(
              id: id,
              title: tr.courseReminder.classStartTitle(
                name: arrangement.name,
              ),
              body: _stageBody(
                tr,
                tr.courseReminder.classStartBody,
                arrangement,
              ),
              scheduledTime: start,
              payload: jsonEncode({
                'type': 'course_reminder',
                'className': arrangement.name,
              }),
            );
            scheduledCount++;
          }

          if (endEnabled) {
            final notifyTime = arrangement.endTime.subtract(
              Duration(minutes: endMinutesBefore),
            );
            if (notifyTime.isAfter(now) && !notifyTime.isAfter(endDate)) {
              final id = _generateStagedNotificationId(
                'stage_end|${arrangement.name}|${arrangement.place}|'
                '${arrangement.endTime}',
              );
              await scheduleNotification(
                id: id,
                title: tr.courseReminder.classEndTitle(name: arrangement.name),
                body: tr.courseReminder.classEndBody(
                  time: endMinutesBefore.toString(),
                ),
                scheduledTime: notifyTime,
                payload: jsonEncode({
                  'type': 'course_reminder',
                  'className': arrangement.name,
                }),
              );
              scheduledCount++;
            }
          }
        }
      }

      log.info(
        '[CourseReminderService] [scheduleStagedReminders] Scheduled $scheduledCount staged reminders',
      );
    } catch (e, stackTrace) {
      log.error(
        '[CourseReminderService] [scheduleStagedReminders] Failed to schedule staged reminders',
        e,
        stackTrace,
      );
      rethrow;
    }
  }

  String _stageBody(
    Translations tr,
    String base,
    HomeArrangement arrangement,
  ) {
    var body = base;
    final place = arrangement.place?.trim() ?? '';
    final teacher = arrangement.teacher?.trim() ?? '';
    if (place.isNotEmpty) {
      body += '\n${tr.courseReminder.location(location: place)}';
    }
    if (teacher.isNotEmpty) {
      body += '\n${tr.courseReminder.teacher(teacher: teacher)}';
    }
    return body;
  }

  Future<void> _cancelPreClassNotifications() async {
    final pendingNotifications = await getPendingNotifications();
    for (final notification in pendingNotifications.where(
      (n) => _isPreClassNotificationId(n.id),
    )) {
      await cancelNotification(notification.id);
    }
  }

  Future<void> _cancelStagedNotifications() async {
    final pendingNotifications = await getPendingNotifications();
    for (final notification in pendingNotifications.where(
      (n) => _isStagedNotificationId(n.id),
    )) {
      await cancelNotification(notification.id);
    }
  }

  /// Cancel all the course reminder notification (includes experiments)
  Future<void> cancelAllCourseNotifications() async {
    try {
      final pendingNotifications = await getPendingNotifications();
      final courseNotifications = pendingNotifications.where(
        (n) => CourseReminderService.isCourseReminderNotificationId(n.id),
      );

      for (var notification in courseNotifications) {
        await cancelNotification(notification.id);
      }

      log.info(
        'Cancelled ${courseNotifications.length} course reminder notifications (includes experiments)',
      );
    } catch (e, stackTrace) {
      log.error('Failed to cancel course notifications', e, stackTrace);
      rethrow;
    }
  }

  /// Save the config
  Future<void> _saveScheduleConfig(
    int daysToSchedule,
    int minutesBefore,
  ) async {
    await preference.setInt(
      preference.Preference.courseReminderDaysToSchedule,
      daysToSchedule,
    );
    await preference.setInt(
      preference.Preference.courseReminderMinutesBefore,
      minutesBefore,
    );

    String currentLocale = _getCurrentLocale();
    await _setLastLocale(currentLocale);
  }

  /// Load the config
  Future<Map<String, dynamic>?> _loadScheduleConfig() async {
    // Return null only if essential config is missing (0 means not configured yet)
    if (daysToSchedule == 0 || minutesBefore == 0) {
      return null;
    }

    return {
      'daysToSchedule': daysToSchedule,
      'minutesBefore': minutesBefore,
      'lastLocale': lastLocale,
    };
  }

  /// Get the number of scheduled course reminder notifications (includes experiments)
  Future<int> getPendingCourseNotificationsCount() async {
    try {
      final pendingNotifications = await getPendingNotifications();
      return pendingNotifications
          .where(
            (n) => CourseReminderService.isCourseReminderNotificationId(n.id),
          )
          .length;
    } catch (e, stackTrace) {
      log.error('Failed to get pending notifications count', e, stackTrace);
      return 0;
    }
  }
}
