// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/public_widget/safe_scroll_padding.dart';
import 'package:watermeter/page/public_widget/setting/setting_segmented_list.dart';
import 'package:watermeter/page/public_widget/toast.dart';
import 'package:watermeter/repository/backup_service.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/pick_file.dart';

/// 备份与恢复：导出自定义课程与设置，或从备份文件恢复。
class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _busy = false;

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final now = DateTime.now();
      final month = now.month.toString().padLeft(2, '0');
      final day = now.day.toString().padLeft(2, '0');
      await FilePicker.saveFile(
        dialogTitle: context.t.setting.backup.export,
        fileName: 'xdyou-backup-${now.year}$month$day.json',
        bytes: AppBackupService.buildBackupBytes(),
        mimeType: 'application/json',
      );
    } catch (e, stackTrace) {
      log.error('[BackupPage] Failed to export backup', e, stackTrace);
      if (mounted) {
        showToast(
          context: context,
          msg: context.t.setting.backup.exportFailed(error: e.toString()),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final file = await pickFile(
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null) return;
      final text = await file.xFile.readAsString();
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: Text(context.t.setting.backup.importConfirmTitle),
          content: Text(context.t.setting.backup.importConfirmContent),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.t.common.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.t.common.confirm),
            ),
          ],
        ),
      );
      if (confirmed != true) return;

      final result = await AppBackupService.importBackup(text);
      if (!mounted) return;
      showToast(
        context: context,
        msg: context.t.setting.backup.importSuccess(
          classes: result.customClasses.toString(),
          settings: result.settings.toString(),
        ),
      );
    } on FormatException {
      if (mounted) {
        showToast(context: context, msg: context.t.setting.backup.importInvalid);
      }
    } catch (e, stackTrace) {
      log.error('[BackupPage] Failed to import backup', e, stackTrace);
      if (mounted) {
        showToast(
          context: context,
          msg: context.t.setting.backup.importFailed(error: e.toString()),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = context.t.setting.backup;
    return Scaffold(
      appBar: AppBar(title: Text(tr.title)),
      body: ListView(
        padding: EdgeInsets.all(16).withSafeBottom(context),
        children: [
          SettingSegmentedList(
            items: [
              ListTile(
                enabled: !_busy,
                leading: const Icon(Icons.upload_file),
                title: Text(tr.export),
                subtitle: Text(tr.exportHint),
                trailing: const Icon(Icons.navigate_next),
                onTap: _export,
              ),
              ListTile(
                enabled: !_busy,
                leading: const Icon(Icons.download),
                title: Text(tr.import),
                subtitle: Text(tr.importHint),
                trailing: const Icon(Icons.navigate_next),
                onTap: _import,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
