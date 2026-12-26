// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

import 'package:material_ui/material_ui.dart';

import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/classtable/class_page/classtable_wallpaper.dart';
import 'package:watermeter/page/public_widget/setting/setting_section_scaffold.dart';
import 'package:watermeter/page/public_widget/setting/setting_segmented_list.dart';
import 'package:watermeter/page/public_widget/toast.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/preference.dart' as preference;

/// 课表壁纸设置：开关、壁纸范围、立即更新。
class ClasstableWallpaperSection extends StatefulWidget {
  const ClasstableWallpaperSection({super.key});

  @override
  State<ClasstableWallpaperSection> createState() =>
      _ClasstableWallpaperSectionState();
}

class _ClasstableWallpaperSectionState
    extends State<ClasstableWallpaperSection> {
  bool _enabled = ClasstableWallpaperService.isEnabled;
  ClasstableWallpaperTarget _target = ClasstableWallpaperService.target;
  bool _updating = false;

  Future<void> _updateWallpaper() async {
    if (_updating) return;
    setState(() => _updating = true);
    try {
      await ClasstableWallpaperService.updateWallpaper(context);
      if (!mounted) return;
      showToast(
        context: context,
        msg: context.t.setting.classtableWallpaper.updated,
      );
    } catch (e, stackTrace) {
      log.error(
        '[ClasstableWallpaperSection] Failed to set wallpaper',
        e,
        stackTrace,
      );
      if (!mounted) return;
      showToast(
        context: context,
        msg: context.t.setting.classtableWallpaper.failed(error: e.toString()),
      );
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  Future<void> _onEnabledChanged(bool value) async {
    await preference.setBool(
      preference.Preference.classtableWallpaperEnabled,
      value,
    );
    if (!mounted) return;
    setState(() => _enabled = value);
    if (value) await _updateWallpaper();
  }

  Future<void> _onTargetChanged(ClasstableWallpaperTarget? value) async {
    if (value == null) return;
    await preference.setInt(
      preference.Preference.classtableWallpaperTarget,
      value.value,
    );
    if (!mounted) return;
    setState(() => _target = value);
    if (_enabled) await _updateWallpaper();
  }

  String _targetLabel(ClasstableWallpaperTarget target) => switch (target) {
    ClasstableWallpaperTarget.lock =>
      context.t.setting.classtableWallpaper.targetLock,
    ClasstableWallpaperTarget.home =>
      context.t.setting.classtableWallpaper.targetHome,
    ClasstableWallpaperTarget.both =>
      context.t.setting.classtableWallpaper.targetBoth,
  };

  @override
  Widget build(BuildContext context) {
    final tr = context.t.setting.classtableWallpaper;
    return SectionSettingScaffold(
      icon: Icons.wallpaper,
      title: tr.section,
      items: SettingSegmentedList(
        items: [
          SwitchListTile(
            title: Text(tr.enabled),
            subtitle: Text(tr.enabledHint),
            value: _enabled,
            onChanged: _updating ? null : _onEnabledChanged,
          ),
          if (_enabled)
            ListTile(
              title: Text(tr.target),
              trailing: DropdownButton<ClasstableWallpaperTarget>(
                value: _target,
                items: ClasstableWallpaperTarget.values
                    .map(
                      (target) => DropdownMenuItem(
                        value: target,
                        child: Text(_targetLabel(target)),
                      ),
                    )
                    .toList(),
                onChanged: _updating ? null : _onTargetChanged,
              ),
            ),
          ListTile(
            enabled: !_updating,
            title: Text(tr.updateNow),
            subtitle: Text(tr.updateNowHint),
            trailing: const Icon(Icons.refresh),
            onTap: _updating ? null : _updateWallpaper,
          ),
        ],
      ),
    );
  }
}
