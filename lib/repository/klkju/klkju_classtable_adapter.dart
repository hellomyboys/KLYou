// 把昆仑教务的课表数据（按周摊平的每条上课记录）转换成 XDYou 的课表模型 ClassTableData。

import 'package:watermeter/model/xidian_ids/classtable.dart';
import 'package:watermeter/repository/klkju/klkju_models.dart';

/// 将昆仑课程记录转成课表模型。
///
/// - 同一门课（同名）合并为一个 [ClassDetail]
/// - 同一组（课程、星期、起止节次、教室、教师、周次）只生成一条 [TimeArrangement]，
///   上课周次写成布尔数组
/// - 教务返回的是「每周一条」的摊平数据，同一条课会重复出现，这里负责去重
ClassTableData buildClassTableDataFromRows(
  List<KlkjuCourseRow> rows, {
  required String semesterCode,
  required String termStartDay,
  required int semesterLength,
}) {
  final table = ClassTableData(
    semesterLength: semesterLength,
    semesterCode: semesterCode,
    termStartDay: termStartDay,
  );

  // 去重：同一安排只出现一次
  final seenArrangements = <String>{};
  // 每门课对应的 ClassDetail 下标（按课程名合并，与 ClassDetail 的相等规则一致）
  final detailIndexByName = <String, int>{};

  for (final row in rows) {
    final day = _weekdayOf(row.date);
    if (day == null || row.courseName.isEmpty) continue;
    if (row.startUnit <= 0 || row.endUnit < row.startUnit) continue;

    final dedupeKey = [
      row.courseCode,
      row.courseName,
      day,
      row.startUnit,
      row.endUnit,
      row.classroom,
      row.teacher,
      row.weeks,
    ].join('|');
    if (!seenArrangements.add(dedupeKey)) continue;

    var index = detailIndexByName[row.courseName];
    if (index == null) {
      table.classDetail.add(
        ClassDetail(name: row.courseName, code: row.courseCode),
      );
      index = table.classDetail.length - 1;
      detailIndexByName[row.courseName] = index;
    }

    final weekSet = row.weekSet;
    final weekList = List<bool>.generate(
      semesterLength,
      (i) => weekSet.contains(i + 1),
    );

    table.timeArrangement.add(
      TimeArrangement(
        source: Source.school,
        index: index,
        day: day,
        start: row.startUnit,
        stop: row.endUnit,
        weekList: weekList,
        teacher: row.teacher.isEmpty ? null : row.teacher,
        classroom: row.classroom.isEmpty ? null : row.classroom,
      ),
    );
  }

  return table;
}

/// 由日期字符串（yyyy-MM-dd）算星期几：1=周一 … 7=周日
int? _weekdayOf(String date) {
  try {
    return DateTime.parse(date).weekday;
  } catch (_) {
    return null;
  }
}
