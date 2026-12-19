import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/app/podsbridge_app.dart';

void main() {
  testWidgets('dashboard renders card sections and switches tabs', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const PodsBridgeApp());

    expect(find.text('PodsBridge'), findsOneWidget);
    expect(find.text('设备概览'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    await tester.tap(find.text('音效'));
    await tester.pumpAndSettle();
    expect(find.text('均衡器与音效'), findsOneWidget);

    await tester.tap(find.text('头部'));
    await tester.pumpAndSettle();
    expect(find.text('头部传感器'), findsOneWidget);

    await tester.tap(find.text('诊断'));
    await tester.pumpAndSettle();
    expect(find.text('连接日志'), findsOneWidget);

    await tester.tap(find.text('控制'));
    await tester.pumpAndSettle();
    expect(find.text('快速状态'), findsOneWidget);
  });
}
