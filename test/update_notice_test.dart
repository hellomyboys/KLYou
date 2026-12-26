// 更新提示版本比较逻辑测试（对照旧版 XDYou 的 isNewVersionAvaliable 语义）
import 'package:flutter_test/flutter_test.dart';
import 'package:watermeter/controller/update_notice_controller.dart';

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
}
