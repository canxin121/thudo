import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:thudo/core/core.dart';
import 'package:thudo/data/app_storage_layout.dart';
import 'package:thudo/features/auth/login_page.dart';
import 'package:thudo/state/thukit_client_provider.dart';
import 'package:thukit/core.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: ThudoTheme.light(),
    home: FTheme(
      data: FTheme.neutral.light.touch,
      platform: .android,
      child: child,
    ),
  );
}

void main() {
  testWidgets(
    'LoginPage preserves username and password when initialUsername transitions back to null after a failed login',
    (tester) async {
      String? currentInitialUsername;
      String? currentError;
      bool isSubmitting = false;
      late StateSetter hostSetState;

      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) {
              hostSetState = setState;
              return LoginPage(
                initialUsername: currentInitialUsername,
                errorMessage: currentError,
                isSubmitting: isSubmitting,
                onSubmit: (username, password, _, _, _, _) async {
                  // Simulate CampusAuthController.login() setting authenticating
                  // with username, then failing and returning signedOut with null username.
                  setState(() {
                    currentInitialUsername = username;
                    isSubmitting = true;
                    currentError = null;
                  });
                  await Future<void>.delayed(Duration.zero);
                  setState(() {
                    currentInitialUsername = null;
                    isSubmitting = false;
                    currentError = '统一认证网络连接失败，请稍后重试';
                  });
                },
              );
            },
          ),
        ),
      );

      final usernameFinder = find.byKey(const ValueKey('login-username-field'));
      final passwordFinder = find.byKey(const ValueKey('login-password-field'));

      await tester.enterText(usernameFinder, '2024000001');
      await tester.enterText(passwordFinder, 'my-secret-pass');
      await tester.pumpAndSettle();

      final submitButton = find.byKey(const ValueKey('login-campus-submit'));
      await tester.ensureVisible(submitButton);
      await tester.tap(submitButton);
      await tester.pumpAndSettle();

      // Username must NOT be cleared when initialUsername transitions '2024000001' -> null.
      expect(find.text('2024000001'), findsOneWidget);
      // Error banner is displayed.
      expect(
        find.byKey(const ValueKey('login-error-message')),
        findsOneWidget,
      );
      expect(find.text('统一认证网络连接失败，请稍后重试'), findsOneWidget);

      // Even if initialUsername reverts to a different non-empty account
      // (e.g., an older expired session), non-empty user input must not be overwritten.
      hostSetState(() {
        currentInitialUsername = '2023999999';
      });
      await tester.pumpAndSettle();
      expect(find.text('2024000001'), findsOneWidget);
      expect(find.text('2023999999'), findsNothing);

      // When the username field is empty, a new non-empty prefill still populates it.
      await tester.enterText(usernameFinder, '');
      await tester.pumpAndSettle();
      hostSetState(() {
        currentInitialUsername = '2025000002';
      });
      await tester.pumpAndSettle();
      expect(find.text('2025000002'), findsOneWidget);
    },
  );

  test(
    'AppStorageLayout.resolveRustApplicationDataDir returns null on Android so SDK uses writable AppStorageLayout paths',
    () async {
      // Android Zygote commonly sets HOME=/ or HOME=/data; must never resolve to /files/THUdo.
      expect(
        AppStorageLayout.resolveRustApplicationDataDir(
          operatingSystem: 'android',
          environment: const {'HOME': '/'},
        ),
        isNull,
      );
      expect(
        AppStorageLayout.resolveRustApplicationDataDir(
          operatingSystem: 'android',
          environment: const {'HOME': '/data'},
        ),
        isNull,
      );
      // Explicit THUDO_SESSION_DIR override is still respected.
      expect(
        AppStorageLayout.resolveRustApplicationDataDir(
          operatingSystem: 'android',
          environment: const {
            'HOME': '/',
            'THUDO_SESSION_DIR': '/data/user/0/io.github.canxin121.thudo/files/custom',
          },
        )?.path,
        '/data/user/0/io.github.canxin121.thudo/files/custom',
      );

      // Other platforms continue resolving their expected shared Rust directories.
      expect(
        AppStorageLayout.resolveRustApplicationDataDir(
          operatingSystem: 'macos',
          environment: const {'HOME': '/Users/tester'},
        )?.path,
        '/Users/tester/Library/Containers/io.github.canxin121.thudo/Data/Library/Application Support/THUdo',
      );
      expect(
        AppStorageLayout.resolveRustApplicationDataDir(
          operatingSystem: 'ios',
          environment: const {'HOME': '/var/mobile/Containers/Data/Application/UUID'},
        )?.path,
        '/var/mobile/Containers/Data/Application/UUID/Library/Application Support/THUdo',
      );

      final tempDir = await Directory.systemTemp.createTemp('thudo_android_layout_');
      addTearDown(() => tempDir.delete(recursive: true));
      final layout = AppStorageLayout(tempDir);

      final androidRustDir = AppStorageLayout.resolveRustApplicationDataDir(
        operatingSystem: 'android',
        environment: const {'HOME': '/'},
      );
      expect(androidRustDir, isNull);

      final identityPersistence = resolveSharedIdentitySessionPersistence(
        layout,
        rustSessionDirectory: androidRustDir,
      );
      final cachePersistence = resolveSharedServiceCachePersistence(
        layout,
        rustSessionDirectory: androidRustDir,
      );
      // On Android (null rustSessionDirectory), falls back to writable layout dirs.
      expect(identityPersistence, isNotNull);
      expect(cachePersistence, isA<DirectoryClientCachePersistence>());
    },
  );

  test('Android main manifest explicitly declares INTERNET permission', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml');
    expect(manifest.existsSync(), isTrue);
    final content = manifest.readAsStringSync();
    expect(
      content,
      contains('<uses-permission android:name="android.permission.INTERNET" />'),
    );
  });
}
