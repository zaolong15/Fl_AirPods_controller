import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:podsbridge/core/aap/aap_protocol.dart';
import 'package:podsbridge/ui/theme/app_theme.dart';
import 'package:podsbridge/ui/widgets/battery_bar.dart';
import 'package:podsbridge/ui/widgets/info_banner.dart';
import 'package:podsbridge/ui/widgets/labeled_slider.dart';
import 'package:podsbridge/ui/widgets/mode_chip.dart';
import 'package:podsbridge/ui/widgets/progress_ring.dart';
import 'package:podsbridge/ui/widgets/section_card.dart';
import 'package:podsbridge/ui/widgets/toggle_row.dart';

void main() {
  testWidgets('LabeledSlider commits on release and resets on external change',
      (
    WidgetTester tester,
  ) async {
    final List<int> commits = <int>[];
    int external = 20;
    late StateSetter hostSetState;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) {
                hostSetState = setState;
                return LabeledSlider(
                  label: '增音',
                  value: external,
                  onCommit: commits.add,
                );
              },
            ),
          ),
        ),
      ),
    );

    expect(find.text('增音：20'), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(commits, isNotEmpty);
    expect(commits.last, isNot(20));
    expect(find.text('增音：20'), findsNothing);

    hostSetState(() {
      external = 80;
    });
    await tester.pumpAndSettle();
    expect(find.text('增音：80'), findsOneWidget);
  });

  testWidgets('LabeledSlider is inert when disabled', (
    WidgetTester tester,
  ) async {
    final List<int> commits = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: LabeledSlider(
              label: '音调',
              value: 50,
              enabled: false,
              onCommit: commits.add,
            ),
          ),
        ),
      ),
    );
    expect(find.text('音调：50'), findsOneWidget);
    final Slider slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.onChanged, isNull);
    expect(slider.onChangeEnd, isNull);
    expect(commits, isEmpty);
  });

  testWidgets('BatteryBar shows charging suffix and missing value', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                BatteryBar(
                  label: '左',
                  battery: Battery(42, Charge.charging),
                ),
                BatteryBar(
                  label: '右',
                  battery: Battery(10, Charge.discharging),
                ),
                BatteryBar(label: '盒', battery: null),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('42% ⚡'), findsOneWidget);
    expect(find.text('10%'), findsOneWidget);
    expect(find.text('--'), findsOneWidget);
  });

  testWidgets('ToggleRow invokes onChanged from the row', (
    WidgetTester tester,
  ) async {
    bool? changed;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: ToggleRow(
            title: '测试开关',
            value: false,
            onChanged: (bool value) {
              changed = value;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('测试开关'));
    await tester.pumpAndSettle();
    expect(changed, isTrue);
  });

  testWidgets('ModeChip disables ChoiceChip when not interactive', (
    WidgetTester tester,
  ) async {
    bool tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Wrap(
            children: <Widget>[
              ModeChip(
                label: '降噪',
                selected: false,
                onSelected: () {
                  tapped = true;
                },
              ),
              ModeChip(
                label: '关闭',
                selected: false,
                enabled: false,
                onSelected: () {},
              ),
            ],
          ),
        ),
      ),
    );
    final List<ChoiceChip> chips =
        tester.widgetList<ChoiceChip>(find.byType(ChoiceChip)).toList();
    expect(chips[0].onSelected, isNotNull);
    expect(chips[1].onSelected, isNull);

    await tester.tap(find.text('降噪'));
    await tester.pumpAndSettle();
    expect(tapped, isTrue);
  });

  testWidgets('SectionCard, InfoBanner and ProgressRing render', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              children: <Widget>[
                SectionCard(
                  title: '卡片',
                  icon: Icons.info_outline,
                  child: InfoBanner(
                    title: '提示',
                    message: '说明文字',
                    tone: InfoBannerTone.warning,
                  ),
                ),
                SizedBox(height: 12),
                ProgressRing(progress: 0.5, child: Text('播放')),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('卡片'), findsOneWidget);
    expect(find.text('提示'), findsOneWidget);
    expect(find.text('说明文字'), findsOneWidget);
    expect(find.text('播放'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
