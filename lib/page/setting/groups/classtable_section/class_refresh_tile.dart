// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

import 'package:material_ui/material_ui.dart';
import 'package:ming_cute_icons/ming_cute_icons.dart';

import 'package:watermeter/controller/classtable_controller.dart';
import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/repository/system_calendar_sync_service.dart';

class ClassRefreshTile extends StatelessWidget {
  const ClassRefreshTile({super.key});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(MingCuteIcons.mgc_refresh_2_line),
      title: Text(context.t.setting.classRefresh),
      trailing: const Icon(Icons.navigate_next),
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => const _ClassRefreshDialog(),
      ),
    );
  }
}

class _ClassRefreshDialog extends StatelessWidget {
  const _ClassRefreshDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.t.setting.classRefreshTitle),
      content: Text(context.t.setting.classRefreshContent),
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.primary,
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
          ),
          onPressed: () => Navigator.pop(context),
          child: Text(context.t.common.cancel),
        ),
        TextButton(
          onPressed: () async {
            await ClassTableController.i.reloadClassTable();
            await maybeAutoSyncSystemCalendar();
            if (context.mounted) Navigator.pop(context);
          },
          child: Text(context.t.common.confirm),
        ),
      ],
    );
  }
}
