import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:todoz/main.dart';
import 'package:todoz/screens/vault_selection_screen.dart';

void main() {
  testWidgets('boots to the vault picker when no vault is configured',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ListodoApp());
    await tester.pump(); // let _boot() finish

    expect(find.byType(VaultSelectionScreen), findsOneWidget);
    expect(find.text('Listodo'), findsWidgets);
    expect(find.text('Choose vault folder'), findsOneWidget);
  });

  testWidgets('boots straight to the todo list for an existing vault',
      (tester) async {
    final vault = Directory.systemTemp.createTempSync('listodo-wtest-');
    Directory('${vault.path}/Todoz/todos').createSync(recursive: true);
    File('${vault.path}/Todoz/todos/seeded-task-abc123.md').writeAsStringSync(
      '---\nid: abc123\ntitle: Seeded task\ncategory: ""\ndue: ""\n'
      'completed: false\ncreated: 2026-10-31T10:00:00.000\n'
      'updated: 2026-10-31T10:00:00.000\n---\n',
    );

    SharedPreferences.setMockInitialValues({'vault_path': vault.path});
    await tester.pumpWidget(const ListodoApp());
    // pumpAndSettle would never settle: the repo keeps a 2s poll timer.
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Seeded task'), findsOneWidget);
    expect(find.text('New task'), findsWidgets);
    vault.deleteSync(recursive: true);
  });
}
