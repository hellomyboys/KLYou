// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

// 课表小组件自动刷新：在每天零点和每节课结束时刻触发小组件重新加载数据，
// 让「已上完的课收起」「今日上完自动切明日」「第二天切回当天」自动生效。

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:watermeter/controller/class_schedule.dart';
import 'package:watermeter/repository/logger.dart';

class ClasstableWidgetRefreshService {
  ClasstableWidgetRefreshService._();

  static const MethodChannel _channel = MethodChannel(
    'io.github.benderblog.traintime_pda/widget',
  );

  static const int _daysToSchedule = 7;

  static Future<void> scheduleRefresh() async {
    if (!Platform.isAndroid) return;
    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final times = <DateTime>[];
      // 每天零点后 5 秒：新的一天切回当天课表
      for (int offset = 1; offset <= _daysToSchedule; offset++) {
        times.add(
          DateTime(today.year, today.month, today.day + offset, 0, 0, 5),
        );
      }
      // 每节课结束后 1 秒：收起已上完的课，今日全上完则切明日
      for (int offset = 0; offset <= _daysToSchedule; offset++) {
        final day = DateTime(today.year, today.month, today.day + offset);
        for (final arrangement in classArrangementsOfDay(day)) {
          final time = arrangement.endTime.add(const Duration(seconds: 1));
          if (time.isAfter(now)) times.add(time);
        }
      }
      times.sort();
      await _channel.invokeMethod<void>('scheduleRefresh', <String, Object>{
        'times': times.map((t) => t.millisecondsSinceEpoch).toList(),
      });
      log.info(
        '[ClasstableWidgetRefresh] Scheduled ${times.length} widget refreshes.',
      );
    } catch (e, stackTrace) {
      log.error(
        '[ClasstableWidgetRefresh] Failed to schedule widget refresh',
        e,
        stackTrace,
      );
    }
  }
}
