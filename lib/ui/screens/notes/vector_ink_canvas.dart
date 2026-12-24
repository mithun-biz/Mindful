/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'dart:math' as math;

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:mindful/core/enums/palm_rejection_mode.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/models/note_content_models.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/dialogs/confirmation_dialog.dart';
import 'package:mindful/ui/screens/notes/palm_rejection_filter.dart';

/// Default curated ink palette for pen and highlighter strokes.
const List<Color> kDefaultInkColors = [
  Color(0xFF1F2937), // Charcoal
  Color(0xFF4F46E5), // Indigo
  Color(0xFF2563EB), // Blue
  Color(0xFF0D9488), // Teal
  Color(0xFF16A34A), // Green
  Color(0xFFCA8A04), // Amber
  Color(0xFFEA580C), // Orange
  Color(0xFFDC2626), // Red
  Color(0xFF9333EA), // Purple
  Color(0xFFEC4899), // Pink
];

/// Renders a single [InkStroke] onto [canvas] using quadratic Bézier smoothing.
///
/// Highlighter strokes use a single unified translucent path so overlapping
/// segments do not double-blend. Pen strokes respond to per-point pressure
/// (with `0.5` mapping to `1.0x` nominal stroke width).
void paintInkStroke(Canvas canvas, InkStroke stroke) {
  final points = stroke.points;
  if (points.isEmpty) return;

  final baseColor = Color(stroke.colorValue);
  final isHighlighter = stroke.tool == InkTool.highlighter;

  if (points.length == 1) {
    final p = points.first;
    final pressure = p.pressure.clamp(0.1, 1.0);
    final width = isHighlighter
        ? stroke.strokeWidth
        : stroke.strokeWidth * (0.45 + 1.1 * pressure);
    final dotPaint = Paint()
      ..color = isHighlighter ? baseColor.withValues(alpha: 0.35) : baseColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawCircle(
      Offset(p.x, p.y),
      math.max(0.75, width * 0.5),
      dotPaint,
    );
    return;
  }

  if (isHighlighter) {
    final path = _buildSmoothPath(points);
    final paint = Paint()
      ..color = baseColor.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke.strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..blendMode = BlendMode.srcOver
      ..isAntiAlias = true;
    canvas.drawPath(path, paint);
    return;
  }

  // Determine whether pressure varies meaningfully across this stroke.
  var minP = points.first.pressure;
  var maxP = points.first.pressure;
  var sumP = 0.0;
  for (final p in points) {
    final clamped = p.pressure.clamp(0.1, 1.0);
    if (clamped < minP) minP = clamped;
    if (clamped > maxP) maxP = clamped;
    sumP += clamped;
  }

  final paint = Paint()
    ..color = baseColor
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  if (maxP - minP <= 0.04) {
    final avgP = sumP / points.length;
    paint.strokeWidth = math.max(0.5, stroke.strokeWidth * (0.45 + 1.1 * avgP));
    canvas.drawPath(_buildSmoothPath(points), paint);
    return;
  }

  // Variable-pressure quadratic Bézier segments.
  for (var i = 0; i < points.length - 1; i++) {
    final p0 = points[i];
    final p1 = points[i + 1];
    final mid1 = Offset((p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5);
    final segPressure =
        ((p0.pressure + p1.pressure) * 0.5).clamp(0.1, 1.0);
    paint.strokeWidth =
        math.max(0.5, stroke.strokeWidth * (0.45 + 1.1 * segPressure));

    final segPath = Path();
    if (i == 0) {
      segPath
        ..moveTo(p0.x, p0.y)
        ..lineTo(mid1.dx, mid1.dy);
    } else {
      final prev = points[i - 1];
      final mid0 = Offset((prev.x + p0.x) * 0.5, (prev.y + p0.y) * 0.5);
      segPath
        ..moveTo(mid0.dx, mid0.dy)
        ..quadraticBezierTo(p0.x, p0.y, mid1.dx, mid1.dy);
    }
    canvas.drawPath(segPath, paint);
  }

  // Final trailing segment to the last point.
  final last = points.last;
  final prev = points[points.length - 2];
  final lastMid = Offset((prev.x + last.x) * 0.5, (prev.y + last.y) * 0.5);
  final lastPressure = last.pressure.clamp(0.1, 1.0);
  paint.strokeWidth =
      math.max(0.5, stroke.strokeWidth * (0.45 + 1.1 * lastPressure));
  canvas.drawLine(lastMid, Offset(last.x, last.y), paint);
}

Path _buildSmoothPath(List<InkPoint> points) {
  final path = Path()..moveTo(points.first.x, points.first.y);
  if (points.length == 2) {
    path.lineTo(points.last.x, points.last.y);
    return path;
  }
  for (var i = 1; i < points.length - 1; i++) {
    final p0 = points[i];
    final p1 = points[i + 1];
    final midX = (p0.x + p1.x) * 0.5;
    final midY = (p0.y + p1.y) * 0.5;
    path.quadraticBezierTo(p0.x, p0.y, midX, midY);
  }
  path.lineTo(points.last.x, points.last.y);
  return path;
}

/// Renders a miniature aspect-preserving preview of an [InkDocument].
class InkThumbnailPainter extends CustomPainter {
  const InkThumbnailPainter({
    required this.document,
    this.backgroundColor,
    this.padding = const EdgeInsets.all(8),
  });

  final InkDocument document;
  final Color? backgroundColor;
  final EdgeInsets padding;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    if (backgroundColor != null) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = backgroundColor!,
      );
    }

    if (document.strokes.isEmpty) return;

    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;
    var maxStrokeWidth = 0.0;

    for (final stroke in document.strokes) {
      if (stroke.strokeWidth > maxStrokeWidth) {
        maxStrokeWidth = stroke.strokeWidth;
      }
      for (final point in stroke.points) {
        if (point.x < minX) minX = point.x;
        if (point.y < minY) minY = point.y;
        if (point.x > maxX) maxX = point.x;
        if (point.y > maxY) maxY = point.y;
      }
    }

    if (!minX.isFinite || !minY.isFinite) return;

    final margin = math.max(8.0, maxStrokeWidth);
    minX -= margin;
    minY -= margin;
    maxX += margin;
    maxY += margin;

    final contentWidth = math.max(1.0, maxX - minX);
    final contentHeight = math.max(1.0, maxY - minY);

    final availWidth = math.max(1.0, size.width - padding.horizontal);
    final availHeight = math.max(1.0, size.height - padding.vertical);

    final scale = math.min(
      availWidth / contentWidth,
      availHeight / contentHeight,
    );

    final dx = padding.left +
        (availWidth - contentWidth * scale) * 0.5 -
        minX * scale;
    final dy = padding.top +
        (availHeight - contentHeight * scale) * 0.5 -
        minY * scale;

    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(dx, dy)
      ..scale(scale);

    for (final stroke in document.strokes) {
      paintInkStroke(canvas, stroke);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant InkThumbnailPainter oldDelegate) {
    return oldDelegate.document != document ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.padding != padding;
  }
}

