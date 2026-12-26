// Copyright 2026 Traintime PDA Authours, originally by BenderBlog Rodriguez.
// SPDX-License-Identifier: MPL-2.0

import 'package:ming_cute_icons/ming_cute_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/public_widget/context_extension.dart';
import 'package:watermeter/page/public_widget/setting/setting_section_scaffold.dart';
import 'package:watermeter/page/public_widget/setting/setting_segmented_list.dart';
import 'package:watermeter/repository/preference.dart' as preference;
import 'package:watermeter/routing/routes.dart';

class AboutSection extends StatelessWidget {
  const AboutSection({super.key});

  @override
  Widget build(BuildContext context) {
    return SectionSettingScaffold(
      items: SettingSegmentedList(
        items: [
          ListTile(
            leading: const Icon(MingCuteIcons.mgc_information_line),
            title: Text(context.t.setting.aboutThisProgram),
            subtitle: Text(
              context.t.setting.version(
                version:
                    "${preference.packageInfo.version}+"
                    "${preference.packageInfo.buildNumber}",
              ),
            ),
            trailing: const Icon(Icons.navigate_next),
            onTap: () => context.pushNamed(Routes.about),
          ),
        ],
      ),
    );
  }
}
