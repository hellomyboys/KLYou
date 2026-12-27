// 新版本弹窗测试：跨多个版本按版本分节展示，更早版本折叠成一句
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:watermeter/controller/update_notice_controller.dart';
import 'package:watermeter/page/setting/dialogs/update_dialog.dart';

void main() {
  testWidgets('跨版本弹窗按版本分节展示并折叠更早版本', (tester) async {
    const info = UpdateNoticeInfo(
      code: '1.1.7',
      sections: [
        UpdateSection(code: '1.1.7', updates: ['新增 G']),
        UpdateSection(code: '1.1.6', updates: ['修复 F', '优化 E']),
        UpdateSection(code: '1.1.5', updates: ['调整 D']),
      ],
      olderSkipped: 2,
      downloadUrl: 'https://pan.quark.cn/s/820c73744d41',
      source: 'github',
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: UpdateDialog(updateMessage: info)),
      ),
    );

    expect(find.text('新版本发布'), findsOneWidget);
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join('\n');
    expect(texts, contains('版本 1.1.7 新增内容：\n1.新增 G'));
    expect(texts, contains('版本 1.1.6 新增内容：\n1.修复 F\n2.优化 E'));
    expect(texts, contains('版本 1.1.5 新增内容：\n1.调整 D'));
    // 从新到旧排序
    expect(
      texts.indexOf('版本 1.1.7'),
      lessThan(texts.indexOf('版本 1.1.6')),
    );
    expect(
      texts.indexOf('版本 1.1.6'),
      lessThan(texts.indexOf('版本 1.1.5')),
    );
    expect(texts, contains('（以及更早的 2 个版本改进）'));
    expect(find.text('暂不更新'), findsOneWidget);
    expect(find.text('下载安装包'), findsOneWidget);
  });
}
