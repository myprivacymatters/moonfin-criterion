import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/models/aggregated_item.dart';
import '../data/services/media_server_client_factory.dart';
import '../ui/widgets/image_source.dart';
import '../util/platform_detection.dart';
import 'criterion_cover_picker.dart';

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

/// The top of a movie page, title to ratings, with the film's cover beside it:
/// on the right on a phone, on the left on a TV. A film outside the collection
/// shows its poster. Anything but a movie keeps the plain column Moonfin draws.
Widget withCriterionCover(
  AggregatedItem item, {
  required bool landscape,
  required List<Widget> children,
}) {
  final column = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: children,
  );
  if (item.type != 'Movie') return column;
  final base = _serverUrl(item);
  if (base == null) return column;

  ImageProvider? poster, fullPoster;
  final tag = item.primaryImageTag;
  if (tag != null) {
    try {
      final client = GetIt.instance<MediaServerClientFactory>()
          .clientForServerOrActive(item.serverId);
      poster = offlineAwareImageProvider(
        client.imageApi.getPrimaryImageUrl(item.id, maxHeight: 600, tag: tag),
      );
      fullPoster = offlineAwareImageProvider(
        client.imageApi.getPrimaryImageUrl(item.id, tag: tag),
      );
    } catch (_) {}
  }
  if (!isCriterion(item)) {
    if (poster == null) return column;
    return CriterionCoverLayout(
      landscape: landscape,
      cover: poster,
      fullCover: fullPoster,
      child: column,
    );
  }
  return ValueListenableBuilder<int>(
    valueListenable: coverChanges,
    builder: (_, changes, child) {
      // A new address after a change, so no saved copy of the old cover shows.
      final cover =
          '$base/CriterionBadge/Cover/${item.id}?tag=${tag ?? ''}'
          '${changes == 0 ? '' : '&changed=$_started-$changes'}';
      return CriterionCoverLayout(
        landscape: landscape,
        cover: offlineAwareImageProvider(cover, maxWidth: 480),
        poster: poster,
        fullCover: offlineAwareImageProvider(cover),
        fullPoster: fullPoster,
        onHold: canChangeCovers()
            ? (context) => showCoverMenu(context, item)
            : null,
        child: child!,
      );
    },
    child: column,
  );
}

final _started = DateTime.now().millisecondsSinceEpoch;

/// [child] with a cover beside it. Shows [poster] when there is no [cover],
/// and nothing when there is neither.
class CriterionCoverLayout extends StatelessWidget {
  const CriterionCoverLayout({
    super.key,
    required this.landscape,
    required this.cover,
    required this.child,
    this.poster,
    this.fullCover,
    this.fullPoster,
    this.onHold,
  });

  final bool landscape;
  final ImageProvider cover;
  final ImageProvider? poster;

  /// The same pictures at full size, for the viewer a tap opens.
  final ImageProvider? fullCover, fullPoster;
  /// What a long press on the cover does.
  final void Function(BuildContext context)? onHold;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Leave the title and the date line the room they need.
        final room = constraints.hasBoundedWidth ? constraints.maxWidth : 380.0;
        final width = (room * 0.3).clamp(84.0, landscape ? 120.0 : 132.0);
        final art = SizedBox(
          width: width,
          height: width * 1.5,
          child: Align(
            alignment: landscape ? Alignment.topLeft : Alignment.topRight,
            child: PlatformDetection.isTV
                ? _either(cover, poster)
                : GestureDetector(
                    onTap: () => _openFullSize(context),
                    onLongPress: switch (onHold) {
                      final hold? => () => hold(context),
                      null => null,
                    },
                    child: _either(cover, poster),
                  ),
          ),
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: landscape
              ? [art, const SizedBox(width: 20), Flexible(child: child)]
              : [
                  Expanded(child: child),
                  const SizedBox(width: 12),
                  art,
                ],
        );
      },
    );
  }

  void _openFullSize(BuildContext context) {
    unawaited(
      showGeneralDialog<void>(
        context: context,
        useRootNavigator: true,
        barrierDismissible: true,
        barrierLabel: MaterialLocalizations.of(
          context,
        ).modalBarrierDismissLabel,
        barrierColor: Colors.black.withValues(alpha: 0.94),
        transitionDuration: const Duration(milliseconds: 180),
        transitionBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        pageBuilder: (viewer, _, _) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(viewer).pop(),
          child: InteractiveViewer(
            maxScale: 5,
            child: SafeArea(
              minimum: const EdgeInsets.all(12),
              child: SizedBox.expand(
                child: Center(
                  child: _either(fullCover ?? cover, fullPoster ?? poster),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _either(ImageProvider first, ImageProvider? second) => _picture(
    first,
    () => second == null
        ? const SizedBox.shrink()
        : _picture(second, () => const SizedBox.shrink()),
  );

  Widget _picture(ImageProvider image, Widget Function() otherwise) => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: Image(
      image: image,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => otherwise(),
    ),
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
