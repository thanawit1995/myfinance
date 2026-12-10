import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/sync/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('currentUserProvider reactivity to authStateProvider', () {
    test('updates immediately on signedIn and signedOut without recreating container', () async {
      final controller = StreamController<AuthState>.broadcast();
      addTearDown(controller.close);

      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((ref) => controller.stream),
        ],
      );
      addTearDown(container.dispose);

      // Keep provider listened as UI widgets do via ref.watch
      final sub = container.listen<User?>(currentUserProvider, (_, _) {});
      addTearDown(sub.close);

      controller.add(const AuthState(AuthChangeEvent.initialSession, null));
      await pumpEventQueue();
      expect(container.read(currentUserProvider), isNull);

      const testUser = User(
        id: 'user-123',
        appMetadata: {},
        userMetadata: {'email': 'test@example.com'},
        aud: 'authenticated',
        createdAt: '2026-12-10T00:00:00Z',
        email: 'test@example.com',
      );
      final testSession = Session(
        accessToken: 'token-abc',
        tokenType: 'bearer',
        user: testUser,
      );

      controller.add(AuthState(AuthChangeEvent.signedIn, testSession));
      await pumpEventQueue();
      expect(container.read(currentUserProvider)?.id, equals('user-123'));
      expect(container.read(currentUserProvider)?.email, equals('test@example.com'));

      controller.add(const AuthState(AuthChangeEvent.signedOut, null));
      await pumpEventQueue();
      expect(container.read(currentUserProvider), isNull);
    });
  });
}
