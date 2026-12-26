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
}
