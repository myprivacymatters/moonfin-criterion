import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/services/app_update_service.dart';
import '../ui/navigation/app_router.dart';
import '../ui/navigation/destinations.dart';
import '../ui/widgets/app_update_dialog.dart';

const _channel = MethodChannel('criterion/installer');

/// The update banner sits above the app's navigator, where no dialog can open.
/// This is the navigator's own context, or [fallback] when there is none.
BuildContext updateContext(BuildContext fallback) =>
    appRouter.routerDelegate.navigatorKey.currentContext ?? fallback;

/// Whether [path] is a page an update may interrupt: not the sign-in pages,
/// which are replaced as the app starts, and nothing that is playing.
@visibleForTesting
bool mayAskOn(String path) =>
    !Destinations.isSignedOutRoute(path) &&
    !path.startsWith('/player/') &&
    !path.startsWith('/game-player/') &&
    path != Destinations.liveTvPlayer;

bool _asking = false;

/// Asks about [update] on a TV, once a page is open that may be interrupted.
Future<void> askAboutUpdateOnTv(DesktopUpdateInfo update) async {
  if (_asking) return;
  _asking = true;
  try {
    for (var waited = 0; waited < 300; waited++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final path = appRouter.routerDelegate.currentConfiguration.uri.path;
      final context = appRouter.routerDelegate.navigatorKey.currentContext;
      if (context == null || !context.mounted || !mayAskOn(path)) continue;
      await showAppUpdateDialog(context, update);
      return;
    }
  } finally {
    _asking = false;
  }
}

bool _installing = false;

/// Downloads the new version and hands it to Android to install, on phones and
/// TVs alike. Android only accepts it when it carries this app's own signature.
Future<void> installCriterionUpdate(
  BuildContext context,
  DesktopUpdateInfo update,
) async {
  if (!Platform.isAndroid ||
      !update.downloadUri.path.toLowerCase().endsWith('.apk')) {
    await launchUrl(update.downloadUri, mode: LaunchMode.externalApplication);
    return;
  }

  if (_installing) return;
  _installing = true;
  try {
    await _downloadAndInstall(context, update);
  } finally {
    _installing = false;
  }
}

Future<void> _downloadAndInstall(
  BuildContext context,
  DesktopUpdateInfo update,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final progress = ValueNotifier<double?>(null);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text('Updating to ${update.version}'),
          content: ValueListenableBuilder<double?>(
            valueListenable: progress,
            builder: (_, value, _) => LinearProgressIndicator(value: value),
          ),
        ),
      ),
    ),
  );

  String? problem;
  try {
    final file = File(
      '${(await getTemporaryDirectory()).path}/criterion-update.apk',
    );
    await _download(update.downloadUri, file, progress);
    await _channel.invokeMethod<void>('install', {'path': file.path});
  } catch (e) {
    problem = '$e';
  }

  if (navigator.mounted) navigator.pop();
  if (problem != null) {
    messenger?.showSnackBar(
      SnackBar(content: Text('The update did not finish: $problem')),
    );
  }
}

Future<void> _download(
  Uri from,
  File to,
  ValueNotifier<double?> progress,
) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final response = await (await client.getUrl(from)).close();
    if (response.statusCode != 200) {
      throw HttpException('the download answered ${response.statusCode}');
    }
    final total = response.contentLength;
    var got = 0;
    final sink = to.openWrite();
    try {
      await for (final chunk in response.timeout(const Duration(seconds: 60))) {
        sink.add(chunk);
        got += chunk.length;
        if (total > 0) progress.value = got / total;
      }
    } finally {
      await sink.close();
    }
    if (total > 0 && got != total) {
      throw const HttpException('the download was cut short');
    }
  } finally {
    client.close(force: true);
  }
}
