/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindful/core/enums/glance_card_type.dart';
import 'package:mindful/core/enums/note_type.dart';
import 'package:mindful/core/enums/task_priority.dart';
import 'package:mindful/models/note_content_models.dart';
import 'package:mindful/providers/productivity/tasks_provider.dart';

void main() {
  group('ChecklistItem JSON codec', () {
    test('round-trips a list of items via encodeList/decodeList', () {
      const items = [
        ChecklistItem(id: 'a', text: 'Buy milk'),
        ChecklistItem(id: 'b', text: 'Call mom', isChecked: true),
      ];

      final encoded = ChecklistItem.encodeList(items);
      final decoded = ChecklistItem.decodeList(encoded);

      expect(decoded, equals(items));
      expect(decoded.first.copyWith(isChecked: true).isChecked, isTrue);
      expect(decoded.first.hashCode, const ChecklistItem(id: 'a', text: 'Buy milk').hashCode);
    });

    test('falls back to empty list on null, empty, or malformed JSON', () {
      expect(ChecklistItem.decodeList(null), isEmpty);
      expect(ChecklistItem.decodeList(''), isEmpty);
      expect(ChecklistItem.decodeList('   '), isEmpty);
      expect(ChecklistItem.decodeList('{broken'), isEmpty);
      expect(ChecklistItem.decodeList('{"id":"1","text":"x"}'), isEmpty);
    });

    test('ignores non-map entries and supplies defaults for missing fields',
        () {
      final decoded = ChecklistItem.decodeList(
        '["skip", 42, null, {"id":"1"}, {"text":"Only text","isChecked":true}]',
      );
      expect(decoded, [
        const ChecklistItem(id: '1', text: '', isChecked: false),
        const ChecklistItem(id: '', text: 'Only text', isChecked: true),
      ]);
    });
  });

  group('InkDocument / InkStroke / InkPoint / InkTool serialization', () {
    test('InkTool.fromName resolves known names and defaults to pen', () {
      expect(InkTool.fromName('pen'), InkTool.pen);
      expect(InkTool.fromName('highlighter'), InkTool.highlighter);
      expect(InkTool.fromName('eraser'), InkTool.eraser);
      expect(InkTool.fromName('spray'), InkTool.pen);
      expect(InkTool.fromName(null), InkTool.pen);
    });

    test('round-trips full InkDocument with strokes and points', () {
      const doc = InkDocument(
        version: 2,
        canvasWidth: 800.0,
        canvasHeight: 1200.0,
        strokes: [
          InkStroke(
            id: 's1',
            tool: InkTool.pen,
            colorValue: 0xFF112233,
            strokeWidth: 4.5,
            points: [
              InkPoint(x: 10.5, y: 20.25, pressure: 0.7, t: 0),
              InkPoint(x: 15.0, y: 30.0, pressure: 0.9, t: 16),
            ],
          ),
          InkStroke(
            id: 's2',
            tool: InkTool.highlighter,
            colorValue: 0x80FFEE58,
            strokeWidth: 16.0,
            points: [InkPoint(x: 50, y: 60)],
          ),
        ],
      );

      final decoded = InkDocument.decode(doc.encode());

      expect(decoded.version, 2);
      expect(decoded.canvasWidth, 800.0);
      expect(decoded.canvasHeight, 1200.0);
      expect(decoded.strokes, hasLength(2));

      expect(decoded.strokes[0].id, 's1');
      expect(decoded.strokes[0].tool, InkTool.pen);
      expect(decoded.strokes[0].colorValue, 0xFF112233);
      expect(decoded.strokes[0].strokeWidth, 4.5);
      expect(decoded.strokes[0].points, doc.strokes[0].points);

      expect(decoded.strokes[1].id, 's2');
      expect(decoded.strokes[1].tool, InkTool.highlighter);
      expect(decoded.strokes[1].colorValue, 0x80FFEE58);
      expect(decoded.strokes[1].strokeWidth, 16.0);
      expect(decoded.strokes[1].points, [
        const InkPoint(x: 50.0, y: 60.0, pressure: 1.0, t: 0),
      ]);
    });

    test('returns default empty InkDocument for null, empty, or malformed JSON',
        () {
      for (final input in [null, '', '  ', '{bad', '[]', '"hello"', '123']) {
        final doc = InkDocument.decode(input);
        expect(doc.version, 1);
        expect(doc.canvasWidth, 1000.0);
        expect(doc.canvasHeight, 1400.0);
        expect(doc.strokes, isEmpty);
      }
    });

    test('handles partial fields and skips invalid nested entries', () {
      final doc = InkDocument.decode(
        jsonEncode({
          'strokes': [
            'invalid-stroke',
            {
              'tool': 'unknown_tool',
              'points': [
                'invalid-point',
                {'x': 5, 'y': 10},
              ],
            },
          ],
        }),
      );

      expect(doc.version, 1);
      expect(doc.strokes, hasLength(1));
      expect(doc.strokes.first.id, '');
      expect(doc.strokes.first.tool, InkTool.pen);
      expect(doc.strokes.first.colorValue, 0xFF000000);
      expect(doc.strokes.first.strokeWidth, 3.0);
      expect(doc.strokes.first.points, [
        const InkPoint(x: 5.0, y: 10.0, pressure: 1.0, t: 0),
      ]);
    });

    test('copyWith updates InkPoint, InkStroke, and InkDocument cleanly', () {
      const point = InkPoint(x: 1, y: 2, pressure: 0.5, t: 10);
      final updatedPoint = point.copyWith(x: 3, t: 20);
      expect(updatedPoint, const InkPoint(x: 3, y: 2, pressure: 0.5, t: 20));

      const stroke = InkStroke(
        id: 's',
        tool: InkTool.pen,
        colorValue: 0xFF000000,
        strokeWidth: 2,
      );
      final updatedStroke = stroke.copyWith(
        tool: InkTool.eraser,
        points: [updatedPoint],
      );
      expect(updatedStroke.tool, InkTool.eraser);
      expect(updatedStroke.points, [updatedPoint]);

      const doc = InkDocument();
      final updatedDoc = doc.copyWith(strokes: [updatedStroke]);
      expect(updatedDoc.strokes, hasLength(1));
      expect(updatedDoc.version, 1);
    });
  });

  group('GlanceCardType & productivity enums', () {
    test('defaultKeys matches enum order with unique keys and valid JSON', () {
      expect(
        GlanceCardType.defaultKeys,
        GlanceCardType.values.map((e) => e.key).toList(),
      );
      expect(
        GlanceCardType.defaultKeys.toSet().length,
        GlanceCardType.values.length,
      );
      expect(
        jsonDecode(GlanceCardType.defaultKeysJson),
        GlanceCardType.defaultKeys,
      );
    });

    test('fromKey round-trips every enum value and returns null for unknown',
        () {
      for (final card in GlanceCardType.values) {
        expect(GlanceCardType.fromKey(card.key), card);
      }
      expect(GlanceCardType.fromKey('nonExistentCard'), isNull);
      expect(GlanceCardType.fromKey(''), isNull);
    });

    test('TaskFilter, TaskPriority, and NoteType expose expected values', () {
      expect(
        TaskFilter.values,
        [
          TaskFilter.today,
          TaskFilter.upcoming,
          TaskFilter.completed,
          TaskFilter.all,
        ],
      );
      expect(
        TaskPriority.values,
        [TaskPriority.low, TaskPriority.medium, TaskPriority.high],
      );
      expect(
        NoteType.values,
        [NoteType.text, NoteType.checklist, NoteType.drawing],
      );
    });
  });
}