/// Opens a full-screen modal canvas to create or edit a vector ink sketch.
///
/// Returns the updated [InkDocument] when saved, or `null` if cancelled.
Future<InkDocument?> showFullScreenInkCanvas(
  BuildContext context, {
  InkDocument initialDocument = const InkDocument(),
  String? title,
}) {
  return Navigator.of(context).push<InkDocument>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => _FullScreenInkCanvasPage(
        initialDocument: initialDocument,
        title: title,
      ),
    ),
  );
}

class _FullScreenInkCanvasPage extends StatefulWidget {
  const _FullScreenInkCanvasPage({
    required this.initialDocument,
    this.title,
  });

  final InkDocument initialDocument;
  final String? title;

  @override
  State<_FullScreenInkCanvasPage> createState() =>
      _FullScreenInkCanvasPageState();
}

class _FullScreenInkCanvasPageState extends State<_FullScreenInkCanvasPage> {
  late InkDocument _currentDoc = widget.initialDocument;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: StyledText(
          widget.title ?? context.locale.note_new_drawing,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(_currentDoc),
              icon: const Icon(FluentIcons.checkmark_20_filled, size: 18),
              label: Text(context.locale.save_button),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: VectorInkCanvas(
          initialDocument: widget.initialDocument,
          onChanged: (doc) => _currentDoc = doc,
        ),
      ),
    );
  }
}

/// Pure Flutter pressure-sensitive vector ink canvas with palm rejection
/// controls and a draggable bottom wrist-guard shield.
class VectorInkCanvas extends StatefulWidget {
  const VectorInkCanvas({
    super.key,
    this.initialDocument = const InkDocument(),
    this.onChanged,
    this.canvasColor,
    this.initialPalmRejectionMode = PalmRejectionMode.activeStylusOnly,
    this.initialMaxTouchRadius = PalmRejectionFilter.defaultMaxTouchRadius,
    this.initialWristGuardEnabled = false,
    this.initialWristGuardHeight = 120.0,
  });

