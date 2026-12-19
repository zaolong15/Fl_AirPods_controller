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
  return registry;
}
