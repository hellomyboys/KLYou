// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

// 汇总某一天的课程安排：课程表 + 自定义课程（昆仑版没有考试和实验数据）。

import 'package:intl/intl.dart' show DateFormat;
import 'package:watermeter/controller/classtable_controller.dart';
import 'package:watermeter/controller/custom_class_controller.dart';
import 'package:watermeter/model/home_arrangement.dart';

List<HomeArrangement> classArrangementsOfDay(DateTime day) {
  final formatter = DateFormat(HomeArrangement.format);
  final result = <HomeArrangement>[
    ...ClassTableController.i.getArrangementOfDay(day),
    ..._customClassesOfDay(day, formatter),
  ];
  result.sort();
  return result;
}

List<HomeArrangement> _customClassesOfDay(DateTime day, DateFormat formatter) {
  final result = <HomeArrangement>[];
  final customClasses = CustomClassController.i.customClassesSignal.value;
  for (var index = 0; index < customClasses.length; index++) {
    final customClass = customClasses[index];
    for (final timeRange in customClass.timeRanges) {
      final start = timeRange.startTime;
      if (start.year != day.year ||
          start.month != day.month ||
          start.day != day.day) {
        continue;
      }
      result.add(
        HomeArrangement(
          name: customClass.name,
          teacher: customClass.teacher,
          place: customClass.classroom,
          colorIndex: index,
          startTimeStr: formatter.format(start),
          endTimeStr: formatter.format(timeRange.endTime),
        ),
      );
    }
  }
  return result;
}
