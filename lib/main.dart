import 'package:flutter/material.dart';

import 'app/pods_app_view_model.dart';
import 'app/podsbridge_app.dart';
import 'platform/android_platform_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final PodsAppViewModel viewModel = PodsAppViewModel(AndroidPlatformService());
  runApp(PodsBridgeApp(viewModel: viewModel));
}
