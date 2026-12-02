import 'dart:isolate';

Future<T> runKdfComputation<T>(Future<T> Function() computation, bool useIsolate) {
  if (useIsolate) {
    return Isolate.run(computation);
  }
  return computation();
}
