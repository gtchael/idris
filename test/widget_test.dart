import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:idris/core/constants/provider_catalog.dart';
import 'package:idris/core/storage/secure_vault_service.dart';
import 'package:idris/presentation/screens/search_home_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('SearchHomeScreen renders without removed intro header',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SearchHomeScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Deep-Dive Universal'), findsNothing);
    expect(find.textContaining('Zero accounts'), findsNothing);
    expect(find.text('IDRIS'), findsOneWidget);
    expect(find.text('Describe It'), findsOneWidget);
    expect(find.text('PDF / Doc'), findsWidgets);
    expect(find.text('Deep Dive'), findsOneWidget);
  });

  test('SecureVaultService persists keyed providers and shares SerpApi key',
      () async {
    final vault = SecureVaultService();
    final keyedEntries =
        ProviderCatalog.entries.where((e) => e.requiresKey).toList();
    expect(keyedEntries.length, 11);

    await vault.setApiKey('serpapi_lens', 'test-serp-key');
    expect(await vault.getApiKey('serpapi_lens'), 'test-serp-key');
    expect(await vault.getApiKey('serpapi_reverse_image'), 'test-serp-key');
    expect(await vault.getApiKey('serpapi_yandex'), 'test-serp-key');
  });
}
