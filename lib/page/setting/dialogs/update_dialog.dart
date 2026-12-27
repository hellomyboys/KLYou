// Copyright 2023-2025 BenderBlog Rodriguez and contributors
// Copyright 2025 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 新版本发布弹窗：照搬旧版 XDYou 的 UpdateDialog，
// 「暂不更新」关闭；「下载安装包」打开夸克网盘分享页（国内直连）。
// 跨多个版本时按版本分节展示（从新到旧），更早的版本折叠成一句提示。

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:watermeter/controller/update_notice_controller.dart';
import 'package:watermeter/repository/app_links.dart';

class UpdateDialog extends StatelessWidget {
  final UpdateNoticeInfo updateMessage;

  const UpdateDialog({super.key, required this.updateMessage});

  @override
  Widget build(BuildContext context) {
    final sections = updateMessage.sections.isEmpty
        ? [
            UpdateSection(code: updateMessage.code, updates: const []),
          ]
        : updateMessage.sections;

    final buffer = StringBuffer();
    for (final section in sections) {
      buffer.write('版本 ${section.code} 新增内容：\n');
      if (section.updates.isEmpty) {
        buffer.write('（暂无详细说明，请前往夸克网盘查看）\n');
      } else {
        for (var i = 0; i < section.updates.length; ++i) {
          buffer.write('${i + 1}.${section.updates[i]}\n');
        }
      }
      buffer.write('\n');
    }
    if (updateMessage.olderSkipped > 0) {
      buffer.write('（以及更早的 ${updateMessage.olderSkipped} 个版本改进）\n\n');
    }
    buffer.write('（点击「下载安装包」从 Gitee 直链下载 APK，国内免登录；若打不开可点「夸克网盘」）');

    return AlertDialog(
      scrollable: true,
      title: const Text('新版本发布'),
      content: Text(buffer.toString()),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('暂不更新'),
        ),
        TextButton(
          onPressed: () {
            launchUrl(
              Uri.parse(kQuarkShareUrl),
              mode: LaunchMode.externalApplication,
            );
          },
          child: const Text('夸克网盘'),
        ),
        TextButton(
          onPressed: () {
            launchUrl(
              Uri.parse(updateMessage.downloadUrl),
              mode: LaunchMode.externalApplication,
            );
          },
          child: const Text('下载安装包'),
        ),
      ],
    );
  }
}
