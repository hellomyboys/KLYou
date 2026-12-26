// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 计划完成情况页（昆仑）：
// /student/course/plan/completion/my-plan-completion
// 顶部概要（已修/应修学分、GPA、审核结果），下面按课程类别列出各组完成进度与课程。

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/plan/plan_page.dart' show fmtPlanCredits;
import 'package:watermeter/page/public_widget/public_widget.dart';
import 'package:watermeter/repository/klkju/klkju_models.dart';
import 'package:watermeter/repository/klkju/klkju_session.dart';
import 'package:watermeter/repository/logger.dart';

class CompletionPage extends StatefulWidget {
  const CompletionPage({super.key});

  @override
  State<CompletionPage> createState() => _CompletionPageState();
}

class _CompletionPageState extends State<CompletionPage> {
  final KlkjuSession _session = KlkjuSession();
  bool _loading = true;
  Object? _error;
  StackTrace? _stackTrace;
  KlkjuPlanCompletion? _completion;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _stackTrace = null;
    });
    try {
      final data = await _session.fetchPlanCompletion();
      if (!mounted) return;
      setState(() {
        _completion = data;
        _loading = false;
      });
    } catch (e, s) {
      log.handle(e, s, '[CompletionPage][_load]');
      if (!mounted) return;
      setState(() {
        _error = e;
        _stackTrace = s;
        _loading = false;
      });
    }
  }

  Widget _buildSummary(BuildContext context, KlkjuCompletionBaseInfo info) {
    final theme = Theme.of(context);
    final passed = info.auditResult.isEmpty || !info.auditResult.contains('未通过');
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Text(
                    '已完成学分',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Text(
                  '${fmtPlanCredits(info.completedCredits)} / '
                  '${fmtPlanCredits(info.requiredCredits)} 学分',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: info.progress,
                minHeight: 8,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '完成 ${(info.progress * 100).toStringAsFixed(1)}%',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                if (info.major.isNotEmpty)
                  Text('专业：${info.major}', style: theme.textTheme.bodyMedium),
                if (info.grade.isNotEmpty)
                  Text('年级：${info.grade}级', style: theme.textTheme.bodyMedium),
                if (info.stdType.isNotEmpty)
                  Text('层次：${info.stdType}', style: theme.textTheme.bodyMedium),
                Text(
                  'GPA：${info.gpa == info.gpa.roundToDouble() ? info.gpa.toStringAsFixed(0) : info.gpa.toStringAsFixed(2)}',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
            if (info.majorDepart.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '学院：${info.majorDepart}',
                style: theme.textTheme.bodyMedium,
              ),
            ],
            if (info.auditResult.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    passed ? Icons.check_circle : Icons.info_outline,
                    size: 18,
                    color: passed ? Colors.green : Colors.orange,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '审核结果：${info.auditResult}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: passed ? Colors.green : Colors.orange,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (info.auditDateTime.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                '数据时间：${info.auditDateTime}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProgressRow(
    BuildContext context, {
    required double done,
    required double required,
    required int numDone,
    required int numRequired,
    required double progress,
    bool passed = false,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${fmtPlanCredits(done)} / ${fmtPlanCredits(required)} 学分'
                '${numRequired > 0 ? ' · $numDone/$numRequired 门' : ''}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            if (passed)
              Icon(Icons.check_circle, size: 16, color: Colors.green),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(value: progress, minHeight: 5),
        ),
      ],
    );
  }

  Widget _buildCourseTile(
    BuildContext context,
    KlkjuCompletionCourse course,
  ) {
    final theme = Theme.of(context);
    final score = course.score.isEmpty ? '--' : course.score;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, right: 8),
            child: Icon(
              course.passed ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 16,
              color: course.passed
                  ? Colors.green
                  : theme.colorScheme.outline,
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(course.courseName, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 2),
                Text(
                  [
                    if (course.courseCode.isNotEmpty) course.courseCode,
                    course.compulsory ? '必修' : '选修',
                    if (course.remark.isNotEmpty) course.remark,
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${fmtPlanCredits(course.credits)} 学分',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (score != '--')
                Text(
                  '成绩 $score',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGroup(BuildContext context, KlkjuCompletionGroup group) {
    final theme = Theme.of(context);
    final children = <Widget>[];
    if (group.groups.isNotEmpty) {
      for (final sub in group.groups) {
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sub.groupName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                _buildProgressRow(
                  context,
                  done: sub.creditsCompleted,
                  required: sub.creditsRequired,
                  numDone: sub.numCompleted,
                  numRequired: sub.numRequired,
                  progress: sub.progress,
                  passed: sub.passed,
                ),
              ],
            ),
          ),
        );
        for (final course in sub.courses) {
          children.add(_buildCourseTile(context, course));
        }
        for (final leaf in sub.groups) {
          children.add(
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
              child: Text(
                '${leaf.groupName}（${fmtPlanCredits(leaf.creditsCompleted)}/'
                '${fmtPlanCredits(leaf.creditsRequired)} 学分）',
                style: theme.textTheme.bodySmall,
              ),
            ),
          );
          for (final course in leaf.courses) {
            children.add(_buildCourseTile(context, course));
          }
        }
        children.add(const Divider(height: 20));
      }
    }
    for (final course in group.courses) {
      children.add(_buildCourseTile(context, course));
    }
    if (group.groups.isEmpty &&
        group.courses.isEmpty &&
        group.creditsRequired <= 0) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Text(
            '暂无课程要求',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: Text(group.groupName),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: _buildProgressRow(
            context,
            done: group.creditsCompleted,
            required: group.creditsRequired,
            numDone: group.numCompleted,
            numRequired: group.numRequired,
            progress: group.progress,
            passed: group.passed,
          ),
        ),
        children: children,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('计划完成情况'),
        actions: [
          IconButton(
            icon: const Icon(Icons.replay_outlined),
            tooltip: '刷新',
            onPressed: _loading ? null : () => unawaited(_load()),
          ),
        ],
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ReloadWidget(
        errorStatus: _error,
        stackTrace: _stackTrace,
        function: () => unawaited(_load()),
      );
    }
    final completion = _completion;
    if (completion == null ||
        (completion.groups.isEmpty && completion.baseInfo == null)) {
      return const Center(child: Text('暂无计划完成情况数据'));
    }
    return ListView(
      padding: EdgeInsets.only(
        top: 4,
        bottom: 24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (completion.baseInfo != null)
          _buildSummary(context, completion.baseInfo!),
        for (final group in completion.groups) _buildGroup(context, group),
      ],
    );
  }
}
