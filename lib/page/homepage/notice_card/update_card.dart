// Copyright 2026 Traintime PDA Authours, originally by BenderBlog Rodriguez.
// SPDX-License-Identifier: MPL-2.0
//
// 主页顶部的更新提示卡：照搬旧版 XDYou 的 UpdateCard 交互。
// - 正在获取更新信息 / 获取更新信息失败：普通提示卡；
// - 本地比线上还新：黄色提醒「目前您正在运行测试版」；
// - 线上有新版本：黄色提醒「有新版本发布，请立刻更新！」，点击弹出新版本说明对话框；
// - 已是最新版本：不显示（0 高度）。

import 'package:material_ui/material_ui.dart';
import 'package:styled_widget/styled_widget.dart';
import 'package:watermeter/controller/update_notice_controller.dart';
import 'package:watermeter/page/homepage/home_card_padding.dart';
import 'package:watermeter/page/setting/dialogs/update_dialog.dart';

class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UpdateNoticeState>(
      valueListenable: UpdateNoticeController.i.state,
      builder: (context, state, _) {
        final info = state.info;
        if (info == null && state.loading) {
          return Text('正在获取更新信息')
              .paddingDirectional(horizontal: 16, vertical: 14)
              .withHomeCardStyle(context);
        }
        if (info == null && state.error != null) {
          return Text('获取更新信息失败')
              .paddingDirectional(horizontal: 16, vertical: 14)
              .withHomeCardStyle(context);
        }
        switch (UpdateNoticeController.i.isNewVersionAvailable) {
          case null:
            return Text(
                  '目前您正在运行测试版',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                )
                .paddingDirectional(horizontal: 16, vertical: 14)
                .withHomeCardStyle(context, type: HomeCardType.warning);
          case true:
            return Text(
                  '有新版本发布，请立刻更新！',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                )
                .paddingDirectional(horizontal: 16, vertical: 14)
                .withHomeCardStyle(
                  context,
                  type: HomeCardType.warning,
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (context) =>
                          UpdateDialog(updateMessage: info!),
                    );
                  },
                );
          case false:
            return const SizedBox(height: 0);
        }
      },
    );
  }
}
