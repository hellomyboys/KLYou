// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

// 课表导出：把当前显示的那一周课表渲染成一张 PNG 图片，并调起系统分享。

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:watermeter/generated/translations.g.dart';
import 'package:watermeter/page/classtable/class_table_view/class_table_sheet.dart';
import 'package:watermeter/page/classtable/class_table_view/glass_blur.dart';
import 'package:watermeter/page/classtable/classtable_scope.dart';
import 'package:watermeter/page/classtable/model/classtable_widget_state.dart';
import 'package:watermeter/page/public_widget/toast.dart';
import 'package:watermeter/repository/logger.dart';

/// 导出图片的像素倍率：逻辑宽度乘上这个值，让导出的图片足够清晰。
const double _exportPixelRatio = 3.0;

/// 等一次「下一帧绘制完成」的封装，便于连等几帧。
Future<void> _waitNextFrame() => WidgetsBinding.instance.endOfFrame;

/// 课表图片导出入口。
///
/// 用法：在课表页的菜单回调里调用 [exportAndShare]，它会渲染当前选中的那一周
/// （[ClasstableWidgetState.chosenWeek]），把图片写进临时目录后调起系统分享面板。
class ClasstableImageExport {
  ClasstableImageExport._();

  /// 生成 [state] 当前那一周的课表图片并调起系统分享。
  ///
  /// 生成或分享失败时会在页面上弹提示，不会把异常抛给调用方。
  static Future<void> exportAndShare(
    BuildContext context, {
    required ClasstableWidgetState state,
  }) async {
    try {
      final Uint8List bytes = await _renderImage(context, state);

      /// 渲染期间页面可能已经被关掉，这时直接放弃后续的分享。
      if (!context.mounted) return;

      final Directory tempDir = await getTemporaryDirectory();
      final String fileName =
          'classtable-week${state.chosenWeek + 1}-'
          '${DateTime.now().millisecondsSinceEpoch}.png';
      final File file = File('${tempDir.path}/$fileName')..createSync();
      file.writeAsBytesSync(bytes, flush: true);
      log.info(
        '[ClasstableImageExport] Exported $fileName (${bytes.length} bytes).',
      );

      if (!context.mounted) return;
      final RenderBox? box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path)],
          sharePositionOrigin: box != null && box.hasSize
              ? box.localToGlobal(Offset.zero) & box.size
              : null,
        ),
      );
    } catch (error, stackTrace) {
      log.error(
        '[ClasstableImageExport] Failed to export the class table image.',
        error,
        stackTrace,
      );
      if (context.mounted) {
        showToast(context: context, msg: context.t.classtable.exportImage.failed);
      }
    }
  }

  /// 把当前选中的那一周渲染成 PNG 字节。
  static Future<Uint8List> _renderImage(
    BuildContext context,
    ClasstableWidgetState state,
  ) async {
    final int weekIndex = state.chosenWeek;

    /// 画布宽度跟随屏幕逻辑宽度，导出的图片比例就和手机上看到的一致。
    final double width = MediaQuery.sizeOf(context).width;

    return captureToPng(
      context,
      pixelRatio: _exportPixelRatio,
      child: ClasstableExportCard(
        state: state,
        weekIndex: weekIndex,
        width: width,
      ),
    );
  }

  /// 把 [child] 临时插进根 Overlay 的画布，等布局绘制完成后截成 PNG 字节。
  ///
  /// 做法：往根 Overlay 里临时插一张屏幕外的画布（[RepaintBoundary] 包着 [child]），
  /// 等它布局绘制完毕后用 [RenderRepaintBoundary.toImage] 抓成图片，最后把画布移除。
  static Future<Uint8List> captureToPng(
    BuildContext context, {
    required Widget child,
    required double pixelRatio,
  }) async {
    final GlobalKey boundaryKey = GlobalKey();
    final OverlayState overlay = Overlay.of(context, rootOverlay: true);
    final OverlayEntry entry = OverlayEntry(
      builder: (BuildContext overlayContext) {
        return Positioned(
          left: 0,
          top: 0,
          child: IgnorePointer(
            child: RepaintBoundary(key: boundaryKey, child: child),
          ),
        );
      },
    );
    overlay.insert(entry);
    try {
      /// 课表日期行要在首帧布局后量出高度、再重建一次，所以固定等几帧，
      /// 确保整张画布（含日期行）完成绘制后截图。
      for (int i = 0; i < 4; ++i) {
        await _waitNextFrame();
      }

      final RenderRepaintBoundary? boundary =
          boundaryKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) {
        throw StateError('Class table canvas is not mounted.');
      }

      final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
      try {
        final ByteData? data = await image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null) {
          throw StateError('Unable to encode the class table image.');
        }
        return data.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      entry.remove();
    }
  }
}

/// 导出图片用的画布：纯色底 + 顶部一行「学期 · 第 X 周」标题 + 整张课表。
///
/// 课表以 [ClassTableSheet.enableVerticalScrolling] 为 `false` 的方式展开，
/// 即一周的全部节次一次性铺开，不带滚动条、顶栏和悬浮按钮。
class ClasstableExportCard extends StatelessWidget {
  const ClasstableExportCard({
    super.key,
    required this.state,
    required this.weekIndex,
    required this.width,
  });

  /// 课表状态，画布直接读它渲染这一周的数据。
  final ClasstableWidgetState state;

  /// 要导出的周序号（从 0 开始，和课表页的页码一致）。
  final int weekIndex;

  /// 画布的逻辑宽度。
  final double width;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String weekLabel = context.t.classtable.weekTitle(
      week: (weekIndex + 1).toString(),
    );
    final String semesterCode = state.semesterCode;
    final String title = semesterCode.isEmpty
        ? weekLabel
        : '$semesterCode · $weekLabel';

    /// 导出画布挂在 root Overlay 上，不在任何 [Material] 之内，会落到 material_ui
    /// 的兜底 _errorTextStyle（带黄色双下划线）。包一层 [DefaultTextStyle] 清掉
    /// 装饰并给出正常正文样式，课程卡片和日期行仍各自用自己的 TextStyle。
    return DefaultTextStyle(
      style: (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
        color: theme.colorScheme.onSurface,
        decoration: TextDecoration.none,
      ),
      child: Container(
        width: width,
        color: theme.colorScheme.surface,
        child: ClasstableExportScope(
          child: ClasstableScope(
            state: state,
            child: GlassBlurScope(
              enabled: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 4,
                          height: 22,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ClassTableSheet(
                    singleIndex: weekIndex,
                    enableVerticalScrolling: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