  final InkDocument initialDocument;
  final ValueChanged<InkDocument>? onChanged;
  final Color? canvasColor;
  final PalmRejectionMode initialPalmRejectionMode;
  final double initialMaxTouchRadius;
  final bool initialWristGuardEnabled;
  final double initialWristGuardHeight;

  @override
  State<VectorInkCanvas> createState() => VectorInkCanvasState();
}

class VectorInkCanvasState extends State<VectorInkCanvas> {
  static const Object _clearDialogHeroTag = 'ink_clear_canvas_dialog';
  static const double _minWristGuardHeight = 64.0;
  static const double _maxWristGuardHeightDefault = 320.0;

  late List<InkStroke> _strokes;
  final List<List<InkStroke>> _undoStack = [];
  final List<List<InkStroke>> _redoStack = [];

  InkStroke? _activeStroke;
  final List<InkPoint> _deferredPoints = [];
  bool _erasedInCurrentGesture = false;
  List<InkStroke>? _preEraseSnapshot;

  InkTool _activeTool = InkTool.pen;
  Color _selectedColor = kDefaultInkColors.first;
  double _penWidth = 4.0;
  double _highlighterWidth = 16.0;
  double _eraserRadius = 18.0;

  late PalmRejectionFilter _palmFilter;
  late bool _wristGuardEnabled;
  late double _wristGuardHeight;

  Size _canvasSize = const Size(1000, 1400);
  int _strokeSeq = 0;

  /// Current immutable [InkDocument] snapshot.
  InkDocument get document => InkDocument(
        version: widget.initialDocument.version,
        canvasWidth: _canvasSize.width > 0
            ? _canvasSize.width
            : widget.initialDocument.canvasWidth,
        canvasHeight: _canvasSize.height > 0
            ? _canvasSize.height
            : widget.initialDocument.canvasHeight,
        strokes: List<InkStroke>.unmodifiable(_strokes),
      );

  double get _activeWidth => switch (_activeTool) {
        InkTool.pen => _penWidth,
        InkTool.highlighter => _highlighterWidth,
        InkTool.eraser => _eraserRadius,
      };

  set _activeWidth(double value) {
    switch (_activeTool) {
      case InkTool.pen:
        _penWidth = value;
      case InkTool.highlighter:
        _highlighterWidth = value;
      case InkTool.eraser:
        _eraserRadius = value;
    }
  }

  @override
  void initState() {
    super.initState();
    _strokes = List<InkStroke>.from(widget.initialDocument.strokes);
    _palmFilter = PalmRejectionFilter(
      mode: widget.initialPalmRejectionMode,
      maxTouchRadius: widget.initialMaxTouchRadius,
    );
    _wristGuardEnabled = widget.initialWristGuardEnabled;
    _wristGuardHeight = widget.initialWristGuardHeight;
  }

  void _emitChanged() {
    widget.onChanged?.call(document);
  }

  double _resolvePressure(PointerEvent event) {
    final isStylus = PalmRejectionFilter.isStylus(event.kind);
    if (!isStylus) return 0.5;
    if (event.pressureMin == event.pressureMax || event.pressure <= 0.0) {
      return 0.5;
    }
    return event.pressure.clamp(0.1, 1.0);
  }

  InkPoint _eventToPoint(PointerEvent event) {
    return InkPoint(
      x: event.localPosition.dx,
      y: event.localPosition.dy,
      pressure: _resolvePressure(event),
      t: event.timeStamp.inMilliseconds,
    );
  }

  InkStroke _newStroke(List<InkPoint> initialPoints) {
    _strokeSeq++;
    return InkStroke(
      id: 's_${DateTime.now().microsecondsSinceEpoch}_$_strokeSeq',
      tool: _activeTool,
      colorValue: _selectedColor.toARGB32(),
      strokeWidth: _activeWidth,
      points: initialPoints,
    );
  }

  void _handlePointerDown(PointerDownEvent event) {
    final action = _palmFilter.onPointerDown(
      pointer: event.pointer,
      kind: event.kind,
      radiusMajor: event.radiusMajor,
      size: event.size,
      timeStamp: event.timeStamp,
    );

    if (_palmFilter.consumePreemptedTouch()) {
      _deferredPoints.clear();
      _activeStroke = null;
      _erasedInCurrentGesture = false;
      _preEraseSnapshot = null;
    }

    if (action == PalmFilterAction.ignore ||
        action == PalmFilterAction.discard) {
      return;
    }

    final point = _eventToPoint(event);

    if (_activeTool == InkTool.eraser) {
      if (action == PalmFilterAction.defer) {
        _deferredPoints
          ..clear()
          ..add(point);
        return;
      }
      _beginErase(event.localPosition);
      return;
    }

    if (action == PalmFilterAction.defer) {
      _deferredPoints
        ..clear()
        ..add(point);
      return;
    }

    setState(() {
      _deferredPoints.clear();
      _activeStroke = _newStroke([point]);
    });
  }

