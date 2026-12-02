Future<T> runKdfComputation<T>(
  Future<T> Function() computation,
  bool useIsolate,
) async {
  // Yield one event loop tick so loading indicators render cleanly on Web.
  await Future<void>.delayed(Duration.zero);
  return computation();
}
