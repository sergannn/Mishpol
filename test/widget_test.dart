import 'package:flutter_test/flutter_test.dart';

import 'package:glavstr/main.dart';

void main() {
  testWidgets('Mishpol app starts', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.text('Войти'), findsOneWidget);
  });
}
