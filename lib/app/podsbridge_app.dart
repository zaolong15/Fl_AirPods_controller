import 'package:flutter/material.dart';

import '../ui/app_view_model.dart';
import '../ui/shell/dashboard_shell.dart';
import '../ui/theme/app_theme.dart';

class PodsBridgeApp extends StatelessWidget {
  const PodsBridgeApp({super.key, required this.viewModel});

  final AppViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (BuildContext context, Widget? _) {
        final int? seed = viewModel.seedArgb;
        return MaterialApp(
          title: 'PodsBridge',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightFromSeed(seed),
          darkTheme: AppTheme.darkFromSeed(seed),
          themeMode: ThemeMode.system,
          themeAnimationDuration: const Duration(milliseconds: 650),
          themeAnimationCurve: Curves.linear,
          home: DashboardShell(viewModel: viewModel),
        );
      },
    );
  }
}
