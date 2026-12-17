// This is a basic Flutter widget test.

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:bidlive/domain/entities/user_entity.dart';
import 'package:bidlive/presentation/providers/app_providers.dart';
import 'package:bidlive/main.dart';

void main() {
  testWidgets('App load smoke test redirects to Login when signed out',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authStateProvider.overrideWith((ref) => Stream<UserEntity?>.value(null)),
          currentUserProvider
              .overrideWith((ref) => Stream<UserEntity?>.value(null)),
        ],
        child: const BidLiveApp(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('BidLive'), findsOneWidget);
  });
}
