// 昆仑教务接口的数据模型。

/// 图形验证码（/verify-code 返回）
class KlkjuCaptcha {
  final bool enable;
  final String key;
  final String imageBase64;

  const KlkjuCaptcha({
    required this.enable,
    required this.key,
    required this.imageBase64,
  });
}

/// 登录结果
class KlkjuLoginResult {
  final String token;
  final String secret;
  final String userName;
  final String userCode;

  const KlkjuLoginResult({
    required this.token,
    required this.secret,
    this.userName = '',
    this.userCode = '',
  });
}

/// 学期信息
class KlkjuSemester {
  /// 接口用的学期 id（如 "2"）
  final String id;

  /// 展示/缓存用的学期名（如 "2026-2027-1"）
  final String name;

  /// 第 1 周周一
  final DateTime startDate;

  /// 总周数
  final int totalWeeks;

  /// 今天是否落在这个学期区间内
  final bool isCurrent;

  const KlkjuSemester({
    required this.id,
    required this.name,
    required this.startDate,
    this.totalWeeks = 20,
    this.isCurrent = false,
  });

  /// 学期开始日期字符串 yyyy-MM-dd
  String get termStartDay =>
      '${startDate.year.toString().padLeft(4, '0')}-'
      '${startDate.month.toString().padLeft(2, '0')}-'
      '${startDate.day.toString().padLeft(2, '0')}';

  /// 兜底学期（接口 unavailable 时使用）：2026-2027 学年第一学期
  static KlkjuSemester fallback(DateTime now) {
    final start = DateTime(2026, 8, 31);
    final end = start.add(const Duration(days: 20 * 7 - 1));
    return KlkjuSemester(
      id: '2',
      name: '2026-2027-1',
      startDate: start,
      totalWeeks: 20,
      isCurrent: !now.isBefore(start) && !now.isAfter(end),
    );
  }
}

/// 教务接口返回的一节课（一条 occurrence：某个具体日期的某节课）
class KlkjuCourseRow {
  final String courseCode;
  final String courseName;
  final String date; // yyyy-MM-dd
  final int startUnit;
  final int endUnit;
  final String startTime;
  final String endTime;
  final String weeks; // 如 "4,5,6,7,8,9,10,11"
  final String weekstate; // 如 "4-11"
  final String teacher; // 多个用 / 连接
  final String classroom; // 多个用 / 连接
  final int lessonId;

  const KlkjuCourseRow({
    required this.courseCode,
    required this.courseName,
    required this.date,
    required this.startUnit,
    required this.endUnit,
    this.startTime = '',
    this.endTime = '',
    this.weeks = '',
    this.weekstate = '',
    this.teacher = '',
    this.classroom = '',
    this.lessonId = 0,
  });

  /// 上课周次集合（1 起）
  Set<int> get weekSet => weeks
      .split(',')
      .map((e) => int.tryParse(e.trim()))
      .whereType<int>()
      .toSet();

  factory KlkjuCourseRow.fromJson(Map<String, dynamic> json) {
    String joined(dynamic list, String field) {
      if (list is! List) return '';
      return list
          .map((e) => e is Map ? (e[field] ?? '').toString() : e.toString())
          .where((e) => e.isNotEmpty)
          .join('/');
    }

    return KlkjuCourseRow(
      courseCode: (json['course_code'] ?? '').toString(),
      courseName: (json['course_name'] ?? '').toString(),
      date: (json['date'] ?? '').toString(),
      startUnit: int.tryParse('${json['start_unit'] ?? 0}') ?? 0,
      endUnit: int.tryParse('${json['end_unit'] ?? 0}') ?? 0,
      startTime: (json['start_time'] ?? '').toString(),
      endTime: (json['end_time'] ?? '').toString(),
      weeks: (json['weeks'] ?? '').toString(),
      weekstate: (json['weekstate'] ?? '').toString(),
      teacher: joined(json['teachers'], 'name'),
      classroom: joined(json['rooms'], 'name'),
      lessonId: int.tryParse('${json['lesson_id'] ?? 0}') ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'course_code': courseCode,
    'course_name': courseName,
    'date': date,
    'start_unit': startUnit,
    'end_unit': endUnit,
    'start_time': startTime,
    'end_time': endTime,
    'weeks': weeks,
    'weekstate': weekstate,
    'teacher': teacher,
    'classroom': classroom,
    'lesson_id': lessonId,
  };
}

/// 一条成绩明细（接口 exam_grades，如「总评成绩 84」）
class KlkjuExamGrade {
  final String type;
  final String scoreText;
  final bool passed;

