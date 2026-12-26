// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

import 'package:material_ui/material_ui.dart';

import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/public_widget/setting/setting_section_scaffold.dart';
import 'package:watermeter/page/public_widget/setting/setting_segmented_list.dart';
import 'package:watermeter/page/public_widget/toast.dart';
import 'package:watermeter/repository/class_dnd_service.dart';
import 'package:watermeter/repository/logger.dart';

/// 上课自动勿扰设置：开关 + 勿扰权限状态。
class ClassDndSettings extends StatefulWidget {
  const ClassDndSettings({super.key});

  @override
  State<ClassDndSettings> createState() => _ClassDndSettingsState();
}

class _ClassDndSettingsState extends State<ClassDndSettings>
    with WidgetsBindingObserver {
  bool _enabled = ClassDndService.isEnabled;
  bool _hasAccess = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAccess();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAccess();
  }

  Future<void> _checkAccess() async {
    final granted = await ClassDndService.isAccessGranted();
    if (!mounted) return;
    setState(() => _hasAccess = granted);
  }

  Future<void> _onEnabledChanged(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (value) {
        if (!_hasAccess) {
          showToast(
            context: context,
            msg: context.t.setting.notificationPage.classDndNeedAccess,
          );
          await ClassDndService.openAccessSettings();
          return;
        }
        await ClassDndService.setEnabled(true);
        if (!mounted) return;
        setState(() => _enabled = true);
        showToast(
          context: context,
          msg: context.t.setting.notificationPage.classDndEnabled,
        );
      } else {
        await ClassDndService.setEnabled(false);
        if (!mounted) return;
        setState(() => _enabled = false);
        showToast(
          context: context,
          msg: context.t.setting.notificationPage.classDndDisabled,
        );
      }
    } catch (e, stackTrace) {
      log.error('[ClassDndSettings] Failed to change state', e, stackTrace);
      if (!mounted) return;
      showToast(
        context: context,
        msg: context.t.setting.notificationPage.classDndFailed(
          error: e.toString(),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = context.t.setting.notificationPage;
    return SectionSettingScaffold(
      title: tr.dndSection,
      items: SettingSegmentedList(
        items: [
          SwitchListTile(
            title: Text(tr.classDndSwitch),
            subtitle: Text(tr.classDndSwitchHint),
            value: _enabled,
            onChanged: _busy ? null : _onEnabledChanged,
          ),
          ListTile(
            title: Text(tr.classDndAccess),
            subtitle: Text(
              _hasAccess ? tr.classDndAccessGranted : tr.classDndAccessDenied,
            ),
            trailing: Icon(
              _hasAccess ? Icons.check_circle_outline : Icons.navigate_next,
            ),
            onTap: _hasAccess
                ? null
                : () => ClassDndService.openAccessSettings(),
          ),
        ],
      ),
    );
  }
}
