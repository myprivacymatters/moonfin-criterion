import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/criterion/criterion_mark.dart';
import 'package:moonfin/data/models/aggregated_item.dart';

final _dot = MemoryImage(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
  ),
);

AggregatedItem _item(Map<String, dynamic> data) =>
    AggregatedItem(id: 'a', serverId: 's', rawData: data);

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
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final text = tester.getRect(find.byKey(title));
      final art = tester.getRect(find.byType(ClipRRect));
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
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getTopRight(find.byType(CriterionCoverLayout)) +
          const Offset(-10, 10),
    );
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('other movies keep the plain column', () {
    expect(
      withCriterionCover(
        _item({'Type': 'Movie'}),
        landscape: false,
        children: const [],
      ),
      isA<Column>(),
    );
  });
}
