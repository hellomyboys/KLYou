// Copyright 2023-2025 BenderBlog Rodriguez and contributors
// Copyright 2025 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 主界面壳：底部两个 tab（校园信息查询 / 设置），启动时刷新学期、课表与各扩展排程。
// 课表不再占 tab，而是「校园信息查询」主页上的课表卡点进去的二级页面。

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/controller/classtable_controller.dart';
import 'package:watermeter/controller/semester_controller.dart';
import 'package:watermeter/page/homepage/homepage.dart';
import 'package:watermeter/page/login/login_window.dart';
import 'package:watermeter/page/public_widget/toast.dart';
import 'package:watermeter/page/setting/setting.dart';
import 'package:watermeter/repository/class_dnd_service.dart';
import 'package:watermeter/repository/classtable_widget_refresh.dart';
import 'package:watermeter/repository/klkju/klkju_session.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/notification/course_reminder_service.dart';
import 'package:watermeter/repository/notification/next_class_notification_service.dart';
import 'package:watermeter/repository/system_calendar_sync_service.dart';
import 'package:watermeter/repository/widget_state_sync.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _selectedIndex = 0;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_refreshAll()));
  }

  /// 启动/刷新：学期 → 课表 → 日历同步 → 扩展排程。
  Future<void> _refreshAll() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      log.info('[HomePage][_refreshAll] 开始刷新');
      await SemesterController.i.refreshSemesterInfo();
      await ClassTableController.i.reloadClassTable();
      await maybeAutoSyncSystemCalendar();

      if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS) {
        final reminderService = CourseReminderService();
        await reminderService.initialize();
        unawaited(reminderService.validateAndUpdateNotifications());
        unawaited(NextClassNotificationService().refresh());
        unawaited(ClassDndService.refresh());
        unawaited(ClasstableWidgetRefreshService.scheduleRefresh());
      }
      await syncWidgetLoginState(true);
    } catch (e, s) {
      log.handle(e, s, '[HomePage][_refreshAll]');
    } finally {
      _refreshing = false;
    }
    if (mounted) _handleAuthError();
  }

  void _handleAuthError() {
    final error = ClassTableController.i.schoolClassTableStateSignal.value.error;
    if (error is KlkjuAuthException) {
      log.warning('[HomePage] 登录态失效，回到登录页');
      showToast(context: context, msg: '登录已失效，请重新登录');
      unawaited(KlkjuSession().logout());
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const LoginWindow()),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: const [MainPage(), SettingWindow()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.school_outlined),
            selectedIcon: Icon(Icons.school),
            label: '校园信息查询',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '设置',
          ),
        ],
      ),
    );
  }
}