  const KlkjuExamGrade({
    required this.type,
    required this.scoreText,
    this.passed = true,
  });

  factory KlkjuExamGrade.fromJson(Map<String, dynamic> json) => KlkjuExamGrade(
    type: (json['type'] ?? '').toString(),
    scoreText: (json['score_text'] ?? '').toString(),
    passed: (json['passed'] ?? '').toString().toLowerCase() == 'true',
  );
}

/// 一门课的成绩（接口 semester_lessons[].lessons[]）
class KlkjuGradeLesson {
  final String code;
  final String courseCode;
  final String courseName;

  /// 学分（如 "2.0"）
  final String courseCredit;

  /// 绩点（如 "0.0"）
  final String courseGp;

  /// 总评成绩文本（如 "84"）
  final String scoreText;
  final bool passed;
  final List<KlkjuExamGrade> examGrades;

  const KlkjuGradeLesson({
    required this.code,
    required this.courseCode,
    required this.courseName,
    required this.courseCredit,
    required this.courseGp,
    required this.scoreText,
    this.passed = true,
    this.examGrades = const [],
  });

  double get credit => double.tryParse(courseCredit) ?? 0;
  double get gp => double.tryParse(courseGp) ?? 0;

  /// 数值成绩（非数值如「优秀」返回 null）
  double? get numericScore => double.tryParse(scoreText);

  factory KlkjuGradeLesson.fromJson(Map<String, dynamic> json) {
    final rawGrades = json['exam_grades'];
    return KlkjuGradeLesson(
      code: (json['code'] ?? '').toString(),
      courseCode: (json['course_code'] ?? '').toString(),
      courseName: (json['course_name'] ?? '').toString(),
      courseCredit: (json['course_credit'] ?? '0').toString(),
      courseGp: (json['course_gp'] ?? '0').toString(),
      scoreText: (json['score_text'] ?? '').toString(),
      passed: (json['passed'] ?? '').toString().toLowerCase() == 'true',
      examGrades: rawGrades is List
          ? rawGrades
                .whereType<Map>()
                .map(
                  (e) => KlkjuExamGrade.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
    );
  }
}

/// 一个学期的成绩（接口 semester_lessons[]）
class KlkjuGradeSemester {
  final String code;
  final String id;
  final List<KlkjuGradeLesson> lessons;
  final String semesterCredits;
  final String semesterGp;
  final String notice;

  const KlkjuGradeSemester({
    required this.code,
    required this.id,
    this.lessons = const [],
    this.semesterCredits = '0',
    this.semesterGp = '0',
    this.notice = '',
  });

  factory KlkjuGradeSemester.fromJson(Map<String, dynamic> json) {
    final rawLessons = json['lessons'];
    return KlkjuGradeSemester(
      code: (json['code'] ?? '').toString(),
      id: (json['id'] ?? '').toString(),
      lessons: rawLessons is List
          ? rawLessons
                .whereType<Map>()
                .map(
                  (e) =>
                      KlkjuGradeLesson.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      semesterCredits: (json['semester_credits'] ?? '0').toString(),
      semesterGp: (json['semester_gp'] ?? '0').toString(),
      notice: (json['notice'] ?? '').toString(),
    );
  }
}

/// 成绩接口整体返回（只取需要的字段）
class KlkjuGrades {
  final bool lookGrades;
  final List<KlkjuGradeSemester> semesterLessons;
  final String totalCredits;
  final String totalGp;

  const KlkjuGrades({
    this.lookGrades = true,
    this.semesterLessons = const [],
    this.totalCredits = '0',
    this.totalGp = '0',
  });

  factory KlkjuGrades.fromJson(dynamic raw) {
    if (raw is! Map) return const KlkjuGrades();
    final map = Map<String, dynamic>.from(raw);
    final rawSem = map['semester_lessons'];
    return KlkjuGrades(
      lookGrades: map['look_grades'] != false,
      semesterLessons: rawSem is List
          ? rawSem
                .whereType<Map>()
                .map(
                  (e) =>
                      KlkjuGradeSemester.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      totalCredits: (map['total_credits'] ?? '0').toString(),
      totalGp: (map['total_gp'] ?? '0').toString(),
    );
  }
}


/// 数值字段转 double（接口有的给数字有的给字符串）
double _toDouble(dynamic v) {
  if (v is num) return v.toDouble();
  if (v == null) return 0;
  return double.tryParse(v.toString()) ?? 0;
}

int _toInt(dynamic v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v == null) return 0;
  return int.tryParse(v.toString()) ?? 0;
}

/// 培养方案里的一门课程
class KlkjuPlanCourse {
  final String courseCode;
  final String courseName;
  final double credits;
  final int period;
  final bool compulsory;
  final String remark;

