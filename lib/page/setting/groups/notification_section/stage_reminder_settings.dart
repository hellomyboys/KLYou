// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

import 'package:material_ui/material_ui.dart';

import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/public_widget/setting/setting_section_scaffold.dart';
import 'package:watermeter/page/public_widget/setting/setting_segmented_list.dart';

class StageReminderSettings extends StatelessWidget {
  const StageReminderSettings({
    super.key,
    required this.isLoading,
    required this.startEnabled,
    required this.endEnabled,
    required this.endMinutesBefore,
    required this.onStartChanged,
    required this.onEndChanged,
    required this.onEndMinutesChanged,
    required this.minutesOptions,
  });

  final bool isLoading;
  final bool startEnabled;
  final bool endEnabled;
  final int endMinutesBefore;
  final ValueChanged<bool> onStartChanged;
  final ValueChanged<bool> onEndChanged;
  final ValueChanged<int> onEndMinutesChanged;
  final List<int> minutesOptions;

  @override
  Widget build(BuildContext context) {
    final tr = context.t.setting.notificationPage;
    return SectionSettingScaffold(
      title: tr.stageSection,
      items: SettingSegmentedList(
        items: [
          SwitchListTile(
            title: Text(tr.classStartReminder),
            subtitle: Text(tr.classStartReminderHint),
            value: startEnabled,
            onChanged: isLoading ? null : onStartChanged,
          ),
          SwitchListTile(
            title: Text(tr.classEndReminder),
            subtitle: Text(tr.classEndReminderHint),
            value: endEnabled,
            onChanged: isLoading ? null : onEndChanged,
          ),
          if (endEnabled)
            ListTile(
              enabled: !isLoading,
              title: Text(tr.classEndMinutes),
              trailing: DropdownButton<int>(
                value: endMinutesBefore,
                items: minutesOptions
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text('$value ${tr.classEndMinutesUnit}'),
                      ),
                    )
                    .toList(),
                onChanged: isLoading
                    ? null
                    : (value) {
                        if (value != null) onEndMinutesChanged(value);
                      },
              ),
            ),
        ],
      ),
    );
  }
}
