/// Shared types for the Dart differential adapter registry.
typedef JsonMap = Map<String, Object?>;

typedef CommandHandler = JsonMap Function(JsonMap input, JsonMap prefs);

class DiffAdapterRegistry {
  final Map<String, CommandHandler> _handlers = <String, CommandHandler>{};

  void register(String command, CommandHandler handler) {
    _handlers[command] = handler;
  }

  CommandHandler? handlerFor(String command) => _handlers[command];

  Set<String> get commands => _handlers.keys.toSet();
}