  void _handlePointerMove(PointerMoveEvent event) {
    final action = _palmFilter.onPointerMove(
      pointer: event.pointer,
      kind: event.kind,
      radiusMajor: event.radiusMajor,
      size: event.size,
      timeStamp: event.timeStamp,
    );

    if (action == PalmFilterAction.ignore) return;

    if (action == PalmFilterAction.discard) {
      setState(() {
        _deferredPoints.clear();
        _activeStroke = null;
        if (_erasedInCurrentGesture && _preEraseSnapshot != null) {
          _strokes = _preEraseSnapshot!;
        }
        _erasedInCurrentGesture = false;
        _preEraseSnapshot = null;
      });
      return;
    }

    final point = _eventToPoint(event);

    if (action == PalmFilterAction.defer) {
      _deferredPoints.add(point);
      return;
    }

    if (_activeTool == InkTool.eraser) {
      if (action == PalmFilterAction.commit) {
        for (final dp in _deferredPoints) {
          _eraseAt(Offset(dp.x, dp.y));
        }
        _deferredPoints.clear();
      }
      _eraseAt(event.localPosition);
      return;
    }

    if (action == PalmFilterAction.commit) {
      final promoted = List<InkPoint>.from(_deferredPoints)..add(point);
      _deferredPoints.clear();
      setState(() {
        _activeStroke = _newStroke(promoted);
      });
      return;
    }

    final current = _activeStroke;
    if (current == null) {
      setState(() {
        _activeStroke = _newStroke([point]);
      });
      return;
    }

    // Drop near-duplicate samples to keep vector JSON compact.
    if (current.points.isNotEmpty) {
      final last = current.points.last;
      final dx = point.x - last.x;
      final dy = point.y - last.y;
      if (dx * dx + dy * dy < 1.0) return;
    }

    setState(() {
      _activeStroke = current.copyWith(
        points: [...current.points, point],
      );
    });
  }

  void _handlePointerUp(PointerUpEvent event) {
    final action = _palmFilter.onPointerUp(
      pointer: event.pointer,
      kind: event.kind,
      radiusMajor: event.radiusMajor,
      size: event.size,
      timeStamp: event.timeStamp,
    );

    if (action == PalmFilterAction.ignore) return;

    if (action == PalmFilterAction.discard) {
      setState(() {
        _deferredPoints.clear();
        _activeStroke = null;
        if (_erasedInCurrentGesture && _preEraseSnapshot != null) {
          _strokes = _preEraseSnapshot!;
        }
        _erasedInCurrentGesture = false;
        _preEraseSnapshot = null;
      });
      return;
    }

    if (_activeTool == InkTool.eraser) {
      if (action == PalmFilterAction.commit) {
        for (final dp in _deferredPoints) {
          _eraseAt(Offset(dp.x, dp.y));
        }
        _deferredPoints.clear();
        _eraseAt(event.localPosition);
      }
      _finishErase();
      return;
    }

    final point = _eventToPoint(event);
    InkStroke? strokeToCommit;

    if (action == PalmFilterAction.commit) {
      final promoted = List<InkPoint>.from(_deferredPoints)..add(point);
      _deferredPoints.clear();
      strokeToCommit = _newStroke(promoted);
    } else if (_activeStroke != null) {
      strokeToCommit = _activeStroke!.copyWith(
        points: [..._activeStroke!.points, point],
      );
    }

    setState(() {
      _activeStroke = null;
      _deferredPoints.clear();
      if (strokeToCommit != null && strokeToCommit.points.isNotEmpty) {
        _undoStack.add(List<InkStroke>.from(_strokes));
        _redoStack.clear();
        _strokes = [..._strokes, strokeToCommit];
      }
    });

    if (strokeToCommit != null && strokeToCommit.points.isNotEmpty) {
      _emitChanged();
    }
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    final action = _palmFilter.onPointerCancel(pointer: event.pointer);
    if (action == PalmFilterAction.ignore) return;

    setState(() {
      _deferredPoints.clear();
      _activeStroke = null;
      if (_erasedInCurrentGesture && _preEraseSnapshot != null) {
        _strokes = _preEraseSnapshot!;
      }
      _erasedInCurrentGesture = false;
      _preEraseSnapshot = null;
    });
  }

