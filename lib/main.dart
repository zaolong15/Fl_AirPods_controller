import 'package:flutter/material.dart';

import 'app/pods_app_view_model.dart';
import 'app/podsbridge_app.dart';
import 'platform/android_platform_service.dart';
import 'ui/glass/glass_shader.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Preload the liquid glass runtime shader (no-op when the backend does not
  // support ImageFilter.shader; widgets then use the painted fallback).
  await GlassShaders.ensureLoaded();
  final PodsAppViewModel viewModel = PodsAppViewModel(AndroidPlatformService());
  await viewModel.preloadPersonalization();
  runApp(PodsBridgeApp(viewModel: viewModel));
}
