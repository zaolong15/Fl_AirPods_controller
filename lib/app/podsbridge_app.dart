import 'package:flutter/material.dart';

import '../ui/shell/dashboard_shell.dart';
import '../ui/theme/app_theme.dart';

class PodsBridgeApp extends StatelessWidget {
  const PodsBridgeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PodsBridge',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: const DashboardShell(),
    );
  }
}
