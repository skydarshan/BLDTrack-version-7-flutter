import 'dart:math';

/// Offline-safe id for DPR / task progress (§5.4): 8–64 chars, [A-Za-z0-9_-].
String newClientId() {
  final rand = Random.secure();
  final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return 'mob-$hex';
}