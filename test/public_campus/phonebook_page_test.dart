import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/features/public_campus/phonebook_page.dart';

void main() {
  testWidgets('PhonebookPage mounts cleanly', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: ThudoTheme.light(),
          home: const PhonebookPage(),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('电话'), findsWidgets);
  });
}
