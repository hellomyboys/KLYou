// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

// 学期切换页（昆仑）：列出教务接口返回的学期，选中后应用到本地。

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/controller/semester_controller.dart';
import 'package:watermeter/page/public_widget/public_widget.dart';
import 'package:watermeter/repository/klkju/klkju_models.dart';
import 'package:watermeter/repository/logger.dart' as log;
import 'package:watermeter/generated/translations.g.dart';

class SemesterSettingsPage extends StatefulWidget {
  const SemesterSettingsPage({super.key});

  @override
  State<SemesterSettingsPage> createState() => _SemesterSettingsPageState();
}

class _SemesterSettingsPageState extends State<SemesterSettingsPage> {
  List<KlkjuSemester> _semesters = const [];
  String _selected = '';
  bool _loading = true;
  bool _applying = false;

  @override
  void initState() {
    super.initState();
    _selected = SemesterController.i.semesterSignal.value;
    _semesters = SemesterController.i.semesterListSignal.value;
    _loadSemesters();
  }

  Future<void> _loadSemesters() async {
    if (_loading && mounted && _semesters.isNotEmpty) return;
    setState(() => _loading = true);
    try {
      await SemesterController.i.fetchRemoteSemester();
      if (!mounted) return;
      final list = SemesterController.i.semesterListSignal.value;
      setState(() {
        _semesters = list;
        if (_selected.isEmpty || !list.any((s) => s.name == _selected)) {
          _selected = list.isEmpty
              ? ''
              : list
                    .firstWhere(
                      (s) => s.isCurrent,
                      orElse: () => list.first,
                    )
                    .name;
        }
        _loading = false;
      });
    } catch (e, s) {
      log.log.handle(e, s);
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _apply() async {
    if (_applying || _selected.isEmpty) return;
    setState(() => _applying = true);
    try {
      final didChange = await SemesterController.i.setSemesterDirectly(
        _selected,
      );
      if (mounted) Navigator.pop(context, didChange);
    } catch (e, s) {
      log.log.handle(e, s);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.t.common.errorDetected)));
      }
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t.classtable.semesterSwitcher.chooseSemester),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: sheetMaxWidth),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              if (_loading) const LinearProgressIndicator(),
              for (final semester in _semesters)
                ListTile(
                  leading: Icon(
                    semester.name == _selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                  ),
                  title: Text(semester.name),
                  subtitle: Text(
                    '${semester.termStartDay} 起 · 共 ${semester.totalWeeks} 周'
                    '${semester.isCurrent ? ' · 当前学期' : ''}',
                  ),
                  onTap: () => setState(() => _selected = semester.name),
                ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _loading ? null : _loadSemesters,
                icon: const Icon(Icons.refresh),
                label: const Text('重新获取学期列表'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _loading || _applying ? null : _apply,
                child: _applying
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(context.t.setting.editor.apply),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
