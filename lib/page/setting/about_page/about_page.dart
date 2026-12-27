// Copyright 2023-2025 BenderBlog Rodriguez and contributors
// Copyright 2025 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 关于页（KLYou）

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/public_widget/app_icon.dart';
import 'package:watermeter/page/public_widget/setting/setting_section_scaffold.dart';
import 'package:watermeter/page/public_widget/setting/setting_segmented_list.dart';
import 'package:watermeter/page/setting/settings_category_page.dart';
import 'package:watermeter/repository/app_links.dart';
import 'package:watermeter/repository/preference.dart' as preference;

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final applicationVersion =
        'v${preference.packageInfo.version}+'
        '${preference.packageInfo.buildNumber}';
    final colorScheme = Theme.of(context).colorScheme;

    return SettingsCategoryPage(
      titleKey: 'setting.about_page.title',
      child: Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: AppIconWidget()),
            const SizedBox(height: 12),
            Text(
              'KLYou',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              applicationVersion,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 4),
            Text(
              '新疆昆仑科技学院 · 校园信息查询',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            SectionSettingScaffold(
              title: context.t.setting.aboutInfo,
              icon: Icons.info_outline_rounded,
              items: SettingSegmentedList(
                items: [
                  ListTile(
                    leading: const Icon(Icons.balance_rounded),
                    title: Text(context.t.setting.aboutPage.licenses),
                    trailing: const Icon(Icons.navigate_next_rounded),
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: 'KLYou',
                      applicationVersion: applicationVersion,
                      applicationIcon: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: AppIconWidget(),
                      ),
                      applicationLegalese:
                          '基于开源项目 traintime_pda（XDYou）修改，按 Mozilla Public License 2.0 授权。\n'
                          'Copyright 2023-2025 BenderBlog Rodriguez and contributors.\n'
                          'Copyright 2025-present Traintime PDA authors.',
                    ),
                  ),
                  const ListTile(
                    leading: Icon(Icons.code_rounded),
                    title: Text('开源项目'),
                    subtitle: Text('traintime_pda（XDYou）'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.link_rounded),
                    title: const Text('项目地址'),
                    subtitle: const Text(kProjectUrl),
                    trailing: const Icon(Icons.open_in_new_rounded),
                    onTap: () {
                      launchUrl(
                        Uri.parse(kProjectUrl),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.cloud_download_rounded),
                    title: const Text('Gitee 下载（国内直连，免登录）'),
                    subtitle: const Text(kGiteeReleasesUrl),
                    trailing: const Icon(Icons.open_in_new_rounded),
                    onTap: () {
                      launchUrl(
                        Uri.parse(kGiteeReleasesUrl),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.cloud_download_rounded),
                    title: const Text('夸克网盘下载（国内直连）'),
                    subtitle: const Text(kQuarkShareUrl),
                    trailing: const Icon(Icons.open_in_new_rounded),
                    onTap: () {
                      launchUrl(
                        Uri.parse(kQuarkShareUrl),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 18,
                  horizontal: 16,
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 34,
                      color: Colors.amber,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '觉得本软件有用的话，请给我一个 star',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
