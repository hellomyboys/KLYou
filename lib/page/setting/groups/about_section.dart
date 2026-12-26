// Copyright 2026 Traintime PDA Authours, originally by BenderBlog Rodriguez.
// SPDX-License-Identifier: MPL-2.0

import 'package:ming_cute_icons/ming_cute_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/public_widget/context_extension.dart';
import 'package:watermeter/page/public_widget/setting/setting_section_scaffold.dart';
import 'package:watermeter/page/public_widget/setting/setting_segmented_list.dart';
import 'package:watermeter/controller/update_notice_controller.dart';
import 'package:watermeter/page/public_widget/toast.dart';
import 'package:watermeter/page/setting/dialogs/update_dialog.dart';
import 'package:watermeter/repository/preference.dart' as preference;
import 'package:watermeter/routing/routes.dart';

class AboutSection extends StatelessWidget {
  const AboutSection({super.key});

  @override
  Widget build(BuildContext context) {
    return SectionSettingScaffold(
      items: SettingSegmentedList(
        items: [
          ListTile(
            leading: const Icon(MingCuteIcons.mgc_information_line),
            title: Text(context.t.setting.aboutThisProgram),
            subtitle: Text(
              context.t.setting.version(
                version:
                    "${preference.packageInfo.version}+"
                    "${preference.packageInfo.buildNumber}",
              ),
            ),
            trailing: const Icon(Icons.navigate_next),
            onTap: () => context.pushNamed(Routes.about),
          ),
          ListTile(
            leading: const Icon(MingCuteIcons.mgc_download_line),
            title: const Text('检查软件更新'),
            subtitle: ValueListenableBuilder<UpdateNoticeState>(
              valueListenable: UpdateNoticeController.i.state,
              builder: (context, state, _) {
                return Text('最新版本: ${state.info?.code ?? '等待获取'}');
              },
            ),
            trailing: const Icon(Icons.navigate_next),
            onTap: () => _checkUpdate(context),
          ),
        ],
      ),
    );
  }

  /// 照搬旧版 XDYou 设置页的检查更新：提示 → 拉取 → 按结果弹提示/说明框
  Future<void> _checkUpdate(BuildContext context) async {
    showToast(context: context, msg: '正在获取更新信息');
    final controller = UpdateNoticeController.i;
    await controller.reloadUpdateNoticeInfo();
    if (!context.mounted) return;
    final state = controller.state.value;
    if (state.error != null && state.info == null) {
      showToast(context: context, msg: '获取更新信息失败');
      return;
    }
    switch (controller.isNewVersionAvailable) {
      case null:
        showToast(context: context, msg: '目前您正在运行测试版');
      case true:
        await showDialog(
          context: context,
          builder: (context) => UpdateDialog(updateMessage: state.info!),
        );
      case false:
        showToast(context: context, msg: '目前您正在运行最新版');
    }
  }
}
