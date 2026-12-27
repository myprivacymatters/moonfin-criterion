import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';

import '../auth/repositories/user_repository.dart';
import '../data/models/aggregated_item.dart';
import '../data/services/media_server_client_factory.dart';

/// Goes up each time a cover changes, so open pages fetch the new one.
final coverChanges = ValueNotifier<int>(0);

/// Only an administrator may change what everyone else sees.
bool canChangeCovers() {
  try {
    return GetIt.instance<UserRepository>().currentUser?.isAdministrator ??
        false;
  } catch (_) {
    return false;
  }
}

/// The menu a long press on a cover opens.
Future<void> showCoverMenu(BuildContext context, AggregatedItem item) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final choice = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.add_photo_alternate_outlined),
            title: const Text('Choose a cover from this phone'),
            onTap: () => Navigator.of(sheet).pop('add'),
          ),
          ListTile(
            leading: const Icon(Icons.undo),
            title: const Text('Remove the cover I added'),
            onTap: () => Navigator.of(sheet).pop('remove'),
          ),
        ],
      ),
    ),
  );
  if (choice == null) return;

  void say(String text) => messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  try {
    if (choice == 'add') {
      final picked = await FilePicker.pickFiles(
        type: FileType.image,
        withData: true,
      );
      final file = picked?.files.firstOrNull;
      if (file == null) return;
      final path = file.path;
      final bytes =
          file.bytes ?? (path == null ? null : await File(path).readAsBytes());
      if (bytes == null) {
        say('That picture could not be opened.');
        return;
      }
      say('Sending the cover…');
      await _send(item, 'POST', bytes);
      say('Cover added. Other screens show it after a refresh.');
    } else {
      await _send(item, 'DELETE', null);
      say('Cover removed.');
    }
    coverChanges.value++;
  } on CoverProblem catch (e) {
    say(e.message);
  } catch (_) {
    say('Your server could not be reached. Nothing was changed.');
  }
}

/// Why the server turned a cover down, in words for the viewer.
class CoverProblem implements Exception {
  const CoverProblem(this.message);

  final String message;
}

@visibleForTesting
String coverProblem(int status, String answer) {
  final text = answer.trim();
  // The plugin explains itself in a plain sentence.
  if ((status == 400 || status == 404) &&
      text.isNotEmpty &&
      text.length < 200 &&
      !text.startsWith('<') &&
      !text.startsWith('{')) {
    return text.replaceAll('"', '');
  }
  return switch (status) {
    401 || 403 => 'Only an administrator can change covers.',
    404 || 405 => 'Update the Criterion Badge plugin on your server first.',
    413 => 'That picture is too large.',
    _ => 'The server answered $status. Nothing was changed.',
  };
}

Future<void> _send(AggregatedItem item, String method, Uint8List? body) async {
  final server = GetIt.instance<MediaServerClientFactory>()
      .clientForServerOrActive(item.serverId);
  final base = server.baseUrl.replaceFirst(RegExp(r'/+$'), '');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.openUrl(
      method,
      Uri.parse('$base/CriterionBadge/Cover/${item.id}'),
    );
    request.headers.set(
      HttpHeaders.authorizationHeader,
      'MediaBrowser Token="${server.accessToken ?? ''}"',
    );
    if (body != null) {
      request.headers.contentType = ContentType('application', 'octet-stream');
      request.contentLength = body.length;
      request.add(body);
    }
    final response = await request.close().timeout(const Duration(minutes: 2));
    final answer = String.fromCharCodes(
      await response.fold<List<int>>([], (all, part) => all..addAll(part)),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CoverProblem(coverProblem(response.statusCode, answer));
    }
  } finally {
    client.close(force: true);
  }
}
