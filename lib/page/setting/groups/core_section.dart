// Copyright 2026 Traintime PDA Authours, originally by BenderBlog Rodriguez.
// SPDX-License-Identifier: MPL-2.0

import 'dart:io';

import 'package:ming_cute_icons/ming_cute_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:restart_app/restart_app.dart';
import 'package:sn_progress_dialog/progress_dialog.dart';
import 'package:talker_flutter/talker_flutter.dart';
import 'package:watermeter/controller/classtable_controller.dart';
import 'package:watermeter/controller/theme_controller.dart';
import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/public_widget/context_extension.dart';
import 'package:watermeter/page/public_widget/setting/setting_section_scaffold.dart';
import 'package:watermeter/page/public_widget/setting/setting_segmented_list.dart';
import 'package:watermeter/page/public_widget/toast.dart';
import 'package:watermeter/page/setting/backup_page.dart';
import 'package:watermeter/repository/custom_class_service.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/network_client.dart';
import 'package:watermeter/repository/preference.dart' as preference;
import 'package:watermeter/repository/widget_state_sync.dart';

class CoreSection extends StatelessWidget {
  const CoreSection({super.key});

  void _restartApp(BuildContext context, {String? title}) {
    if (Platform.isIOS) {
      Restart.restartApp(
        mode: RestartMode.notificationFallback,
        notificationTitle: title ?? context.t.restartApp.titleLoggedOut,
        notificationBody: context.t.restartApp.content,
      );
    } else {
      Restart.restartApp();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SectionSettingScaffold(
      items: SettingSegmentedList(
        items: [
          ListTile(
            leading: const Icon(MingCuteIcons.mgc_document_line),
            title: Text(context.t.setting.checkLogger),
            trailing: const Icon(Icons.navigate_next),
            onTap: () => context.push(TalkerScreen(talker: log)),
          ),
          ListTile(
            leading: const Icon(Icons.backup_outlined),
            title: Text(context.t.setting.backup.title),
            trailing: const Icon(Icons.navigate_next),
            onTap: () => context.push(const BackupPage()),
          ),
          ListTile(
            leading: const Icon(MingCuteIcons.mgc_broom_line),
            title: Text(context.t.setting.clearAndRestart),
            trailing: const Icon(Icons.navigate_next),
            onTap: () => showDialog<String>(
              context: context,
              barrierDismissible: false,
              builder: (BuildContext context) => AlertDialog(
                title: Text(context.t.setting.clearAndRestartDialog.title),
                content: Text(context.t.setting.clearAndRestartDialog.content),
                actions: [
                  TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.t.common.cancel),
                  ),
                  TextButton(
                    onPressed: () async {
                      ProgressDialog pd = ProgressDialog(context: context);
                      pd.show(
                        msg: context.t.setting.clearAndRestartDialog.cleaning,
                      );

                      // 清掉课表缓存，重启后重新拉取
                      ClassTableController.i.session.deleteCache();

                      if (context.mounted) {
                        showToast(
                          context: context,
                          msg: context.t.setting.clearAndRestartDialog.clear,
                        );
                        _restartApp(
                          context,
                          title: context.t.restartApp.titleCacheCleared,
                        );
                      }
                    },
                    child: Text(context.t.common.confirm),
                  ),
                ],
              ),
            ),
          ),
          ListTile(
            leading: const Icon(MingCuteIcons.mgc_exit_door_line),
            title: Text(context.t.setting.logout),
            trailing: const Icon(Icons.navigate_next),
            onTap: () => showDialog<String>(
              context: context,
              barrierDismissible: false,
              builder: (BuildContext context) => AlertDialog(
                title: Text(context.t.setting.logoutDialog.title),
                content: Text(context.t.setting.logoutDialog.content),
                actions: [
                  TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.t.common.cancel),
                  ),
                  TextButton(
                    onPressed: () async {
                      ProgressDialog pd = ProgressDialog(context: context);
                      pd.show(msg: context.t.setting.logoutDialog.loggingOut);

                      // 清掉课表缓存与自定义课程
                      ClassTableController.i.session.deleteCache();
                      for (var value in [
                        CustomClassRepository.fileName,
                        ClassTableController.decorationName,
                      ]) {
                        var file = File("${supportPath.path}/$value");
                        if (file.existsSync()) {
                          file.deleteSync();
                        }
                      }

                      // 清空登录信息与设置
                      await preference.prefrenceClear();

                      // 主题回到默认
                      ThemeController.i.updateTheme();

                      // 同步组件登录态
                      await syncWidgetLoginState(false);
                      await clearWidgetFiles();

                      if (context.mounted) {
                        pd.close();
                        _restartApp(context);
                      }
                    },
                    child: Text(context.t.common.confirm),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
