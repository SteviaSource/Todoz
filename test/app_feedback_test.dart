import 'package:flutter_test/flutter_test.dart';
import 'package:todoz/services/app_feedback.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AppFeedback triggers haptic methods without throwing', () {
    expect(() => AppFeedback.selection(), returnsNormally);
    expect(() => AppFeedback.light(), returnsNormally);
    expect(() => AppFeedback.medium(), returnsNormally);
    expect(() => AppFeedback.heavy(), returnsNormally);
  });
}
