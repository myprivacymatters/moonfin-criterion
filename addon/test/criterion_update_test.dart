import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/criterion/criterion_update.dart';
import 'package:moonfin/data/services/app_update_service.dart';
import 'package:moonfin/l10n/app_localizations.dart';
import 'package:moonfin/ui/widgets/app_update_banner.dart';
import 'package:moonfin/ui/widgets/status_banner_pill.dart';

void main() {
  testWidgets('an update is offered again each time the app is opened', (
    tester,
  ) async {
    var checks = 0;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: AppUpdateBanner(
            checkForUpdate: () async {
              checks++;
              return DesktopUpdateInfo(
                version: '9.9.9',
                downloadUri: Uri.parse('https://example.invalid/a.apk'),
                releaseNotesUrl: 'https://example.invalid/notes',
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(StatusBannerPill), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.byType(StatusBannerPill), findsNothing);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(checks, 2);
    expect(find.byType(StatusBannerPill), findsOneWidget);

    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('a TV is not asked while signing in or playing', () {
    expect(mayAskOn('/'), isFalse);
    expect(mayAskOn('/player/video'), isFalse);
    expect(mayAskOn('/home'), isTrue);
  });
}
