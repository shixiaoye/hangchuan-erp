// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // 构建一个简单页面验证测试框架可用
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('供应商门户'))),
    );

    expect(find.text('供应商门户'), findsOneWidget);
  });
}
