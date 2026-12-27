// 更新提示逻辑测试：版本比较 + 跨多个版本的更新说明聚合
import 'package:flutter_test/flutter_test.dart';
import 'package:watermeter/controller/update_notice_controller.dart';

UpdateSection sec(String code, List<String> items) =>
    UpdateSection(code: code, updates: items);

void main() {
  group('UpdateNoticeController.compareVersion', () {
    test('线上版本更高 -> 有新版本', () {
      expect(
        UpdateNoticeController.compareVersion(remote: '1.1.2', local: '1.1.1'),
        isTrue,
      );
      expect(
        UpdateNoticeController.compareVersion(remote: '1.10.0', local: '1.9.9'),
        isTrue,
      );
      expect(
        UpdateNoticeController.compareVersion(remote: '2.0.0', local: '1.9.9'),
        isTrue,
      );
    });

    test('版本相同 -> 已是最新', () {
      expect(
        UpdateNoticeController.compareVersion(remote: '1.1.4', local: '1.1.4'),
        isFalse,
      );
    });

    test('本地版本更高 -> 测试版（null）', () {
      expect(
        UpdateNoticeController.compareVersion(remote: '1.1.1', local: '1.1.4'),
        isNull,
      );
      expect(
        UpdateNoticeController.compareVersion(remote: '1.9.0', local: '1.10.0'),
        isNull,
      );
    });
  });

  group('UpdateNoticeController.aggregateReleases 跨版本合并', () {
    final releases = [
      sec('1.1.4', ['修复 A', '优化 B']),
      sec('1.1.5', ['新增 C']),
      sec('1.1.3', ['更早的 D']),
    ];

    test('本地 1.1.3：合并 1.1.5 与 1.1.4 两节，从新到旧', () {
      final agg = UpdateNoticeController.aggregateReleases(
        releases: releases,
        localVersion: '1.1.3',
      );
      expect(agg.sections.map((s) => s.code).toList(), ['1.1.5', '1.1.4']);
      expect(agg.sections[0].updates, ['新增 C']);
      expect(agg.sections[1].updates, ['修复 A', '优化 B']);
      expect(agg.olderSkipped, 0);
    });

    test('本地 1.1.4：只显示 1.1.5 一节', () {
      final agg = UpdateNoticeController.aggregateReleases(
        releases: releases,
        localVersion: '1.1.4',
      );
      expect(agg.sections.map((s) => s.code).toList(), ['1.1.5']);
    });

    test('本地 1.1.5：没有比本机新的版本', () {
      final agg = UpdateNoticeController.aggregateReleases(
        releases: releases,
        localVersion: '1.1.5',
      );
      expect(agg.sections, isEmpty);
      expect(agg.olderSkipped, 0);
    });

    test('跨 4 个版本：只展开最近 3 个，更早的折叠计数', () {
      final agg = UpdateNoticeController.aggregateReleases(
        releases: [
          sec('1.1.4', ['d']),
          sec('1.1.5', ['e']),
          sec('1.1.6', ['f']),
          sec('1.1.7', ['g']),
        ],
        localVersion: '1.1.3',
      );
      expect(agg.sections.map((s) => s.code).toList(), ['1.1.7', '1.1.6', '1.1.5']);
      expect(agg.olderSkipped, 1);
    });

    test('乱序输入也能按版本从新到旧排好', () {
      final agg = UpdateNoticeController.aggregateReleases(
        releases: [sec('1.1.5', ['x']), sec('1.2.0', ['y']), sec('1.1.9', ['z'])],
        localVersion: '1.1.4',
      );
      expect(agg.sections.map((s) => s.code).toList(), ['1.2.0', '1.1.9', '1.1.5']);
    });
  });
}
