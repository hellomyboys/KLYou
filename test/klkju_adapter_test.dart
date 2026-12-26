// KLYou数据 -> XDYou 课表模型 的适配测试
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:watermeter/repository/klkju/klkju_classtable_adapter.dart';
import 'package:watermeter/repository/klkju/klkju_models.dart';

void main() {
  test('all_weeks_rows.json 转成 ClassTableData 的课程数与安排数正确', () {
    final raw =
        jsonDecode(
              File('test/fixtures/all_weeks_rows.json').readAsStringSync(),
            )
            as List;
    final rows = raw
        .map(
          (e) => KlkjuCourseRow.fromJson(Map<String, dynamic>.from(e as Map)),
        )
        .toList();

    final table = buildClassTableDataFromRows(
      rows,
      semesterCode: '2026-2027-1',
      termStartDay: '2026-08-31',
      semesterLength: 20,
    );

    // 13 门课、45 条互不重复的时间安排（与导出 xlsx 里的 13 门课一致）
    expect(table.classDetail.length, 13);
    expect(table.timeArrangement.length, 45);
    expect(table.semesterCode, '2026-2027-1');
    expect(table.termStartDay, '2026-08-31');
    expect(table.semesterLength, 20);

    // 抽查：大学英语I，2026-09-21（周一）1-2 节，4-11 周，王蕊，教2#北109
    final englishIndex = table.classDetail.indexWhere(
      (d) => d.name == '大学英语I',
    );
    expect(englishIndex, greaterThanOrEqualTo(0));
    final english = table.timeArrangement.firstWhere(
      (t) =>
          t.index == englishIndex && t.day == 1 && t.start == 1 && t.stop == 2,
    );
    expect(english.teacher, '王蕊');
    expect(english.classroom, '教2#北109');
    expect(english.weekList.length, 20);
    for (var week = 4; week <= 11; week++) {
      expect(english.weekList[week - 1], isTrue, reason: '第 $week 周应有课');
    }
    expect(english.weekList[0], isFalse, reason: '第 1 周不应有课');
    expect(english.weekList[11], isFalse, reason: '第 12 周不应有课');

    // 所有安排的下标、星期、节次都合法
    for (final t in table.timeArrangement) {
      expect(t.index, inInclusiveRange(0, table.classDetail.length - 1));
      expect(t.day, inInclusiveRange(1, 7));
      expect(t.start, greaterThanOrEqualTo(1));
      expect(t.stop, greaterThanOrEqualTo(t.start));
      expect(t.stop, lessThanOrEqualTo(10));
    }
  });
}
