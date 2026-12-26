// Copyright 2023-2025 BenderBlog Rodriguez and contributors
// Copyright 2025 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 昆仑版成绩查询页：交互照搬旧版 XDYou 的成绩页
// （搜索框、学期筛选、点课程多选后底部统计 GPA/均分/学分、点卡片看成绩明细）。
// 数据源换成昆仑教务 /student/exam/grade/get-grades（按学期逐个拉取）。

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:styled_widget/styled_widget.dart';

import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/public_widget/context_extension.dart';
import 'package:watermeter/page/public_widget/empty_list_view.dart';
import 'package:watermeter/page/public_widget/public_widget.dart';
import 'package:watermeter/page/public_widget/re_x_card.dart';
import 'package:watermeter/page/public_widget/safe_scroll_padding.dart';
import 'package:watermeter/page/score/score_statics.dart';
import 'package:watermeter/repository/klkju/klkju_models.dart';
import 'package:watermeter/repository/klkju/klkju_session.dart';
import 'package:watermeter/repository/logger.dart';

/// 一条展示用的成绩记录：课程 + 所属学期 + 是否勾选计入统计。
class _ScoreRecord {
  final String semesterCode;
  final KlkjuGradeLesson lesson;
  bool selected;

  _ScoreRecord({
    required this.semesterCode,
    required this.lesson,
    required this.selected,
  });
}

class ScorePage extends StatefulWidget {
  const ScorePage({super.key});

  @override
  State<ScorePage> createState() => _ScorePageState();
}

class _ScorePageState extends State<ScorePage> {
  final KlkjuSession _session = KlkjuSession();
  final TextEditingController _searchText = TextEditingController();

  bool _loading = true;
  Object? _error;
  StackTrace? _stackTrace;
  List<_ScoreRecord> _records = [];

