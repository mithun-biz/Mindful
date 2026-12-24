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

/// A single checkable item within a checklist note.
class ChecklistItem {
  final String id;
  final String text;
  final bool isChecked;

  const ChecklistItem({
    required this.id,
    required this.text,
    this.isChecked = false,
  });

  ChecklistItem copyWith({
    String? id,
    String? text,
    bool? isChecked,
  }) {
    return ChecklistItem(
      id: id ?? this.id,
      text: text ?? this.text,
      isChecked: isChecked ?? this.isChecked,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'isChecked': isChecked,
      };

  factory ChecklistItem.fromJson(Map<String, dynamic> json) {
    return ChecklistItem(
      id: json['id']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      isChecked: json['isChecked'] == true,
    );
  }

  static String encodeList(List<ChecklistItem> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList());

  static List<ChecklistItem> decodeList(String? jsonStr) {
    if (jsonStr == null || jsonStr.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! List) return const [];
      final items = <ChecklistItem>[];
      for (final entry in decoded) {
        if (entry is Map) {
          items.add(ChecklistItem.fromJson(Map<String, dynamic>.from(entry)));
        }
      }
      return items;
    } catch (_) {
      return const [];
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ChecklistItem &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          text == other.text &&
          isChecked == other.isChecked;

  @override
  int get hashCode => Object.hash(id, text, isChecked);
}

/// Active drawing tool for the vector ink canvas.
enum InkTool {
  pen,
  highlighter,
  eraser;

  static InkTool fromName(String? value) {
    for (final tool in InkTool.values) {
      if (tool.name == value) return tool;
    }
    return InkTool.pen;
  }
}

/// A single sampled point along a vector ink stroke.
class InkPoint {
  final double x;
  final double y;
  final double pressure;
  final int t;

  const InkPoint({
    required this.x,
    required this.y,
    this.pressure = 1.0,
    this.t = 0,
  });

  InkPoint copyWith({
    double? x,
    double? y,
    double? pressure,
    int? t,
  }) {
    return InkPoint(
      x: x ?? this.x,
      y: y ?? this.y,
      pressure: pressure ?? this.pressure,
      t: t ?? this.t,
    );
  }

  Map<String, dynamic> toJson() => {
        'x': x,
        'y': y,
        'pressure': pressure,
        't': t,
      };

  factory InkPoint.fromJson(Map<String, dynamic> json) {
    return InkPoint(
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      pressure: (json['pressure'] as num?)?.toDouble() ?? 1.0,
      t: (json['t'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InkPoint &&
          runtimeType == other.runtimeType &&
          x == other.x &&
          y == other.y &&
          pressure == other.pressure &&
          t == other.t;

  @override
  int get hashCode => Object.hash(x, y, pressure, t);
}

/// A continuous vector ink stroke composed of sampled [InkPoint]s.
class InkStroke {
  final String id;
  final InkTool tool;
  final int colorValue;
  final double strokeWidth;
  final List<InkPoint> points;

  const InkStroke({
    required this.id,
    required this.tool,
    required this.colorValue,
    required this.strokeWidth,
    this.points = const [],
  });

  InkStroke copyWith({
    String? id,
    InkTool? tool,
    int? colorValue,
    double? strokeWidth,
    List<InkPoint>? points,
  }) {
    return InkStroke(
      id: id ?? this.id,
      tool: tool ?? this.tool,
      colorValue: colorValue ?? this.colorValue,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      points: points ?? this.points,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'tool': tool.name,
        'colorValue': colorValue,
        'strokeWidth': strokeWidth,
        'points': points.map((p) => p.toJson()).toList(),
      };

  factory InkStroke.fromJson(Map<String, dynamic> json) {
    final rawPoints = json['points'];
    final parsedPoints = <InkPoint>[];
    if (rawPoints is List) {
      for (final p in rawPoints) {
        if (p is Map) {
          parsedPoints.add(InkPoint.fromJson(Map<String, dynamic>.from(p)));
        }
      }
    }

    return InkStroke(
      id: json['id']?.toString() ?? '',
      tool: InkTool.fromName(json['tool']?.toString()),
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF000000,
      strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 3.0,
      points: parsedPoints,
    );
  }
}

/// Serializable vector ink document stored in `notes_table.drawing_json`.
class InkDocument {
  final int version;
  final double canvasWidth;
  final double canvasHeight;
  final List<InkStroke> strokes;

  const InkDocument({
    this.version = 1,
    this.canvasWidth = 1000.0,
    this.canvasHeight = 1400.0,
    this.strokes = const [],
  });

  InkDocument copyWith({
    int? version,
    double? canvasWidth,
    double? canvasHeight,
    List<InkStroke>? strokes,
  }) {
    return InkDocument(
      version: version ?? this.version,
      canvasWidth: canvasWidth ?? this.canvasWidth,
      canvasHeight: canvasHeight ?? this.canvasHeight,
      strokes: strokes ?? this.strokes,
    );
  }

  Map<String, dynamic> toJson() => {
        'version': version,
        'canvasWidth': canvasWidth,
        'canvasHeight': canvasHeight,
        'strokes': strokes.map((s) => s.toJson()).toList(),
      };

  factory InkDocument.fromJson(Map<String, dynamic> json) {
    final rawStrokes = json['strokes'];
    final parsedStrokes = <InkStroke>[];
    if (rawStrokes is List) {
      for (final s in rawStrokes) {
        if (s is Map) {
          parsedStrokes.add(InkStroke.fromJson(Map<String, dynamic>.from(s)));
        }
      }
    }

    return InkDocument(
      version: (json['version'] as num?)?.toInt() ?? 1,
      canvasWidth: (json['canvasWidth'] as num?)?.toDouble() ?? 1000.0,
      canvasHeight: (json['canvasHeight'] as num?)?.toDouble() ?? 1400.0,
      strokes: parsedStrokes,
    );
  }

  /// Serializes this document to JSON string.
  String encode() => jsonEncode(toJson());

  /// Safely decodes a JSON string into an [InkDocument].
  /// Returns an empty [InkDocument] on null, empty, or malformed input.
  static InkDocument decode(String? jsonStr) {
    if (jsonStr == null || jsonStr.trim().isEmpty) {
      return const InkDocument();
    }
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! Map) return const InkDocument();
      return InkDocument.fromJson(Map<String, dynamic>.from(decoded));
    } catch (_) {
      return const InkDocument();
    }
  }
}
