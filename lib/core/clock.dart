/// Clock port: milliseconds since the Unix epoch, matching
/// `System.currentTimeMillis()` used throughout the legacy code.
typedef ClockMs = int Function();

int systemClockMs() => DateTime.now().millisecondsSinceEpoch;
