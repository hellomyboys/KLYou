// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

import 'package:material_ui/material_ui.dart';

import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/public_widget/setting/setting_section_scaffold.dart';
import 'package:watermeter/page/public_widget/setting/setting_segmented_list.dart';

class NextClassNotificationSettings extends StatelessWidget {
  const NextClassNotificationSettings({
    super.key,
    required this.isLoading,
    required this.isEnabled,
    required this.onEnabledChanged,
  });

  final bool isLoading;
  final bool isEnabled;
  final ValueChanged<bool> onEnabledChanged;

  @override
  Widget build(BuildContext context) {
    return SectionSettingScaffold(
      title: context.t.setting.notificationPage.nextClassSection,
      items: SettingSegmentedList(
        items: [
          SwitchListTile(
            title: Text(context.t.setting.notificationPage.nextClassSwitch),
            subtitle: Text(
              context.t.setting.notificationPage.nextClassSwitchHint,
            ),
            value: isEnabled,
            onChanged: isLoading ? null : onEnabledChanged,
          ),
        ],
      ),
    );
  }
}
