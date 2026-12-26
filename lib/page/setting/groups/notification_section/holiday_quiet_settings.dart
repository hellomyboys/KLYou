// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

import 'package:material_ui/material_ui.dart';

import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/public_widget/setting/setting_section_scaffold.dart';
import 'package:watermeter/page/public_widget/setting/setting_segmented_list.dart';

class HolidayQuietSettings extends StatelessWidget {
  const HolidayQuietSettings({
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
    final tr = context.t.setting.notificationPage;
    return SectionSettingScaffold(
      title: tr.holidaySection,
      items: SettingSegmentedList(
        items: [
          SwitchListTile(
            title: Text(tr.holidayQuiet),
            subtitle: Text(tr.holidayQuietHint),
            value: isEnabled,
            onChanged: isLoading ? null : onEnabledChanged,
          ),
        ],
      ),
    );
  }
}
