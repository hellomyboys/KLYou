// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

// Ongoing "current / next class" notification service.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:signals/signals.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:watermeter/controller/class_schedule.dart';
import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/model/home_arrangement.dart';
import 'package:watermeter/repository/localization.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/notification/course_reminder_service.dart';
import 'package:watermeter/repository/notification/notification_service.dart';
import 'package:watermeter/repository/preference.dart' as preference;
import 'package:watermeter/routing/routes.dart';

/// Channel and ids used by the ongoing notification. They are top level so the
/// background isolate (see [nextClassNotificationActionHandler]) can reuse them.
const String nextClassChannelId = 'next_class_ongoing';
const String nextClassChannelName = 'Next Class';
const String nextClassChannelDescription =
    'Ongoing notification showing the class in progress or the next class';
const String nextClassNotificationType = 'next_class';
const String nextClassActionShowNext = 'next_class_show_next';

/// Id of the ongoing notification itself. Boundary updates scheduled ahead of
/// time use ids right after it, so they can be told apart from other services.
const int nextClassNotificationId = 200000000;
const int _scheduledIdStart = nextClassNotificationId + 1;
const int _scheduledIdEnd = nextClassNotificationId + 1000;

AndroidNotificationDetails _buildAndroidDetails({
  List<AndroidNotificationAction>? actions,
}) => AndroidNotificationDetails(
  nextClassChannelId,
  nextClassChannelName,
  channelDescription: nextClassChannelDescription,
  importance: Importance.low,
  priority: Priority.low,
  ongoing: true,
  autoCancel: false,
  onlyAlertOnce: true,
  showWhen: false,
  playSound: false,
  enableVibration: false,
  silent: true,
  actions: actions,
);

/// Handles the "next class" action button in a background isolate, so it also
/// works when the app is not running. Everything needed is baked into the
/// notification payload, because no app state is available in this isolate.
@pragma('vm:entry-point')
Future<void> nextClassNotificationActionHandler(
  NotificationResponse response,
) async {
  if (response.actionId != nextClassActionShowNext) return;
  final payload = response.payload;
  if (payload == null || payload.isEmpty) return;
  try {
    final data = jsonDecode(payload) as Map<String, dynamic>;
    final title = data['nextTitle'] as String?;
    final body = data['nextBody'] as String?;
    if (title == null || body == null) return;
    await FlutterLocalNotificationsPlugin().show(
      id: nextClassNotificationId,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: _buildAndroidDetails(),
      ),
      payload: jsonEncode({'type': nextClassNotificationType}),
    );
  } catch (e) {
    debugPrint('[NextClassNotificationService] Action handler failed: $e');
  }
}

class _NextClassContent {
  const _NextClassContent({
    required this.title,
    required this.body,
    this.inClass = false,
    this.actionLabel,
    this.nextTitle,
    this.nextBody,
  });

  final String title;
  final String body;
  final bool inClass;
  final String? actionLabel;
  final String? nextTitle;
  final String? nextBody;

  String get payload => inClass
      ? jsonEncode({
          'type': nextClassNotificationType,
          'nextTitle': nextTitle,
          'nextBody': nextBody,
        })
      : jsonEncode({'type': nextClassNotificationType});
}

