import 'package:watermeter/generated/translations.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/classtable/class_page/classtable_error_button.dart';
import 'package:watermeter/page/classtable/class_page/classtable_status_hint.dart';
import 'package:watermeter/page/classtable/classtable_scope.dart';
import 'package:watermeter/page/public_widget/empty_list_view.dart';
import 'package:watermeter/page/public_widget/toast.dart';
import 'package:watermeter/repository/translation_key.dart';

class EmptyClassTablePage extends StatelessWidget {
  const EmptyClassTablePage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = ClasstableScope.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t.classtable.pageTitle),
        actions: [
          ClassTableStatusHint(loadingSources: state.loadingSources),
          const ClassTableErrorButton(),
        ],
      ),
      body: EmptyListView(
        type: EmptyListViewType.rolling,
        text: context.t.resolveKey(
          "classtable.empty_state.no_course",
          params: {"semester_code": state.semesterCode},
        ),
        buttons: [
          TextButton.icon(
            onPressed: () async {
              showToast(
                context: context,
                msg: context.t.classtable.refreshClasstable.ready,
              );
              await ClasstableScope.read(context).updateClasstable();
              if (context.mounted) {
                showToast(
                  context: context,
                  msg: context.t.classtable.refreshClasstable.success,
                );
              }
            },
            icon: const Icon(Icons.update),
            label: Text(context.t.classtable.popupMenu.refreshClasstable),
          ),
        ],
      ),
    );
  }
}