  /// 空 = 所有学期。
  String _chosenSemester = '';
  String _search = '';
  bool _selectMode = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _searchText.dispose();
    super.dispose();
  }

  bool _defaultSelected(KlkjuGradeLesson lesson) {
    for (final ignored in courseIgnore) {
      if (lesson.courseName.contains(ignored)) return false;
    }
    return true;
  }

  Future<void> _load() async {
    setState(() {
      if (_records.isEmpty) _loading = true;
      _error = null;
      _stackTrace = null;
    });
    try {
      final semesters = await _session.fetchSemesters();
      // 逐个学期拉成绩（当前只有 2026-2027-1 / 2026-2027-2 两个学期）；
      // 某个学期拉失败不影响其他学期展示。
      final results = await Future.wait(
        semesters.map((semester) async {
          try {
            return await _session.fetchGrades(semester);
          } catch (e, s) {
            if (e is KlkjuAuthException) rethrow;
            log.handle(e, s, '[ScorePage][_load] semester=${semester.name}');
            return null;
          }
        }),
      );

      final records = <_ScoreRecord>[];
      // 接口可能忽略 semester_id 返回全部学期，按「学期+课程」去重兜底
      final seen = <String>{};
      for (final grades in results) {
        if (grades == null) continue;
        for (final sem in grades.semesterLessons) {
          for (final lesson in sem.lessons) {
            final key = '${sem.code}|${lesson.code}|${lesson.courseCode}';
            if (!seen.add(key)) continue;
            records.add(
              _ScoreRecord(
                semesterCode: sem.code,
                lesson: lesson,
                selected: _defaultSelected(lesson),
              ),
            );
          }
        }
      }
      if (!mounted) return;
      setState(() {
        _records = records;
        _loading = false;
        // 若当前选中的学期在新数据里不存在了，回退到所有学期
        if (_chosenSemester.isNotEmpty &&
            !records.any((r) => r.semesterCode == _chosenSemester)) {
          _chosenSemester = '';
        }
        _selectMode = false;
      });
    } catch (e, s) {
      log.handle(e, s, '[ScorePage][_load]');
      if (!mounted) return;
      setState(() {
        _error = e;
        _stackTrace = s;
        _loading = false;
      });
    }
  }

  // ---------------- 筛选 ----------------

  List<String> get _semesterSet => {
    for (final r in _records) r.semesterCode,
  }.toList();

  List<_ScoreRecord> get _toShow {
    return _records.where((r) {
      if (_chosenSemester.isNotEmpty && r.semesterCode != _chosenSemester) {
        return false;
      }
      if (_search.isNotEmpty &&
          !r.lesson.courseName.toLowerCase().contains(_search.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();
  }

  // ---------------- 统计计算（照搬旧版口径） ----------------

  bool _evalCount(_ScoreRecord r) =>
      !(r.lesson.courseName.contains('国家英语四级') ||
          r.lesson.courseName.contains('国家英语六级'));

  double _evalCredit(bool isAll) {
    double total = 0;
    for (final r in _records) {
      if ((isAll || r.selected) && _evalCount(r)) {
        total += r.lesson.credit;
      }
    }
    return total;
  }

  /// [isGPA] true 算绩点，false 算数值均分（非数值成绩不参与均分）。
  double _evalAvg(bool isAll, {bool isGPA = false}) {
    double totalScore = 0;
    double totalCredit = 0;
    for (final r in _records) {
      if (!(isAll || r.selected) || !_evalCount(r)) continue;
      final value = isGPA ? r.lesson.gp : r.lesson.numericScore;
      if (value == null || r.lesson.credit <= 0) continue;
      totalScore += value * r.lesson.credit;
      totalCredit += r.lesson.credit;
    }
    return totalCredit != 0 ? totalScore / totalCredit : 0;
  }

  String get _unPassed => _records
      .where((r) => !r.lesson.passed)
      .map((r) => r.lesson.courseName)
      .join(',');

  String _bottomInfo(BuildContext context) => context.t.score.summary(
    chosen: _records.where((r) => r.selected).length.toString(),
    credit: _evalCredit(false).toStringAsFixed(2),
    avg: _evalAvg(false).toStringAsFixed(2),
    gpa: _evalAvg(false, isGPA: true).toStringAsFixed(2),
  );

  // ---------------- 交互 ----------------

  Future<void> _chooseSemester() async {
    final list = [context.t.score.allSemester, ..._semesterSet];
    final index = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.t.common.chooseSemester),
        children: List.generate(
          list.length,
          (i) => SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(i),
            child: ListTile(title: Text(list[i])),
          ),
        ),
      ),
    );
    if (index == null) return;
    setState(() {
      _chosenSemester = index == 0 ? '' : list[index];
    });
  }

  void _setChoice(ChoiceState state) {
    for (final r in _toShow) {
      switch (state) {
        case ChoiceState.all:
          r.selected = true;
        case ChoiceState.none:
          r.selected = false;
        case ChoiceState.original:
          r.selected = _defaultSelected(r.lesson);
      }
    }
    setState(() {});
  }

  void _pushSumDialog() {
    context.pushDialog(
      AlertDialog(
        title: Text(context.t.score.scoreChoice.sumDialogTitle),
        content: Text(
          context.t.score.scoreChoice.sumDialogContent(
            gpa_all: _evalAvg(true, isGPA: true).toStringAsFixed(3),
            avg_all: _evalAvg(true).toStringAsFixed(2),
            credit_all: _evalCredit(true).toStringAsFixed(2),
            unpassed: _unPassed.isEmpty
                ? context.t.score.allPassed
                : _unPassed,
            not_core_type: context.t.score.none,
          ),
        ),
      ),
    );
  }

  void _showDetail(_ScoreRecord record) {
    final lesson = record.lesson;
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: ReXCard(
            title: Text(lesson.courseName),
            remaining: [ReXCardRemaining(record.semesterCode)],
            bottomRow: [
              [
                Text(
                  "${context.t.score.scoreComposeCard.credit}: ${lesson.courseCredit}",
                ).expanded(flex: 2),
                Text(
                  "${context.t.score.scoreComposeCard.gpa}: ${lesson.courseGp}",
                ).expanded(flex: 3),
                Text(
                  "${context.t.score.scoreComposeCard.score}: ${lesson.scoreText}",
                ).expanded(flex: 3),
              ].toRow(mainAxisAlignment: MainAxisAlignment.spaceBetween),
              const SizedBox(height: 12),
              if (lesson.examGrades.isEmpty)
                Text(context.t.score.scoreComposeCard.noDetail).center()
              else
                Table(
                  children: [
                    for (final g in lesson.examGrades)
                      TableRow(
                        children: [
                          TableCell(child: Text(g.type)),
                          TableCell(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text(g.scoreText),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
            ].toColumn(crossAxisAlignment: CrossAxisAlignment.center),
          ),
        ),
      ),
    );
  }

  // ---------------- 构建 ----------------

  Widget _buildCard(BuildContext context, _ScoreRecord record) {
    final lesson = record.lesson;
    final opacity = _selectMode && !record.selected ? 0.38 : 1.0;
    return GestureDetector(
      onTap: () {
        if (_selectMode) {
          setState(() => record.selected = !record.selected);
        } else {
          _showDetail(record);
        }
      },
      child: ReXCard(
        opacity: opacity,
        title: Text.rich(
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          TextSpan(
            children: [
              if (!lesson.passed)
                TextSpan(text: context.t.score.scoreInfoCard.failed),
              TextSpan(text: lesson.courseName),
            ],
          ),
        ),
        remaining: [ReXCardRemaining(record.semesterCode)],
        bottomRow: DefaultTextStyle(
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          child: [
            Text(
              context.t.score.scoreInfoCard.credit(credit: lesson.courseCredit),
            ).expanded(flex: 2),
            Text(
              context.t.score.scoreInfoCard.gpa(gpa: lesson.courseGp),
            ).expanded(flex: 3),
            Text(
              context.t.score.scoreInfoCard.score(score: lesson.scoreText),
            ).expanded(flex: 3),
          ].toRow(),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _records.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _records.isEmpty) {
      return ReloadWidget(
        errorStatus: _error,
        stackTrace: _stackTrace,
        function: () => unawaited(_load()),
      );
    }
    final toShow = _toShow;
    return Column(
      children: [
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Wrap(
              alignment: WrapAlignment.start,
              children: [
                TextField(
                  style: const TextStyle(fontSize: 14),
                  controller: _searchText,
                  autofocus: false,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: context.t.score.scorePage.searchHint,
                  ),
                  onChanged: (value) => setState(() => _search = value),
                  onSubmitted: (value) => setState(() => _search = value),
                ).padding(bottom: 8),
                FilledButton(
                  onPressed: _chooseSemester,
                  child: Text(
                    context.t.score.chosenSemester(
                      chosen: _chosenSemester.isEmpty
                          ? context.t.score.allSemester
                          : _chosenSemester,
                    ),
                  ),
                ).padding(right: 8),
              ],
            )
            .padding(horizontal: 14, top: 8, bottom: 6)
            .constrained(maxWidth: 480),
        if (toShow.isEmpty)
          EmptyListView(
            type: EmptyListViewType.reading,
            text: context.t.score.scorePage.noRecord,
          ).expanded()
        else
          LayoutBuilder(
            builder: (context, constraints) {
              final count = (constraints.maxWidth ~/ cardWidth).clamp(1, 1000);
              final width =
                  (constraints.maxWidth - 4.0 * (count - 1) - 20) / count;
              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                ).withSafeBottom(context),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final record in toShow)
                      SizedBox(
                        width: width,
                        child: _buildCard(context, record),
                      ),
                  ],
                ),
              );
            },
          ).expanded(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t.score.scorePage.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.replay_outlined),
            tooltip: context.t.common.clickToRefresh,
            onPressed: _loading ? null : () => unawaited(_load()),
          ),
        ],
      ),
      body: _buildBody(context),
      floatingActionButton: FloatingActionButton(
        onPressed: () => setState(() => _selectMode = !_selectMode),
        child: const Icon(Icons.calculate),
      ),
      bottomNavigationBar: _selectMode
          ? BottomAppBar(
              height: 136,
              elevation: 5.0,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FilledButton(
                        onPressed: () => _setChoice(ChoiceState.all),
                        child: Text(context.t.score.scorePage.selectAll),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: () => _setChoice(ChoiceState.none),
                        child: Text(context.t.score.scorePage.selectNothing),
                      ),
                      const SizedBox(width: 12),
                      FilledButton(
                        onPressed: () => _setChoice(ChoiceState.original),
                        child: Text(context.t.score.scorePage.resetSelect),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text(
                          _bottomInfo(context),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        onPressed: _pushSumDialog,
                        icon: const Icon(Icons.info),
                      ),
                    ],
                  ),
                ],
              ),
            )
          : null,
    );
  }
}
