// Copyright 2023-2025 BenderBlog Rodriguez and contributors
// Copyright 2025 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0
//
// 昆仑版主页（校园信息查询）：照搬旧版 XDYou 的主页布局与编辑模式，
// 去掉「测试版提示」「西电镜像站」等与被删功能相关的卡片；
// 课表降为二级页面（点课表卡进入），主页只留课表卡 + 成绩查询 / 学期列表。

import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'package:watermeter/controller/classtable_controller.dart';
import 'package:watermeter/controller/semester_controller.dart';
import 'package:watermeter/controller/update_notice_controller.dart';
import 'package:watermeter/page/homepage/homepage_edit_mode.dart';
import 'package:watermeter/page/homepage/homepage_widget_registry.dart';
import 'package:watermeter/page/homepage/info_widget/classtable_card.dart';
import 'package:watermeter/page/homepage/notice_card/update_card.dart';
import 'package:watermeter/page/homepage/staggered_grid.dart';
import 'package:watermeter/page/public_widget/toast.dart';
import 'package:watermeter/repository/system_calendar_sync_service.dart';
import 'package:watermeter/generated/translations.g.dart';

class MainPage extends StatefulWidget {
  final Function()? changePage;

  const MainPage({super.key, this.changePage});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  bool _editMode = false;
  late List<HomepageWidgetEntry> _allEntries;
  final Map<String, double> _shakeAmplitudes = {};
  final Set<String> _fadingEntries = {};

  static const _gridColumns = 4;

  late final AnimationController _shakeController;
  late final Animation<double> _shakeAnimation;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _shakeAnimation = Tween<double>(begin: -0.02, end: 0.02).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.easeInOut),
    );
    _allEntries = getOrderedEntries();
    // 主页一打开就检查一次更新（照搬旧版 XDYou 的 UpdateNoticeController）
    WidgetsBinding.instance.addObserver(this);
    unawaited(UpdateNoticeController.i.reloadUpdateNoticeInfo());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 从后台切回前台时，如果距上次检查已经超过 10 分钟就再查一次
    if (state == AppLifecycleState.resumed) {
      final last = UpdateNoticeController.i.lastFinishedAt;
      if (last == null ||
          DateTime.now().difference(last) > const Duration(minutes: 10)) {
        unawaited(UpdateNoticeController.i.reloadUpdateNoticeInfo());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _shakeController.dispose();
    super.dispose();
  }

  void _exitEditMode() {
    setState(() {
      _editMode = false;
      _shakeAmplitudes.clear();
      _fadingEntries.clear();
      _shakeController.stop();
      _allEntries = getOrderedEntries();
    });
  }

  void _onSwap(String draggedId, String targetId) {
    setState(() {
      final from = _allEntries.indexWhere((e) => e.id == draggedId);
      final to = _allEntries.indexWhere((e) => e.id == targetId);
      if (from == -1 || to == -1) return;
      final item = _allEntries.removeAt(from);
      _allEntries.insert(to > from ? to - 1 : to, item);
      saveOrder(_allEntries.map((e) => e.id).toList());
    });
  }

  Widget _buildShake(String id, Widget child) {
    final amplitude = _shakeAmplitudes[id] ?? 0.85;
    return AnimatedBuilder(
      animation: _shakeAnimation,
      builder: (_, child) => Transform.rotate(
        angle: _shakeAnimation.value * amplitude,
        child: child!,
      ),
      child: child,
    );
  }

  void _showHiddenSheet() {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        final hidden = getHiddenEntries();
        if (hidden.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              context.t.homepage.hideEmpty,
              textAlign: TextAlign.center,
            ),
          );
        }
        return ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                context.t.homepage.hiddenTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            for (final entry in hidden)
              ListTile(
                title: Text(entry.titleBuilder(context)),
                trailing: IconButton(
                  icon: const Icon(Icons.visibility),
                  onPressed: () async {
                    await unhideEntry(entry.id);
                    if (context.mounted) {
                      Navigator.pop(context);
                      setState(() => _allEntries = getOrderedEntries());
                    }
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _refresh() async {
    showToast(context: context, msg: context.t.homepage.loadingMessage);
    try {
      await SemesterController.i.refreshSemesterInfo();
      await ClassTableController.i.reloadClassTable();
      await maybeAutoSyncSystemCalendar();
      if (mounted) showToast(context: context, msg: context.t.homepage.loaded);
    } catch (e, s) {
      // 具体错误由控制器上报，主页只提示刷新结束
      debugPrint('[MainPage][_refresh] $e $s');
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayEntries = filterHidden(_allEntries);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t.homepage.title),
        actions: [
          if (_editMode) ...[
            IconButton(
              icon: const Icon(Icons.visibility),
              tooltip: context.t.homepage.manageHidden,
              onPressed: _showHiddenSheet,
            ),
            IconButton(
              icon: const Icon(Icons.restore),
              tooltip: context.t.homepage.editReset,
              onPressed: () async {
                await resetAll();
                setState(() => _allEntries = getOrderedEntries());
              },
            ),
          ],
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: IconButton(
              icon: Icon(_editMode ? Icons.check : Icons.edit),
              tooltip: _editMode
                  ? context.t.homepage.editDone
                  : context.t.homepage.editMode,
              onPressed: () {
                if (_editMode) {
                  _exitEditMode();
                } else {
                  setState(() {
                    _editMode = true;
                    _shakeAmplitudes.clear();
                    _fadingEntries.clear();
                    for (final entry in _allEntries) {
                      _shakeAmplitudes[entry.id] =
                          0.7 + Random().nextDouble() * 0.3;
                    }
                  });
                  _shakeController.repeat(reverse: true);
                }
              },
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(8),
          children: [
            const UpdateCard(),
            const SizedBox(height: 4),
            const ClassTableCard(),
            if (_editMode)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  context.t.homepage.editHint,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.secondary,
                    fontSize: 13,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),

            // ---- 统一网格 ----
            StaggeredGrid(
              crossAxisCount: _gridColumns,
              rowHeight: 80,
              builder: (colWidth) => [
                for (final entry in displayEntries)
                  StaggeredGridCell(
                    crossAxisCellCount: entry.gridSpan,
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 300),
                      opacity: _fadingEntries.contains(entry.id) ? 0.0 : 1.0,
                      child: _editMode
                          ? _buildShake(
                              entry.id,
                              Stack(
                                fit: StackFit.expand,
                                children: [
                                  DraggableCard(
                                    id: entry.id,
                                    onSwap: _onSwap,
                                    feedbackWidth: entry.gridSpan * colWidth,
                                    feedbackHeight: 80,
                                    child: entry.builder(context, _editMode),
                                  ),
                                  // 隐藏按钮：右上角
                                  Positioned(
                                    top: 0,
                                    right: 0,
                                    child: GestureDetector(
                                      onTap: () {
                                        setState(
                                          () => _fadingEntries.add(entry.id),
                                        );
                                        Future.delayed(
                                          const Duration(milliseconds: 300),
                                          () async {
                                            await hideEntry(entry.id);
                                            _fadingEntries.remove(entry.id);
                                            if (context.mounted) {
                                              setState(
                                                () => _allEntries =
                                                    getOrderedEntries(),
                                              );
                                            }
                                          },
                                        );
                                      },
                                      child: ClipOval(
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHighest,
                                          ),
                                          padding: const EdgeInsets.all(4),
                                          child: Icon(
                                            Icons.close,
                                            size: 16,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : entry.builder(context, _editMode),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
