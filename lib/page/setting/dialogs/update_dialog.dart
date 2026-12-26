// Copyright 2023-2025 BenderBlog Rodriguez and contributors
// Copyright 2025 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 新版本发布弹窗：照搬旧版 XDYou 的 UpdateDialog，
// 「暂不更新」关闭；「下载安装包」打开夸克网盘分享页（国内直连）。

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:watermeter/controller/update_notice_controller.dart';

class UpdateDialog extends StatelessWidget {
  final UpdateNoticeInfo updateMessage;

  const UpdateDialog({super.key, required this.updateMessage});

  @override
  Widget build(BuildContext context) {
    final buffer = StringBuffer('版本号 ${updateMessage.code} 新增内容：\n\n');
    for (var i = 0; i < updateMessage.updates.length; ++i) {
      buffer.write('${i + 1}.${updateMessage.updates[i]}\n');
    }
    buffer.write('\n（点击「下载安装包」将打开夸克网盘分享页，国内可直接访问）');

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
