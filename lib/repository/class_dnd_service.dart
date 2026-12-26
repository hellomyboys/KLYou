// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

// 上课自动勿扰：上课期间自动开启系统勿扰，下课后恢复原状。

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:watermeter/controller/class_schedule.dart';
import 'package:watermeter/model/china_holidays.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/preference.dart' as preference;

class ClassDndService {
  ClassDndService._();

  static const MethodChannel _channel = MethodChannel(
    'io.github.benderblog.traintime_pda/dnd',
  );

  /// 提前排多少天的上下课切换。
  static const int _daysToSchedule = 7;

  static bool get isEnabled =>
      preference.getBool(preference.Preference.enableClassDnd);

  static Future<bool> isAccessGranted() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('isAccessGranted') ?? false;
    } catch (e, stackTrace) {
      log.error('[ClassDndService] Failed to query DND access', e, stackTrace);
      return false;
    }
  }

  static Future<void> openAccessSettings() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod<void>('openAccessSettings');
  }

  /// 打开开关：先校验勿扰权限再按课表排程；关闭时取消所有切换并恢复勿扰状态。
  static Future<void> setEnabled(bool value) async {
    if (!Platform.isAndroid) return;
    if (value && !await isAccessGranted()) {
      throw Exception('Do Not Disturb access not granted');
    }
    await preference.setBool(preference.Preference.enableClassDnd, value);
    if (value) {
      await refresh();
    } else {
      await _channel.invokeMethod<void>('cancel');
    }
  }

  /// 重新计算未来几天的上课时间段并交给原生端排程。
  static Future<void> refresh() async {
    if (!Platform.isAndroid || !isEnabled) return;
    try {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final holidayQuiet = preference.getBool(
        preference.Preference.enableHolidayQuiet,
      );
      final intervals = <(DateTime, DateTime)>[];
      for (int offset = 0; offset <= _daysToSchedule; offset++) {
        final day = DateTime(today.year, today.month, today.day + offset);
        if (holidayQuiet && isChinaHoliday(day)) continue;
        for (final arrangement in classArrangementsOfDay(day)) {
          // 已结束的课跳过；正在上的课立即生效，保证下课的恢复闹钟不会被漏掉。
          if (!arrangement.endTime.isAfter(now)) continue;
          final start = arrangement.startTime.isAfter(now)
              ? arrangement.startTime
              : now.add(const Duration(seconds: 1));
          intervals.add((start, arrangement.endTime));
        }
      }
      intervals.sort((a, b) => a.$1.compareTo(b.$1));

      // 合并重叠的时间段，避免同一时间多次切换勿扰。
      final merged = <(DateTime, DateTime)>[];
      for (final interval in intervals) {
        if (merged.isNotEmpty && !interval.$1.isAfter(merged.last.$2)) {
          final last = merged.removeLast();
          merged.add((
            last.$1,
            interval.$2.isAfter(last.$2) ? interval.$2 : last.$2,
          ));
        } else {
          merged.add(interval);
        }
      }

      await _channel.invokeMethod<void>('schedule', <String, Object>{
        'starts': merged.map((i) => i.$1.millisecondsSinceEpoch).toList(),
        'ends': merged.map((i) => i.$2.millisecondsSinceEpoch).toList(),
      });
      log.info(
        '[ClassDndService] Scheduled ${merged.length} class intervals for Do Not Disturb.',
      );
    } catch (e, stackTrace) {
      log.error(
        '[ClassDndService] Failed to schedule Do Not Disturb alarms',
        e,
        stackTrace,
      );
    }
  }
}
