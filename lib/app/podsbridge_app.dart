import 'package:flutter/material.dart';

import '../ui/app_view_model.dart';
import '../ui/shell/dashboard_shell.dart';
import '../ui/theme/app_theme.dart';

/// Root widget: rebuilds [MaterialApp] only when the album seed changes so
/// frequent state updates (battery, logs, media position) do not reconstruct
/// the theme; [DashboardShell] listens to the view model independently.
class PodsBridgeApp extends StatefulWidget {
  const PodsBridgeApp({super.key, required this.viewModel});

  final AppViewModel viewModel;

  @override
  State<PodsBridgeApp> createState() => _PodsBridgeAppState();
}

class _PodsBridgeAppState extends State<PodsBridgeApp> {
  int? _seed;

  @override
  void initState() {
    super.initState();
    _seed = widget.viewModel.seedArgb;
    widget.viewModel.addListener(_onViewModelChanged);
  }

  @override
  void didUpdateWidget(covariant PodsBridgeApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.viewModel, widget.viewModel)) {
      oldWidget.viewModel.removeListener(_onViewModelChanged);
      widget.viewModel.addListener(_onViewModelChanged);
      _seed = widget.viewModel.seedArgb;
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onViewModelChanged);
    super.dispose();
  }

  void _onViewModelChanged() {
    final int? seed = widget.viewModel.seedArgb;
    if (seed != _seed && mounted) {
      setState(() {
        _seed = seed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final int? seed = _seed;
    return MaterialApp(
      title: 'PodsBridge',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightFromSeed(seed),
      darkTheme: AppTheme.darkFromSeed(seed),
      themeMode: ThemeMode.system,
      themeAnimationDuration: const Duration(milliseconds: 420),
      themeAnimationCurve: Curves.easeOutCubic,
      home: DashboardShell(viewModel: widget.viewModel),
    );
  }
}