  const KlkjuPlanCourse({
    required this.courseCode,
    required this.courseName,
    required this.credits,
    this.period = 0,
    this.compulsory = true,
    this.remark = '',
  });

  factory KlkjuPlanCourse.fromJson(Map<String, dynamic> json) => KlkjuPlanCourse(
    courseCode: (json['course_code'] ?? '').toString(),
    courseName: (json['course_name'] ?? '').toString(),
    credits: _toDouble(json['credits']),
    period: _toInt(json['period']),
    compulsory: json['compulsory'] != false && json['compulsory'] != 'false',
    remark: (json['remark'] ?? '').toString(),
  );
}

/// 培养方案课程组（可嵌套多层）
class KlkjuPlanGroup {
  final String name;
  final String courseTypeName;
  final double credits;
  final String remark;
  final List<KlkjuPlanCourse> courses;
  final List<KlkjuPlanGroup> groups;

  const KlkjuPlanGroup({
    required this.name,
    required this.courseTypeName,
    required this.credits,
    this.remark = '',
    this.courses = const [],
    this.groups = const [],
  });

  /// 组内课程总数（含子组）
  int get totalCourseCount =>
      courses.length + groups.fold<int>(0, (sum, g) => sum + g.totalCourseCount);

  factory KlkjuPlanGroup.fromJson(Map<String, dynamic> json) {
    final rawCourses = json['plan_courses'];
    final rawGroups = json['plan_course_groups'];
    return KlkjuPlanGroup(
      name: (json['name'] ?? '').toString(),
      courseTypeName: (json['course_type_name'] ?? '').toString(),
      credits: _toDouble(json['credits']),
      remark: (json['remark'] ?? '').toString(),
      courses: rawCourses is List
          ? rawCourses
                .whereType<Map>()
                .map(
                  (e) => KlkjuPlanCourse.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
      groups: rawGroups is List
          ? rawGroups
                .whereType<Map>()
                .map(
                  (e) => KlkjuPlanGroup.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
    );
  }
}

/// 培养方案：`/student/course/plan/my-plan`
class KlkjuPlan {
  final String name;
  final String planType;
  final List<KlkjuPlanGroup> groups;

  const KlkjuPlan({
    required this.name,
    this.planType = '',
    this.groups = const [],
  });

  factory KlkjuPlan.fromJson(dynamic raw) {
    if (raw is! Map) return const KlkjuPlan(name: '');
    final map = Map<String, dynamic>.from(raw);
    final rawGroups = map['plan_course_groups'];
    return KlkjuPlan(
      name: (map['name'] ?? '').toString(),
      planType: (map['plan_type'] ?? '').toString(),
      groups: rawGroups is List
          ? rawGroups
                .whereType<Map>()
                .map(
                  (e) => KlkjuPlanGroup.fromJson(Map<String, dynamic>.from(e)),
                )
                .toList()
          : const [],
    );
  }
}

/// 计划完成情况里的单门课
class KlkjuCompletionCourse {
  final String courseCode;
  final String courseName;
  final double credits;
  final bool compulsory;
  final bool passed;
  final String score;
  final String remark;

  const KlkjuCompletionCourse({
    required this.courseCode,
    required this.courseName,
    required this.credits,
    this.compulsory = true,
    this.passed = false,
    this.score = '--',
    this.remark = '',
  });

  factory KlkjuCompletionCourse.fromJson(Map<String, dynamic> json) =>
      KlkjuCompletionCourse(
        courseCode: (json['course_code'] ?? '').toString(),
        courseName: (json['course_name'] ?? '').toString(),
        credits: _toDouble(json['credits']),
        compulsory: json['compulsory'] != false && json['compulsory'] != 'false',
        passed: json['passed'] == true || json['passed'] == 'true',
        score: (json['score'] ?? '--').toString(),
        remark: (json['remark'] ?? '').toString(),
      );
}

/// 计划完成情况的课程组（可嵌套）
class KlkjuCompletionGroup {
  final String groupName;
  final String courseTypeName;
  final double creditsRequired;
  final double creditsCompleted;
  final int numRequired;
  final int numCompleted;
  final bool passed;
  final String relationText;
  final List<KlkjuCompletionCourse> courses;
  final List<KlkjuCompletionGroup> groups;

  const KlkjuCompletionGroup({
    required this.groupName,
    this.courseTypeName = '',
    required this.creditsRequired,
    required this.creditsCompleted,
    this.numRequired = 0,
    this.numCompleted = 0,
    this.passed = false,
    this.relationText = '',
    this.courses = const [],
    this.groups = const [],
  });

  /// 完成进度（0~1，应修为 0 时按 0 计）
  double get progress => creditsRequired <= 0
      ? 0
      : (creditsCompleted / creditsRequired).clamp(0.0, 1.0);

  factory KlkjuCompletionGroup.fromJson(Map<String, dynamic> json) {
    final rawCourses = json['plan_course_audit_results'];
    final rawGroups = json['plan_course_group_audit_results'];
    return KlkjuCompletionGroup(
      groupName:
          (json['group_name'] ?? json['course_type_name'] ?? '').toString(),
      courseTypeName: (json['course_type_name'] ?? '').toString(),
      creditsRequired: _toDouble(json['credits_required']),
      creditsCompleted: _toDouble(json['credits_completed']),
      numRequired: _toInt(json['num_required']),
      numCompleted: _toInt(json['num_completed']),
      passed: json['passed'] == true || json['passed'] == 'true',
      relationText: (json['relation_text'] ?? '').toString(),
      courses: rawCourses is List
          ? rawCourses
                .whereType<Map>()
                .map(
                  (e) => KlkjuCompletionCourse.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : const [],
      groups: rawGroups is List
          ? rawGroups
                .whereType<Map>()
                .map(
                  (e) => KlkjuCompletionGroup.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : const [],
    );
  }
}

/// 计划完成情况概要（`plan_completion_base_info`）
class KlkjuCompletionBaseInfo {
  final String name;
  final String code;
  final String grade;
  final String major;
  final String majorDepart;
  final String stdType;
  final double completedCredits;
  final double requiredCredits;
  final double gpa;
  final String auditResult;
  final String auditDateTime;

  const KlkjuCompletionBaseInfo({
    this.name = '',
    this.code = '',
    this.grade = '',
    this.major = '',
    this.majorDepart = '',
    this.stdType = '',
    this.completedCredits = 0,
    this.requiredCredits = 0,
    this.gpa = 0,
    this.auditResult = '',
    this.auditDateTime = '',
  });

  double get progress => requiredCredits <= 0
      ? 0
      : (completedCredits / requiredCredits).clamp(0.0, 1.0);

  factory KlkjuCompletionBaseInfo.fromJson(Map<String, dynamic> json) =>
      KlkjuCompletionBaseInfo(
        name: (json['name'] ?? '').toString(),
        code: (json['code'] ?? '').toString(),
        grade: (json['grade'] ?? '').toString(),
        major: (json['major'] ?? '').toString(),
        majorDepart: (json['major_depart'] ?? '').toString(),
        stdType: (json['std_type'] ?? '').toString(),
        completedCredits: _toDouble(json['completed_credits']),
        requiredCredits: _toDouble(json['required_credits']),
        gpa: _toDouble(json['gpa']),
        auditResult: (json['audit_result'] ?? '').toString(),
        auditDateTime: (json['audit_date_time'] ?? '').toString(),
      );
}

/// 计划完成情况整体：`/student/course/plan/completion/my-plan-completion`
class KlkjuPlanCompletion {
  final KlkjuCompletionBaseInfo? baseInfo;
  final List<KlkjuCompletionGroup> groups;

  const KlkjuPlanCompletion({this.baseInfo, this.groups = const []});

  factory KlkjuPlanCompletion.fromJson(dynamic raw) {
    if (raw is! Map) return const KlkjuPlanCompletion();
    final map = Map<String, dynamic>.from(raw);
    final base = map['plan_completion_base_info'];
    final rawGroups = map['plan_course_group_audit_results'];
    return KlkjuPlanCompletion(
      baseInfo: base is Map
          ? KlkjuCompletionBaseInfo.fromJson(Map<String, dynamic>.from(base))
          : null,
      groups: rawGroups is List
          ? rawGroups
                .whereType<Map>()
                .map(
                  (e) => KlkjuCompletionGroup.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : const [],
    );
  }
}
