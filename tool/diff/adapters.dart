import 'aap_adapter.dart';
import 'ble_adapter.dart';
import 'effects_adapter.dart';
import 'gestures_adapter.dart';
import 'head_codec_adapter.dart';
import 'media_adapter.dart';
import 'proto_adapter.dart';
import 'registry.dart';

export 'registry.dart';

/// Builds the adapter registry used by `tool/diff_runner.dart`.
///
/// Module adapters are registered here as they are migrated. Commands without
/// an adapter are reported as pending by the runner.
DiffAdapterRegistry buildDiffAdapters() {
  final DiffAdapterRegistry registry = DiffAdapterRegistry();
  registerProtoAdapters(registry);
  registerHeadCodecAdapters(registry);
  registerAapAdapters(registry);
  registerGesturesAdapters(registry);
  registerEffectsAdapters(registry);
  registerBleAdapters(registry);
  registerMediaAdapters(registry);
  return registry;
}
