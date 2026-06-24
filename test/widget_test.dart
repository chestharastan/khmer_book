import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:book/main.dart';

void main() {
  testWidgets('Book app builds', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const BookApp());

    expect(find.byType(BookApp), findsOneWidget);
  });
}
