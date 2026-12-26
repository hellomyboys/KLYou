// Copyright 2026 Traintime PDA Authours, originally by BenderBlog Rodriguez.
// SPDX-License-Identifier: MPL-2.0

import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/classtable/model/classtable_widget_state.dart';

class ClasstableScope extends InheritedNotifier<ClasstableWidgetState> {
  const ClasstableScope({
    super.key,
    required ClasstableWidgetState state,
    required super.child,
  }) : super(notifier: state);

  static ClasstableWidgetState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ClasstableScope>();
    assert(scope != null, "No ClasstableScope above this context.");
    return scope!.notifier!;
  }

  /// The state, without subscribing the calling widget to its changes.
  static ClasstableWidgetState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<ClasstableScope>();
    assert(scope != null, "No ClasstableScope above this context.");
    return scope!.notifier!;
  }
}

/// 标记当前课表处于「导出图片」模式。
///
/// 导出时隐藏与「此刻」相关的实时元素（当前时间横线、时间浮标、今天列高亮、
/// 今日日期高亮、已上课程的进度分割），让一周课表成为一张干净的静态图。
/// 正常的课表页不会被这个 Widget 包裹，因此原有显示完全不受影响。
class ClasstableExportScope extends InheritedWidget {
  const ClasstableExportScope({
    super.key,
    required super.child,
  });

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ClasstableExportScope>() !=
      null;

  @override
  bool updateShouldNotify(ClasstableExportScope oldWidget) => false;
}
