import 'dart:async';

import 'package:todoz/widgets/task_card.dart';

/// Shared test setup: the overdue glare repeats forever, which would never
/// let `pumpAndSettle` finish; the glare tests switch it back on.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  OverdueGlare.enabled = false;
  await testMain();
}
