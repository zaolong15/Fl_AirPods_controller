import 'package:flutter/material.dart';

import '../ui/app_view_model.dart';
import '../ui/glass/liquid_glass.dart';
import '../ui/shell/dashboard_shell.dart';
import '../ui/theme/app_theme.dart';

/// Root widget: rebuilds [MaterialApp] only when the effective theme seed,
/// appearance mode or reduce-motion preference changes so frequent state
/// updates (battery, logs, media position) do not reconstruct the theme;
/// [DashboardShell] listens to the view model independently.
class PodsBridgeApp extends StatefulWidget {
  const PodsBridgeApp({super.key, required this.viewModel});

  final AppViewModel viewModel;

  @override
  State<PodsBridgeApp> createState() => _PodsBridgeAppState();
}

class _PodsBridgeAppState extends State<PodsBridgeApp> {
  int? _seed;
  ThemeMode _themeMode = ThemeMode.system;
  bool _reduceMotion = false;
  int _glassPercent = 100;
  bool _liveBackdrop = true;

  @override
  void initState() {
    super.initState();
    _syncFromViewModel();
    widget.viewModel.addListener(_onViewModelChanged);
  }

  @override
  void didUpdateWidget(covariant PodsBridgeApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.viewModel, widget.viewModel)) {
      oldWidget.viewModel.removeListener(_onViewModelChanged);
      widget.viewModel.addListener(_onViewModelChanged);
      _syncFromViewModel();
    }
  }

  @override
  void dispose() {
    widget.viewModel.removeListener(_onViewModelChanged);
    super.dispose();
  }

  void _syncFromViewModel() {
    final AppViewModel vm = widget.viewModel;
    _seed = vm.effectiveSeedArgb;
    _themeMode = vm.themeMode;
    _reduceMotion = vm.reduceMotion;
    _glassPercent = vm.glassRefractionPercent;
    _liveBackdrop = vm.liveGlassBackdrop;
  }

  void _onViewModelChanged() {
    final AppViewModel vm = widget.viewModel;
    final int? seed = vm.effectiveSeedArgb;
    final ThemeMode mode = vm.themeMode;
    final bool reduce = vm.reduceMotion;
    final int glassPercent = vm.glassRefractionPercent;
    final bool liveBackdrop = vm.liveGlassBackdrop;
    if ((seed != _seed ||
            mode != _themeMode ||
            reduce != _reduceMotion ||
            glassPercent != _glassPercent ||
            liveBackdrop != _liveBackdrop) &&
        mounted) {
      setState(() {
        _seed = seed;
        _themeMode = mode;
        _reduceMotion = reduce;
        _glassPercent = glassPercent;
        _liveBackdrop = liveBackdrop;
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
      themeMode: _themeMode,
      themeAnimationDuration:
          _reduceMotion ? Duration.zero : const Duration(milliseconds: 420),
      themeAnimationCurve: Curves.easeOutCubic,
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData data = MediaQuery.of(context);
        return MediaQuery(
          data: data.copyWith(
            disableAnimations: data.disableAnimations || _reduceMotion,
          ),
          child: LiquidGlassConfig(
            refractionScale: _glassPercent / 100.0,
            liveBackdrop: _liveBackdrop,
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: DashboardShell(viewModel: widget.viewModel),
    );
  }
}
