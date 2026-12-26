// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 培养方案页（昆仑）：/student/course/plan/my-plan
// 展示专业培养方案名称与按课程类别分组的课程清单（学分、学时、必修/选修）。

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/public_widget/public_widget.dart';
import 'package:watermeter/repository/klkju/klkju_models.dart';
import 'package:watermeter/repository/klkju/klkju_session.dart';
import 'package:watermeter/repository/logger.dart';

/// 课程行（培养方案与完成情况共用样式）
class PlanCourseTile extends StatelessWidget {
  final KlkjuPlanCourse course;

  const PlanCourseTile({super.key, required this.course});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
                    if (course.period > 0) '${course.period} 学时',
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${fmtPlanCredits(course.credits)} 学分',
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

String fmtPlanCredits(double credits) {
  if (credits == credits.roundToDouble()) return credits.toStringAsFixed(0);
  return credits.toStringAsFixed(1);
}

class PlanPage extends StatefulWidget {
  const PlanPage({super.key});

  @override
  State<PlanPage> createState() => _PlanPageState();
}

class _PlanPageState extends State<PlanPage> {
  final KlkjuSession _session = KlkjuSession();
  bool _loading = true;
  Object? _error;
  StackTrace? _stackTrace;
  KlkjuPlan? _plan;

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
      final plan = await _session.fetchPlan();
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _loading = false;
      });
    } catch (e, s) {
      log.handle(e, s, '[PlanPage][_load]');
      if (!mounted) return;
      setState(() {
        _error = e;
        _stackTrace = s;
        _loading = false;
      });
    }
  }

  Widget _buildCourseSection(
    BuildContext context,
    String title,
    double credits,
    List<KlkjuPlanCourse> courses,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${fmtPlanCredits(credits)} 学分 · ${courses.length} 门',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (courses.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Text(
              '暂未配置课程',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          for (final course in courses) PlanCourseTile(course: course),
        const Divider(height: 16),
      ],
    );
  }

  Widget _buildGroup(BuildContext context, KlkjuPlanGroup group) {
    final theme = Theme.of(context);
    final children = <Widget>[];
    if (group.groups.isNotEmpty) {
      for (final sub in group.groups) {
        children.addAll([
          _buildCourseSection(
            context,
            '${sub.name}（${fmtPlanCredits(sub.credits)} 学分）',
            sub.credits,
            sub.courses,
          ),
          if (sub.groups.isNotEmpty)
            for (final leaf in sub.groups)
              _buildCourseSection(
                context,
                '${leaf.name}（${fmtPlanCredits(leaf.credits)} 学分）',
                leaf.credits,
                leaf.courses,
              ),
        ]);
      }
    }
    if (group.courses.isNotEmpty) {
      children.add(
        _buildCourseSection(
          context,
          group.name,
          group.credits,
          group.courses,
        ),
      );
    }
    if (children.isEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Text(
            group.remark.isEmpty ? '暂未配置课程' : group.remark,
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
        title: Text(group.name),
        subtitle: Text('${group.totalCourseCount} 门课程'),
        trailing: Text(
          '${fmtPlanCredits(group.credits)} 学分',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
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
        title: const Text('培养方案'),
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
    final plan = _plan;
    if (plan == null || plan.groups.isEmpty) {
      return const Center(child: Text('暂无培养方案数据'));
    }
    final theme = Theme.of(context);
    return ListView(
      padding: EdgeInsets.only(
        top: 8,
        bottom: 24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            plan.name.isEmpty ? '培养方案' : plan.name,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        for (final group in plan.groups) _buildGroup(context, group),
      ],
    );
  }
}