  void _beginErase(Offset position) {
    _preEraseSnapshot = List<InkStroke>.from(_strokes);
    _erasedInCurrentGesture = false;
    _eraseAt(position);
  }

  void _eraseAt(Offset position) {
    final hitIndices = <int>{};
    for (var i = 0; i < _strokes.length; i++) {
      if (_hitTestStroke(_strokes[i], position, _eraserRadius)) {
        hitIndices.add(i);
      }
    }
    if (hitIndices.isEmpty) return;

    _preEraseSnapshot ??= List<InkStroke>.from(_strokes);
    _erasedInCurrentGesture = true;

    setState(() {
      _strokes = [
        for (var i = 0; i < _strokes.length; i++)
          if (!hitIndices.contains(i)) _strokes[i],
      ];
    });
  }

  void _finishErase() {
    if (_erasedInCurrentGesture && _preEraseSnapshot != null) {
      _undoStack.add(_preEraseSnapshot!);
      _redoStack.clear();
      _emitChanged();
    }
    _erasedInCurrentGesture = false;
    _preEraseSnapshot = null;
  }

  bool _hitTestStroke(InkStroke stroke, Offset point, double eraserRadius) {
    final threshold = eraserRadius + stroke.strokeWidth * 0.5;
    final thresholdSq = threshold * threshold;
    final pts = stroke.points;
    if (pts.isEmpty) return false;
    if (pts.length == 1) {
      final dx = point.dx - pts.first.x;
      final dy = point.dy - pts.first.y;
      return dx * dx + dy * dy <= thresholdSq;
    }

    for (var i = 0; i < pts.length - 1; i++) {
      final a = Offset(pts[i].x, pts[i].y);
      final b = Offset(pts[i + 1].x, pts[i + 1].y);
      if (_distanceSqToSegment(point, a, b) <= thresholdSq) {
        return true;
      }
    }
    return false;
  }