class NextClassNotificationService extends NotificationService
    with WidgetsBindingObserver {
  static final NextClassNotificationService _instance =
      NextClassNotificationService._internal();
  factory NextClassNotificationService() => _instance;

  NextClassNotificationService._internal()
    : super(androidNotificationDetails: _buildAndroidDetails()) {
    WidgetsBinding.instance.addObserver(this);
  }

  /// How many days ahead the boundary updates are scheduled for.
  static const int _daysToSchedule = 7;

  bool get isEnabled => preference.getBool(
    preference.Preference.enableNextClassNotification,
  );

  @override
  Future<void> initialize({
    String? timeZone,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async {
    await super.initialize(
      timeZone: timeZone,
      onDidReceiveBackgroundNotificationResponse:
          onDidReceiveBackgroundNotificationResponse ??
          nextClassNotificationActionHandler,
    );
    if (!_watchingData) {
      _watchingData = true;
      var firstRun = true;
      // 课表、自定义课程、考试、实验数据变化时自动刷新，不用等回前台。
      effect(() {
        classArrangementsOfDay(DateTime.now());
        if (firstRun) {
          firstRun = false;
          return;
        }
        _scheduleRefresh();
      });
    }
  }

  bool _watchingData = false;
  Timer? _refreshDebounce;

  void _scheduleRefresh() {
    if (!isEnabled) return;
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(const Duration(milliseconds: 600), refresh);
  }

  @override
  void handleNotificationTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload != null && payload.isNotEmpty) {
      try {
        final data = jsonDecode(payload);
        if (data is Map && data['type'] == nextClassNotificationType) {
          preference.debuggerKey.currentState?.push(
            Routes.resolveRoute(Routes.classTable),
          );
          return;
        }
      } catch (e, stackTrace) {
        log.error(
          '[NextClassNotificationService] Failed to parse payload',
          e,
          stackTrace,
        );
        return;
      }
    }
    // Payloads of other services (e.g. course reminders) are delegated so the
    // plugin only needs to keep a single tap handler.
    CourseReminderService().handleNotificationTap(response);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && isEnabled) {
      refresh();
    }
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    super.didChangeLocales(locales);
    if (isEnabled) {
      refresh();
    }
  }

  Future<void> setEnabled(bool value) async {
    if (value) {
      final hasNotificationPermission = await checkNotificationPermission();
      final hasExactAlarmPermission = await checkExactAlarmPermission();
      if (!hasNotificationPermission || !hasExactAlarmPermission) {
        throw Exception(
          '[NextClassNotificationService] Failed to enable due to no permission',
        );
      }
    }
    await preference.setBool(
      preference.Preference.enableNextClassNotification,
      value,
    );
    if (value) {
      await refresh();
    } else {
      await cancelAll();
    }
  }

  /// Cancels the ongoing notification and every scheduled boundary update.
  Future<void> cancelAll() async {
    try {
      await _cancelScheduledUpdates();
      await flutterLocalNotificationsPlugin.cancel(
        id: nextClassNotificationId,
      );
    } catch (e, stackTrace) {
      log.error(
        '[NextClassNotificationService] Failed to cancel notifications',
        e,
        stackTrace,
      );
    }
  }

  /// Recomputes the notification for "now" and reschedules every upcoming
  /// boundary (class start / end, midnight) for the next few days.
  Future<void> refresh() async {
    if (!isEnabled) return;
    try {
      await initialize();
    } catch (_) {
      return;
    }
    final now = DateTime.now();
    try {
      await _cancelScheduledUpdates();
      final scheduled = await _scheduleBoundaryUpdates(now);
      final current = _contentAt(now, classArrangementsOfDay(now));
      await _show(current);
      log.info(
        '[NextClassNotificationService] Refreshed: '
        'now="${current.title} / ${current.body}", '
        'scheduled $scheduled boundary updates',
      );
    } catch (e, stackTrace) {
      log.error(
        '[NextClassNotificationService] Failed to refresh',
        e,
        stackTrace,
      );
    }
  }

  Future<void> _cancelScheduledUpdates() async {
    final pending = await flutterLocalNotificationsPlugin
        .pendingNotificationRequests();
    for (final notification in pending) {
      if (notification.id >= _scheduledIdStart &&
          notification.id < _scheduledIdEnd) {
        await flutterLocalNotificationsPlugin.cancel(id: notification.id);
      }
    }
  }

  Future<int> _scheduleBoundaryUpdates(DateTime now) async {
    final today = DateTime(now.year, now.month, now.day);
    final events = <({DateTime time, _NextClassContent content})>[];
    for (var offset = 0; offset <= _daysToSchedule; offset++) {
      final day = DateTime(today.year, today.month, today.day + offset);
      final arrangements = classArrangementsOfDay(day);
      final boundaries = <DateTime>[
        // Midnight: switch to the next day's first class.
        if (offset > 0) DateTime(day.year, day.month, day.day, 0, 0, 1),
        for (final arrangement in arrangements) ...[
          arrangement.startTime.add(const Duration(seconds: 1)),
          arrangement.endTime.add(const Duration(seconds: 1)),
        ],
      ];
      for (final time in boundaries) {
        if (!time.isAfter(now)) continue;
        events.add((time: time, content: _contentAt(time, arrangements)));
      }
    }
    events.sort((a, b) => a.time.compareTo(b.time));

    var id = _scheduledIdStart;
    for (final event in events) {
      if (id >= _scheduledIdEnd) break;
      await flutterLocalNotificationsPlugin.zonedSchedule(
        id: id,
        title: event.content.title,
        body: event.content.body,
        scheduledDate: tz.TZDateTime.from(event.time, tz.local),
        notificationDetails: NotificationDetails(
          android: _buildAndroidDetails(
            actions: _actionsFor(event.content),
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: event.content.payload,
      );
      id++;
    }
    return id - _scheduledIdStart;
  }

  Future<void> _show(_NextClassContent content) async {
    await flutterLocalNotificationsPlugin.show(
      id: nextClassNotificationId,
      title: content.title,
      body: content.body,
      notificationDetails: NotificationDetails(
        android: _buildAndroidDetails(actions: _actionsFor(content)),
      ),
      payload: content.payload,
    );
  }

  List<AndroidNotificationAction>? _actionsFor(_NextClassContent content) {
    if (!content.inClass) return null;
    return <AndroidNotificationAction>[
      AndroidNotificationAction(
        nextClassActionShowNext,
        content.actionLabel ?? '',
        showsUserInterface: false,
        cancelNotification: false,
      ),
    ];
  }

  _NextClassContent _contentAt(DateTime time, List<HomeArrangement> day) {
    final tr = AppLocaleUtils.parse(_getCurrentLocale()).buildSync();
    final ongoing = day
        .where(
          (arrangement) =>
              !time.isBefore(arrangement.startTime) &&
              time.isBefore(arrangement.endTime),
        )
        .firstOrNull;
    final next = day
        .where((arrangement) => arrangement.startTime.isAfter(time))
        .firstOrNull;
    final nextContent = _describe(tr, next);
    if (ongoing != null) {
      return _NextClassContent(
        title: tr.nextClass.inClass,
        body: tr.nextClass.inClassHint,
        inClass: true,
        actionLabel: tr.nextClass.actionShowNext,
        nextTitle: nextContent.title,
        nextBody: nextContent.body,
      );
    }
    return nextContent;
  }

  _NextClassContent _describe(Translations tr, HomeArrangement? arrangement) {
    if (arrangement == null) {
      return _NextClassContent(
        title: tr.nextClass.title,
        body: tr.nextClass.noClass,
      );
    }
    final time = DateFormat('HH:mm').format(arrangement.startTime);
    final place = arrangement.place?.trim() ?? '';
    return _NextClassContent(
      title: tr.nextClass.title,
      body: place.isEmpty
          ? tr.nextClass.bodyNoPlace(name: arrangement.name, time: time)
          : tr.nextClass.body(
              name: arrangement.name,
              time: time,
              place: place,
            ),
    );
  }

  String _getCurrentLocale() => Localization.fromPreference().resolved.string;

}
