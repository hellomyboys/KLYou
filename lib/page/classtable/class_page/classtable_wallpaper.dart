// Copyright 2026 Traintime PDA authors.
// SPDX-License-Identifier: MPL-2.0

// 课表壁纸：把当前周课表渲染成整屏图片，设为锁屏 / 桌面壁纸。

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:watermeter/page/classtable/class_page/classtable_image_export.dart';
import 'package:watermeter/page/classtable/data/global_classtable_source.dart';
import 'package:watermeter/page/classtable/model/classtable_widget_state.dart';
import 'package:watermeter/repository/logger.dart';
import 'package:watermeter/repository/preference.dart' as preference;

/// 与安卓端 MainActivity 里约定的壁纸通道。
const MethodChannel _wallpaperChannel = MethodChannel(
  'io.github.benderblog.traintime_pda/wallpaper',
);

/// 壁纸设置范围，[value] 与偏好设置里存的整数一一对应。
enum ClasstableWallpaperTarget {
  lock(0, 'lock'),
  home(1, 'home'),
  both(2, 'both');

  const ClasstableWallpaperTarget(this.value, this.channelValue);

  final int value;

  /// 传给原生端的取值。
  final String channelValue;

  static ClasstableWallpaperTarget fromValue(int value) {
    for (final target in values) {
      if (target.value == value) return target;
    }
    return lock;
  }
}

class ClasstableWallpaperService {
  ClasstableWallpaperService._();

  static bool get isEnabled =>
      preference.getBool(preference.Preference.classtableWallpaperEnabled);

  static ClasstableWallpaperTarget get target =>
      ClasstableWallpaperTarget.fromValue(
        preference.getInt(preference.Preference.classtableWallpaperTarget),
      );

  static String _todayKey() {
    final now = DateTime.now();
    final month = now.month.toString().padLeft(2, '0');
    final day = now.day.toString().padLeft(2, '0');
    return '${now.year}-$month-$day';
  }

  /// 每天第一次打开 App 时刷新一次壁纸。
  static Future<void> refreshIfNeeded(BuildContext context) async {
    if (!Platform.isAndroid || !isEnabled) return;
    final today = _todayKey();
    if (preference.getString(preference.Preference.classtableWallpaperLastDate) ==
        today) {
      return;
    }
    try {
      await updateWallpaper(context);
    } catch (e, stackTrace) {
      log.error(
        '[ClasstableWallpaper] Failed to refresh the daily wallpaper',
        e,
        stackTrace,
      );
    }
  }

  /// 立即渲染当前周课表并设为壁纸，成功后记下今天的日期。
  ///
  /// 失败时把异常抛给调用方，由页面决定怎么提示。
  static Future<void> updateWallpaper(BuildContext context) async {
    final state = ClasstableWidgetState(source: GlobalClasstableDataSource());
    try {
      if (!state.haveClass) {
        throw StateError('No class table data available.');
      }

      /// 壁纸按竖屏尺寸渲染，横屏状态下也生成竖版图片。
      final Size screen = MediaQuery.sizeOf(context);
      final Size portrait = Size(
        math.min(screen.width, screen.height),
        math.max(screen.width, screen.height),
      );
      final double pixelRatio = MediaQuery.devicePixelRatioOf(context);

      final Uint8List bytes = await ClasstableImageExport.captureToPng(
        context,
        pixelRatio: pixelRatio,
        child: ClasstableWallpaperCard(state: state, size: portrait),
      );

      await _wallpaperChannel.invokeMethod<void>('setWallpaper', <String, Object>{
        'bytes': bytes,
        'target': target.channelValue,
      });
      await preference.setString(
        preference.Preference.classtableWallpaperLastDate,
        _todayKey(),
      );
      log.info(
        '[ClasstableWallpaper] Wallpaper updated '
        '(${bytes.length} bytes, target=${target.name}).',
      );
    } finally {
      state.dispose();
    }
  }
}

/// 壁纸画布：整屏纯色底，课表放在中下方，顶部给锁屏时钟留白。
class ClasstableWallpaperCard extends StatelessWidget {
  const ClasstableWallpaperCard({
    super.key,
    required this.state,
    required this.size,
  });

  final ClasstableWidgetState state;

  /// 画布的逻辑尺寸（竖屏的宽高）。
  final Size size;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    const double horizontalPadding = 16;
    return Container(
      width: size.width,
      height: size.height,
      color: theme.colorScheme.surface,
      child: Column(
        children: <Widget>[
          const Spacer(flex: 3),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: horizontalPadding,
            ),
            child: ClasstableExportCard(
              state: state,
              weekIndex: state.chosenWeek,
              width: size.width - horizontalPadding * 2,
            ),
          ),
          const Spacer(flex: 2),
        ],
      ),
    );
  }
}