  double _distanceSqToSegment(Offset p, Offset a, Offset b) {
    final abx = b.dx - a.dx;
    final aby = b.dy - a.dy;
    final apx = p.dx - a.dx;
    final apy = p.dy - a.dy;
    final abLenSq = abx * abx + aby * aby;
    if (abLenSq <= 0.0001) {
      return apx * apx + apy * apy;
    }
    final t = ((apx * abx + apy * aby) / abLenSq).clamp(0.0, 1.0);
    final projX = a.dx + t * abx;
    final projY = a.dy + t * aby;
    final dx = p.dx - projX;
    final dy = p.dy - projY;
    return dx * dx + dy * dy;
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _redoStack.add(List<InkStroke>.from(_strokes));
      _strokes = _undoStack.removeLast();
    });
    _emitChanged();
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    setState(() {
      _undoStack.add(List<InkStroke>.from(_strokes));
      _strokes = _redoStack.removeLast();
    });
    _emitChanged();
  }

  Future<void> _confirmClearCanvas() async {
    if (_strokes.isEmpty) return;
    final confirmed = await showConfirmationDialog(
      context: context,
      heroTag: _clearDialogHeroTag,
      title: context.locale.ink_clear_canvas,
      info: context.locale.ink_clear_dialog_info,
      icon: FluentIcons.delete_20_filled,
      positiveLabel: context.locale.dialog_button_remove,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _undoStack.add(List<InkStroke>.from(_strokes));
      _redoStack.clear();
      _strokes = [];
      _activeStroke = null;
      _deferredPoints.clear();
    });
    _emitChanged();
  }

  void _openPalmRejectionSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            void updateBoth(VoidCallback fn) {
              fn();
              setState(() {});
              setSheetState(() {});
            }

            final mode = _palmFilter.mode;
            final maxHeight = math.max(
              _maxWristGuardHeightDefault,
              _canvasSize.height * 0.55,
            );

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(FluentIcons.hand_left_20_filled),
                      8.hBox,
                      StyledText(
                        context.locale.palm_rejection_label,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ],
                  ),
                  12.vBox,
                  _PalmModeOptionCard(
                    title: context.locale.palm_rejection_off,
                    description: context.locale.palm_rejection_off_desc,
                    isSelected: mode == PalmRejectionMode.off,
                    onTap: () => updateBoth(() {
                      _palmFilter.mode = PalmRejectionMode.off;
                      _palmFilter.reset();
                    }),
                  ),
                  8.vBox,
                  _PalmModeOptionCard(
                    title: context.locale.palm_rejection_active_stylus,
                    description:
                        context.locale.palm_rejection_active_stylus_desc,
                    isSelected: mode == PalmRejectionMode.activeStylusOnly,
                    onTap: () => updateBoth(() {
                      _palmFilter.mode = PalmRejectionMode.activeStylusOnly;
                      _palmFilter.reset();
                    }),
                  ),
                  8.vBox,
                  _PalmModeOptionCard(
                    title: context.locale.palm_rejection_experimental_radius,
                    description:
                        context.locale.palm_rejection_experimental_radius_desc,
                    badgeLabel:
                        context.locale.palm_rejection_experimental_badge,
                    infoTooltip:
                        context.locale.palm_rejection_experimental_radius_desc,
                    isSelected: mode == PalmRejectionMode.experimentalRadius,
                    onTap: () => updateBoth(() {
                      _palmFilter.mode = PalmRejectionMode.experimentalRadius;
                      _palmFilter.reset();
                    }),
                  ),
                  if (mode == PalmRejectionMode.experimentalRadius) ...[
                    12.vBox,
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              StyledText(
                                'Max touch radius',
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                              StyledText(
                                '${_palmFilter.maxTouchRadius.round()} px',
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ],
                          ),
                          Slider(
                            min: 8,
                            max: 40,
                            divisions: 32,
                            value: _palmFilter.maxTouchRadius.clamp(8.0, 40.0),
                            onChanged: (value) => updateBoth(() {
                              _palmFilter.maxTouchRadius = value;
                            }),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Divider(height: 24),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(FluentIcons.shield_20_filled),
                    title: StyledText(
                      context.locale.wrist_guard_label,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                    subtitle: StyledText(
                      context.locale.wrist_guard_desc,
                      fontSize: 12,
                      isSubtitle: true,
                    ),
                    value: _wristGuardEnabled,
                    onChanged: (value) => updateBoth(() {
                      _wristGuardEnabled = value;
                    }),
                  ),
                  if (_wristGuardEnabled) ...[
                    4.vBox,
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        StyledText(
                          context.locale.wrist_guard_height_label,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        StyledText(
                          '${_wristGuardHeight.round()} px',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ],
                    ),
                    Slider(
                      min: _minWristGuardHeight,
                      max: maxHeight,
                      value: _wristGuardHeight.clamp(
                        _minWristGuardHeight,
                        maxHeight,
                      ),
                      onChanged: (value) => updateBoth(() {
                        _wristGuardHeight = value;
                      }),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _palmModeShortLabel(BuildContext context) => switch (_palmFilter.mode) {
        PalmRejectionMode.off => context.locale.palm_rejection_off,
        PalmRejectionMode.activeStylusOnly =>
          context.locale.palm_rejection_active_stylus,
        PalmRejectionMode.experimentalRadius =>
          context.locale.palm_rejection_experimental_badge,
      };

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final paperColor = widget.canvasColor ?? const Color(0xFFFCFBF8);

    return Column(
      children: [
        _buildTopToolbar(context, colorScheme),
        _buildStyleBar(context, colorScheme),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: paperColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.hasBoundedWidth &&
                        constraints.hasBoundedHeight &&
                        constraints.maxWidth > 0 &&
                        constraints.maxHeight > 0) {
                      _canvasSize = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                    }
                    final maxGuardHeight = math.max(
                      _minWristGuardHeight + 20,
                      constraints.maxHeight * 0.55,
                    );
                    final clampedGuardHeight = _wristGuardHeight.clamp(
                      _minWristGuardHeight,
                      maxGuardHeight,
                    );

                    return Stack(
                      children: [
                        Positioned.fill(
                          child: Listener(
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: _handlePointerDown,
                            onPointerMove: _handlePointerMove,
                            onPointerUp: _handlePointerUp,
                            onPointerCancel: _handlePointerCancel,
                            child: RepaintBoundary(
                              child: CustomPaint(
                                painter: _LiveInkCanvasPainter(
                                  strokes: _strokes,
                                  activeStroke: _activeStroke,
                                  gridColor: Colors.black.withValues(
                                    alpha: 0.06,
                                  ),
                                ),
                                size: Size.infinite,
                              ),
                            ),
                          ),
                        ),
                        if (_wristGuardEnabled)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: 0,
                            height: clampedGuardHeight,
                            child: _WristGuardShield(
                              height: clampedGuardHeight,
                              onDragDelta: (dy) {
                                setState(() {
                                  _wristGuardHeight =
                                      (_wristGuardHeight - dy).clamp(
                                    _minWristGuardHeight,
                                    maxGuardHeight,
                                  );
                                });
                              },
                              onClose: () {
                                setState(() => _wristGuardEnabled = false);
                              },
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTopToolbar(BuildContext context, ColorScheme colorScheme) {
    final isExperimental =
        _palmFilter.mode == PalmRejectionMode.experimentalRadius;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          _ToolButton(
            icon: FluentIcons.pen_20_filled,
            tooltip: context.locale.ink_tool_pen,
            isSelected: _activeTool == InkTool.pen,
            onPressed: () => setState(() => _activeTool = InkTool.pen),
          ),
          4.hBox,
          _ToolButton(
            icon: FluentIcons.highlight_20_filled,
            tooltip: context.locale.ink_tool_highlighter,
            isSelected: _activeTool == InkTool.highlighter,
            onPressed: () => setState(() => _activeTool = InkTool.highlighter),
          ),
          4.hBox,
          _ToolButton(
            icon: FluentIcons.eraser_20_filled,
            tooltip: context.locale.ink_tool_eraser,
            isSelected: _activeTool == InkTool.eraser,
            onPressed: () => setState(() => _activeTool = InkTool.eraser),
          ),
          const SizedBox(width: 8),
          Container(
            width: 1,
            height: 24,
            color: colorScheme.outlineVariant,
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: context.locale.ink_undo_tooltip,
            onPressed: _undoStack.isEmpty ? null : _undo,
            icon: const Icon(FluentIcons.arrow_undo_20_filled, size: 20),
          ),
          IconButton(
            tooltip: context.locale.ink_redo_tooltip,
            onPressed: _redoStack.isEmpty ? null : _redo,
            icon: const Icon(FluentIcons.arrow_redo_20_filled, size: 20),
          ),
          IconButton(
            tooltip: context.locale.ink_clear_canvas,
            onPressed: _strokes.isEmpty ? null : _confirmClearCanvas,
            icon: const Icon(FluentIcons.delete_20_regular, size: 20),
          ),
          const SizedBox(width: 4),
          Container(
            width: 1,
            height: 24,
            color: colorScheme.outlineVariant,
          ),
          const SizedBox(width: 8),
          ActionChip(
            avatar: Icon(
              FluentIcons.hand_left_20_filled,
              size: 16,
              color: isExperimental
                  ? colorScheme.tertiary
                  : colorScheme.primary,
            ),
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_palmModeShortLabel(context)),
                if (isExperimental) ...[
                  6.hBox,
                  const _ExperimentalBadge(compact: true),
                ],
              ],
            ),
            onPressed: _openPalmRejectionSheet,
          ),
          6.hBox,
          FilterChip(
            avatar: const Icon(FluentIcons.shield_20_filled, size: 16),
            label: Text(context.locale.wrist_guard_label),
            selected: _wristGuardEnabled,
            showCheckmark: false,
            onSelected: (value) => setState(() => _wristGuardEnabled = value),
          ),
        ],
      ),
    );
  }

  Widget _buildStyleBar(BuildContext context, ColorScheme colorScheme) {
    final sliderMin = switch (_activeTool) {
      InkTool.pen => 1.0,
      InkTool.highlighter => 8.0,
      InkTool.eraser => 8.0,
    };
    final sliderMax = switch (_activeTool) {
      InkTool.pen => 20.0,
      InkTool.highlighter => 36.0,
      InkTool.eraser => 44.0,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Row(
        children: [
          if (_activeTool != InkTool.eraser)
            Expanded(
              flex: 3,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final color in kDefaultInkColors)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _ColorDot(
                          color: color,
                          isSelected:
                              color.toARGB32() == _selectedColor.toARGB32(),
                          onTap: () => setState(() => _selectedColor = color),
                        ),
                      ),
                  ],
                ),
              ),
            )
          else
            Expanded(
              flex: 2,
              child: StyledText(
                context.locale.ink_tool_eraser,
                fontSize: 12,
                isSubtitle: true,
              ),
            ),
          8.hBox,
          Container(
            width: _activeWidth.clamp(6.0, 20.0),
            height: _activeWidth.clamp(6.0, 20.0),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _activeTool == InkTool.eraser
                  ? colorScheme.outlineVariant
                  : _selectedColor.withValues(
                      alpha: _activeTool == InkTool.highlighter ? 0.45 : 1.0,
                    ),
            ),
          ),
          Expanded(
            flex: 2,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape:
                    const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                min: sliderMin,
                max: sliderMax,
                value: _activeWidth.clamp(sliderMin, sliderMax),
                onChanged: (value) => setState(() => _activeWidth = value),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveInkCanvasPainter extends CustomPainter {
  const _LiveInkCanvasPainter({
    required this.strokes,
    required this.activeStroke,
    required this.gridColor,
  });

  final List<InkStroke> strokes;
  final InkStroke? activeStroke;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    // Subtle dot grid to anchor handwriting visually.
    const spacing = 28.0;
    final dotPaint = Paint()..color = gridColor;
    for (var x = spacing; x < size.width; x += spacing) {
      for (var y = spacing; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }

    for (final stroke in strokes) {
      paintInkStroke(canvas, stroke);
    }

    if (activeStroke != null) {
      paintInkStroke(canvas, activeStroke!);
    }
  }

  @override
  bool shouldRepaint(covariant _LiveInkCanvasPainter oldDelegate) {
    return oldDelegate.strokes != strokes ||
        oldDelegate.activeStroke != activeStroke ||
        oldDelegate.gridColor != gridColor;
  }
}

class _WristGuardShield extends StatelessWidget {
  const _WristGuardShield({
    required this.height,
    required this.onDragDelta,
    required this.onClose,
  });

  final double height;
  final ValueChanged<double> onDragDelta;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {},
      onPointerMove: (_) {},
      onPointerUp: (_) {},
      onPointerCancel: (_) {},
      child: Container(
        decoration: BoxDecoration(
          color: colorScheme.secondaryContainer.withValues(alpha: 0.72),
          border: Border(
            top: BorderSide(
              color: colorScheme.primary.withValues(alpha: 0.65),
              width: 2,
            ),
          ),
        ),
        child: Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (details) => onDragDelta(details.delta.dy),
              child: SizedBox(
                height: 36,
                child: Row(
                  children: [
                    12.hBox,
                    Icon(
                      FluentIcons.shield_20_filled,
                      size: 16,
                      color: colorScheme.onSecondaryContainer,
                    ),
                    6.hBox,
                    StyledText(
                      context.locale.wrist_guard_label,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSecondaryContainer,
                    ),
                    const Spacer(),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colorScheme.onSecondaryContainer
                            .withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: context.locale.development_dialog_button_close,
                      onPressed: onClose,
                      icon: Icon(
                        FluentIcons.dismiss_16_filled,
                        size: 16,
                        color: colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: CustomPaint(
                painter: _DiagonalHatchPainter(
                  color:
                      colorScheme.onSecondaryContainer.withValues(alpha: 0.08),
                ),
                child: Center(
                  child: StyledText(
                    '${height.round()} px',
                    fontSize: 11,
                    color: colorScheme.onSecondaryContainer
                        .withValues(alpha: 0.55),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiagonalHatchPainter extends CustomPainter {
  const _DiagonalHatchPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    const step = 18.0;
    for (var x = -size.height; x < size.width; x += step) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DiagonalHatchPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.tooltip,
    required this.isSelected,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool isSelected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: isSelected
            ? colorScheme.primaryContainer
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        foregroundColor: isSelected
            ? colorScheme.onPrimaryContainer
            : colorScheme.onSurfaceVariant,
      ),
      icon: Icon(icon, size: 20),
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 26,
        height: 26,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected ? colorScheme.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _ExperimentalBadge extends StatelessWidget {
  const _ExperimentalBadge({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 7,
        vertical: compact ? 1 : 2,
      ),
      decoration: BoxDecoration(
        color: colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: StyledText(
        context.locale.palm_rejection_experimental_badge,
        fontSize: compact ? 9 : 10,
        fontWeight: FontWeight.w700,
        color: colorScheme.onTertiaryContainer,
      ),
    );
  }
}

class _PalmModeOptionCard extends StatelessWidget {
  const _PalmModeOptionCard({
    required this.title,
    required this.description,
    required this.isSelected,
    required this.onTap,
    this.badgeLabel,
    this.infoTooltip,
  });

  final String title;
  final String description;
  final bool isSelected;
  final VoidCallback onTap;
  final String? badgeLabel;
  final String? infoTooltip;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: isSelected
          ? colorScheme.primaryContainer.withValues(alpha: 0.45)
          : colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.outlineVariant.withValues(alpha: 0.6),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isSelected
                    ? FluentIcons.radio_button_20_filled
                    : FluentIcons.circle_20_regular,
                color: isSelected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
                size: 20,
              ),
              10.hBox,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StyledText(
                          title,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                        if (badgeLabel != null) const _ExperimentalBadge(),
                        if (infoTooltip != null)
                          Tooltip(
                            message: infoTooltip!,
                            triggerMode: TooltipTriggerMode.tap,
                            child: Icon(
                              FluentIcons.info_16_regular,
                              size: 16,
                              color: colorScheme.tertiary,
                            ),
                          ),
                      ],
                    ),
                    4.vBox,
                    StyledText(
                      description,
                      fontSize: 12,
                      isSubtitle: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
