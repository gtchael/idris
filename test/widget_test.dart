import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:idris/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('Idris launches straight into OmniSearch workspace with zero auth',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: IdrisApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Deep-Dive Universal Reverse Search'), findsOneWidget);
    expect(find.text('Describe It'), findsOneWidget);
    expect(find.text('PDF / Doc'), findsWidgets);
    expect(find.text('Deep Dive'), findsOneWidget);
  });
}
