import 'dart:isolate';

/// Runs CPU-intensive document parsing off the UI thread to maintain
/// smooth 60/120fps scrolling and animations.
Future<T> runInBackground<T>(T Function() computation) {
  return Isolate.run(computation);
}
