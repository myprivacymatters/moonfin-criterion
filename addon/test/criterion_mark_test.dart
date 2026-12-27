import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin/criterion/criterion_cover_picker.dart';
import 'package:moonfin/criterion/criterion_mark.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:moonfin/data/services/media_server_client_factory.dart';
import 'package:server_core/server_core.dart';

/// A plain picture in the shape of a disc cover.
final _dot = MemoryImage(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAZAAAAH0AQAAAAA7oUYtAAAAZ0lEQVR42u3LsQ0AAAgDoO'
    'r/P+sNjiawU5OrjqIoiqIoiqIoiqIoiqIoiqIoiqIoiqIoiqIoiqIoiqIoiqIoiqIoiqIo'
    'iqIoiqIoiqIoiqIoiqIoiqIoiqIoiqIoiqIoiqIoiqI8KAs46wTnpIMRZAAAAABJRU5Erk'
    'Jggg==',
  ),
);

/// Tests don't decode pictures by themselves.
Future<void> _load(WidgetTester tester) async {
  await tester.runAsync(
    () => precacheImage(_dot, tester.element(find.byType(Image).first)),
  );
  await tester.pumpAndSettle();
}

AggregatedItem _item(Map<String, dynamic> data) =>
    AggregatedItem(id: 'a', serverId: 's', rawData: data);

class _Images extends Fake implements ImageApi {
  @override
  String getPrimaryImageUrl(
    String itemId, {
    int? maxWidth,
    int? maxHeight,
    String? tag,
  }) => 'http://server/$itemId?height=$maxHeight&tag=$tag';
}

class _Server extends Fake implements MediaServerClient {
  @override
  String get baseUrl => 'http://server';

  @override
  ImageApi get imageApi => _Images();
}

class _Servers extends Fake implements MediaServerClientFactory {
  @override
  MediaServerClient clientForServerOrActive(String? serverId) => _Server();
}

void main() {
  test('only Criterion movies count', () {
    expect(isCriterion(_item({'Type': 'Movie', 'Genres': ['Drama', 'Criterion Collection']})), isTrue);
    expect(isCriterion(_item({'Type': 'Movie', 'Tags': ['Criterion Collection']})), isTrue);
    expect(isCriterion(_item({'Type': 'Movie', 'Genres': ['Drama']})), isFalse);
    expect(isCriterion(_item({'Type': 'Series', 'Genres': ['Criterion Collection']})), isFalse);
  });

  test('other movies keep the ratings row as it was', () {
    const row = Text('ratings');
    expect(withCriterionMark(_item({'Type': 'Movie'}), row), same(row));
    expect(withCriterionMark(_item({'Type': 'Movie'}), null), isNull);
  });

  testWidgets('the mark opens the page when tapped', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: CriterionMark(
            serverUrl: 'http://server',
            itemId: 'a',
            image: _dot,
            openPage: () async => opened++,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(CriterionMark));
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });

  for (final (name, size, landscape) in [
    ('phone', const Size(411, 915), false),
    ('small phone', const Size(320, 640), false),
    ('TV', const Size(960, 540), true),
  ]) {
    testWidgets('cover and title fit side by side on a $name', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const title = Key('title');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CriterionCoverLayout(
                    landscape: landscape,
                    cover: _dot,
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(key: title, height: 64, width: 260),
                        Text('1999 · R · 1h 53m · Ends at 20:44'),
                        Text('Comedy · Drama · Fantasy'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await _load(tester);
      expect(tester.takeException(), isNull);
      final text = tester.getRect(find.byKey(title));
      final art = tester.getRect(find.byType(ClipRRect));
      expect(art.width, greaterThan(80));
      expect(text.overlaps(art), isFalse);
      expect(landscape ? art.left < text.left : art.left > text.left, isTrue);
      expect(art.right, lessThanOrEqualTo(size.width - 16));
    });
  }

  testWidgets('a tap shows the cover full size and another closes it', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CriterionCoverLayout(
            landscape: false,
            cover: _dot,
            child: const Text('title'),
          ),
        ),
      ),
    );
    await _load(tester);
    final small = tester.getSize(find.byType(ClipRRect));
    await tester.tap(find.byType(ClipRRect));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(
      tester.getSize(find.byType(ClipRRect).last).width,
      greaterThan(small.width * 2),
    );
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a long press opens the menu, not the viewer', (tester) async {
    var held = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CriterionCoverLayout(
            landscape: false,
            cover: _dot,
            onHold: (_) => held++,
            child: const Text('title'),
          ),
        ),
      ),
    );
    await _load(tester);
    await tester.longPress(find.byType(ClipRRect));
    await tester.pumpAndSettle();
    expect(held, 1);
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('the menu offers to add and to remove a cover', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showCoverMenu(context, _item({'Type': 'Movie'})),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a cover from this phone'), findsOneWidget);
    expect(find.text('Remove the cover I added'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('problems are explained in words', () {
    expect(coverProblem(400, 'That picture is wrong.'), 'That picture is wrong.');
    expect(coverProblem(404, ''), contains('Update'));
    expect(coverProblem(404, '{"title":"Not Found"}'), contains('Update'));
    expect(coverProblem(403, ''), contains('administrator'));
  });

  group('beside the title', () {
    setUp(
      () => GetIt.instance.registerSingleton<MediaServerClientFactory>(
        _Servers(),
      ),
    );
    tearDown(GetIt.instance.reset);

    Widget top(Map<String, dynamic> data) => withCriterionCover(
      _item(data),
      landscape: false,
      children: const [],
    );

    test('a movie outside the collection shows its poster', () {
      final page = top({
        'Type': 'Movie',
        'ImageTags': {'Primary': 't'},
      });
      expect(page, isA<CriterionCoverLayout>());
      page as CriterionCoverLayout;
      expect(page.fullCover, isNotNull);
      expect(page.onHold, isNull);
    });

    test('a movie without a poster keeps the plain column', () {
      expect(top({'Type': 'Movie'}), isA<Column>());
    });

    test('a series keeps the plain column', () {
      expect(
        top({
          'Type': 'Series',
          'ImageTags': {'Primary': 't'},
        }),
        isA<Column>(),
      );
    });

    test('a Criterion movie still asks for its own cover', () {
      expect(
        top({
          'Type': 'Movie',
          'Genres': ['Criterion Collection'],
        }),
        isA<ValueListenableBuilder<int>>(),
      );
    });
  });
}
