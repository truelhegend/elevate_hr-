import 'package:flutter_test/flutter_test.dart';

import 'package:elevate_hr/main.dart';

void main() {
  testWidgets('Startup error screen renders', (WidgetTester tester) async {
    await tester.pumpWidget(
      const StartupErrorApp(message: 'Supabase is not configured.'),
    );

    expect(find.text('Supabase is not configured.'), findsOneWidget);
    expect(find.byType(StartupErrorApp), findsOneWidget);
  });
}
