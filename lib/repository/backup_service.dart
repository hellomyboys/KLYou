// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

// JSON 备份：导出自定义课程与各项设置（不含账号密码），并支持从备份文件恢复。

import 'dart:convert';
import 'dart:typed_data';

import 'package:watermeter/controller/custom_class_controller.dart';
import 'package:watermeter/model/pda_service/custom_class.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/preference.dart' as preference;

class BackupImportResult {
  const BackupImportResult({
    required this.customClasses,
    required this.settings,
  });

  final int customClasses;
  final int settings;
}

class AppBackupService {
  AppBackupService._();

  static const String backupType = 'klkju_kebiao_backup';
  static const int backupVersion = 1;

  /// 不进备份的偏好键：教务账号密码、登录 token、设备与系统相关数据。
  static const Set<String> excludedKeys = {
    'idsAccount',
    'idsPassword',
    'klkjuToken',
    'klkjuSecret',
    'idsBrowserFingerprint',
    'sportPassword',
    'experimentPassword',
    'electricityPassword',
    'schoolNetQueryPassword',
    'dorm_water_token',
    'dorm_water_uid',
    'dorm_water_eid',
    'system_calendar_id',
    'system_calendar_semester_code',
    'system_calendar_snapshot',
    'aircon_imei',
  };

  /// 生成备份 JSON 文本。
  static String buildBackupJson() {
    final settings = <String, Object>{};
    for (final item in preference.Preference.values) {
      if (excludedKeys.contains(item.key)) continue;
      if (!preference.contains(item)) continue;
      final Object? value = preference.prefs.get(item.key);
      if (value == null) continue;
      settings[item.key] = value;
    }
    final data = <String, Object>{
      'type': backupType,
      'version': backupVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'customClasses': CustomClassController.i.customClasses
          .map((customClass) => customClass.toJson())
          .toList(),
      'settings': settings,
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  static Uint8List buildBackupBytes() =>
      Uint8List.fromList(utf8.encode(buildBackupJson()));

  /// 导入备份：整体替换自定义课程，并按备份写入设置。
  ///
  /// 文件不是有效的备份时抛出 [FormatException]。
  static Future<BackupImportResult> importBackup(String jsonText) async {
    final Object? decoded = jsonDecode(jsonText);
    if (decoded is! Map<String, dynamic> || decoded['type'] != backupType) {
      throw const FormatException('Not a KLYou backup file.');
    }
    final int version = (decoded['version'] as num?)?.toInt() ?? 0;
    if (version < 1 || version > backupVersion) {
      throw FormatException('Unsupported backup version: $version');
    }

    // 自定义课程
    final classes = <CustomClass>[];
    final Object? rawClasses = decoded['customClasses'];
    if (rawClasses is List) {
      for (final entry in rawClasses) {
        if (entry is Map<String, dynamic>) {
          classes.add(CustomClass.fromJson(entry));
        }
      }
    }
    await CustomClassController.i.replaceAll(classes);

    // 设置项
    int settingCount = 0;
    final Object? rawSettings = decoded['settings'];
    if (rawSettings is Map) {
      for (final entry in rawSettings.entries) {
        final String key = entry.key.toString();
        if (excludedKeys.contains(key)) continue;
        final preference.Preference? item = preference.Preference.values
            .where((candidate) => candidate.key == key)
            .firstOrNull;
        if (item == null) continue;
        final Object? value = entry.value;
        try {
          switch (item.type) {
            case 'bool':
              if (value is bool) {
                await preference.setBool(item, value);
                settingCount++;
              }
            case 'int':
              if (value is num) {
                await preference.setInt(item, value.toInt());
                settingCount++;
              }
            case 'double':
              if (value is num) {
                await preference.setDouble(item, value.toDouble());
                settingCount++;
              }
            default:
              if (value is String) {
                await preference.setString(item, value);
                settingCount++;
              }
          }
        } catch (e, stackTrace) {
          log.error(
            '[AppBackupService] Failed to restore setting $key',
            e,
            stackTrace,
          );
        }
      }
    }
    log.info(
      '[AppBackupService] Imported ${classes.length} custom classes and '
      '$settingCount settings.',
    );
    return BackupImportResult(
      customClasses: classes.length,
      settings: settingCount,
    );
  }
}
