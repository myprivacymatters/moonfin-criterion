import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models/aggregated_item.dart';
import '../data/services/media_server_client_factory.dart';
import '../ui/widgets/image_source.dart';
import '../util/platform_detection.dart';

/// Whether the server lists [item] in the Criterion Collection. The Criterion
/// Badge plugin files its films under a genre and a tag of that name.
bool isCriterion(AggregatedItem item) {
  if (item.type != 'Movie') return false;
  final tags = item.rawData['Tags'];
  return [
    ...item.genres,
    if (tags is List) ...tags.map((t) => '$t'),
  ].any((name) => name.toLowerCase().contains('criterion'));
}

/// [ratings] with the logo to its right, for a Criterion film. Anything else
/// comes back untouched, so other pages look exactly like regular Moonfin.
Widget? withCriterionMark(AggregatedItem item, Widget? ratings) {
  if (!isCriterion(item)) return ratings;
  final base = _serverUrl(item);
  if (base == null) return ratings;
  final mark = CriterionMark(serverUrl: base, itemId: item.id);
  if (ratings == null) return mark;
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(child: ratings),
      const SizedBox(width: 12),
      mark,
    ],
  );
}

String? _serverUrl(AggregatedItem item) {
  try {
    final client = GetIt.instance<MediaServerClientFactory>()
        .clientForServerOrActive(item.serverId);
    final url = client.baseUrl;
    return url.endsWith('/') ? url.substring(0, url.length - 1) : url;
  } catch (_) {
    return null;
  }
}

/// The logo saved in the Criterion Badge plugin's settings, fetched from the
/// viewer's own server. A tap opens the film's page on criterion.com.
class CriterionMark extends StatelessWidget {
  const CriterionMark({
    super.key,
    required this.serverUrl,
    required this.itemId,
    this.image,
    this.openPage,
  });

  final String serverUrl;
  final String itemId;

  /// Stand-ins for tests.
  final ImageProvider? image;
  final Future<void> Function()? openPage;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context).width >= 700 ? 34.0 : 28.0;
    final logo = Image(
      image:
          image ?? offlineAwareImageProvider('$serverUrl/CriterionBadge/Logo'),
      height: size,
      width: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'The Criterion Collection',
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    // A remote has nothing to tap with, and most TVs have no browser.
    if (PlatformDetection.isTV) return logo;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => unawaited((openPage ?? _openPage)()),
      child: Padding(padding: const EdgeInsets.all(6), child: logo),
    );
  }

  Future<void> _openPage() async {
    final link = Uri.parse('$serverUrl/CriterionBadge/Film/$itemId');
    // Ask the server where the page is, so the browser goes straight there.
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(link)
        ..followRedirects = false;
      final response = await request.close().timeout(
        const Duration(seconds: 8),
      );
      await response.drain<void>();
      final page = response.headers.value(HttpHeaders.locationHeader);
      final uri = page == null ? null : Uri.tryParse(page);
      if (uri != null && uri.isScheme('https')) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      // Server out of reach: a tap that does nothing beats an error page.
    } finally {
      client.close(force: true);
    }
  }
}
