// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 昆仑版主页小格子：学期列表。
// 点进去是学期列表页（可看起止日期、切换当前学期），与设置里「修改学期」共用同一页。

import 'package:material_ui/material_ui.dart';
import 'package:ming_cute_icons/ming_cute_icons.dart';
import 'package:watermeter/controller/classtable_controller.dart';
import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/homepage/small_function_card.dart';
import 'package:watermeter/page/public_widget/context_extension.dart';
import 'package:watermeter/page/public_widget/toast.dart';
import 'package:watermeter/page/setting/semester_settings_page.dart';
import 'package:watermeter/repository/system_calendar_sync_service.dart';

class SemesterCard extends StatelessWidget {
  const SemesterCard({super.key});

  Future<void> _openSemesterList(BuildContext context) async {
    final changed = await context.push<bool>(const SemesterSettingsPage());
    if (changed != true || !context.mounted) return;

    showToast(context: context, msg: context.t.setting.semesterUpdateData);
    // 等控制器把新学期课表加载完，再同步系统日历
    final stopwatch = Stopwatch()..start();
    while (ClassTableController.i.schoolClassTableStateSignal.value.isLoading &&
        stopwatch.elapsed < const Duration(seconds: 30)) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await maybeAutoSyncSystemCalendar();
  }

  @override
  Widget build(BuildContext context) {
    return SmallFunctionCard(
      onPressed: () => _openSemesterList(context),
      icon: MingCuteIcons.mgc_calendar_month_line,
      name: '学期列表',
    );
  }
}
