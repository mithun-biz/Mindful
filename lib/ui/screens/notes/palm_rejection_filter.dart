/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:flutter/gestures.dart';
import 'package:mindful/core/enums/palm_rejection_mode.dart';

/// Decision returned by [PalmRejectionFilter] for an incoming pointer event.
enum PalmFilterAction {
  /// Accept the pointer event immediately as active drawing input.
  accept,

  /// Buffer this touch event briefly until enough clean samples arrive.
  defer,

  /// Confirm previously deferred touch events and continue drawing.
  commit,

  /// Ignore this pointer event (rejected device kind, oversized, or secondary).
  ignore,

  /// Abandon the active or deferred stroke (cancel or mid-stroke palm spike).
  discard,
}

/// Pure, testable palm-rejection state machine for vector ink input.
///
/// Supports three strategies:
/// - [PalmRejectionMode.off]: accepts all pointers.
/// - [PalmRejectionMode.activeStylusOnly]: accepts only stylus / inverted
///   stylus events and ignores touch contacts.
/// - [PalmRejectionMode.experimentalRadius]: always accepts stylus input
///   (preempting touch), rejects oversized touch contacts based on
///   [maxTouchRadius] / [maxTouchSize] when reported > 0, enforces a
///   dominant-pointer lock, and defers initial touch samples so an OS
///   [onPointerCancel] or mid-stroke radius spike yields [PalmFilterAction.discard].
class PalmRejectionFilter {
  PalmRejectionFilter({
    this.mode = PalmRejectionMode.activeStylusOnly,
    this.maxTouchRadius = defaultMaxTouchRadius,
    this.maxTouchSize = defaultMaxTouchSize,
    this.deferralSamples = defaultDeferralSamples,
    this.deferralDuration = defaultDeferralDuration,
  });

  static const double defaultMaxTouchRadius = 18.0;
  static const double defaultMaxTouchSize = 0.08;
  static const int defaultDeferralSamples = 3;
  static const Duration defaultDeferralDuration = Duration(milliseconds: 35);

  PalmRejectionMode mode;
  double maxTouchRadius;
  double maxTouchSize;
  int deferralSamples;
  Duration deferralDuration;

  int? _activePointerId;
  bool _isActivePointerStylus = false;
  bool _isDeferred = false;
  int _deferredSampleCount = 0;
  Duration _downTimeStamp = Duration.zero;
  bool _preemptedTouch = false;

  /// Currently tracked dominant pointer ID, if any.
  int? get activePointerId => _activePointerId;

  /// Whether the active touch pointer is currently in the deferral buffer.
  bool get isDeferred => _isDeferred;

  /// Whether the active pointer is a stylus or inverted stylus.
  bool get isActivePointerStylus => _isActivePointerStylus;

  /// Returns whether a pointer device kind represents an active/inverted stylus.
  static bool isStylus(PointerDeviceKind kind) =>
      kind == PointerDeviceKind.stylus ||
      kind == PointerDeviceKind.invertedStylus;

  /// Consumes and clears the flag set when a stylus preempts a touch pointer.
  bool consumePreemptedTouch() {
    final value = _preemptedTouch;
    _preemptedTouch = false;
    return value;
  }

  /// Processes a pointer-down event and returns the resulting [PalmFilterAction].
  PalmFilterAction onPointerDown({
    required int pointer,
    required PointerDeviceKind kind,
    double radiusMajor = 0.0,
    double size = 0.0,
    Duration timeStamp = Duration.zero,
  }) {
    _preemptedTouch = false;

    switch (mode) {
      case PalmRejectionMode.off:
        _activePointerId = pointer;
        _isActivePointerStylus = isStylus(kind);
        _isDeferred = false;
        _deferredSampleCount = 0;
        _downTimeStamp = timeStamp;
        return PalmFilterAction.accept;

      case PalmRejectionMode.activeStylusOnly:
        if (!isStylus(kind)) {
          return PalmFilterAction.ignore;
        }
        if (_activePointerId != null && _activePointerId != pointer) {
          return PalmFilterAction.ignore;
        }
        _activePointerId = pointer;
        _isActivePointerStylus = true;
        _isDeferred = false;
        _deferredSampleCount = 0;
        _downTimeStamp = timeStamp;
        return PalmFilterAction.accept;

      case PalmRejectionMode.experimentalRadius:
        if (isStylus(kind)) {
          if (_activePointerId != null &&
              _activePointerId != pointer &&
              _isActivePointerStylus) {
            return PalmFilterAction.ignore;
          }
          if (_activePointerId != null &&
              _activePointerId != pointer &&
              !_isActivePointerStylus) {
            _preemptedTouch = true;
          }
          _activePointerId = pointer;
          _isActivePointerStylus = true;
          _isDeferred = false;
          _deferredSampleCount = 0;
          _downTimeStamp = timeStamp;
          return PalmFilterAction.accept;
        }

        // Enforce dominant-pointer lock for non-stylus pointers.
        if (_activePointerId != null && _activePointerId != pointer) {
          return PalmFilterAction.ignore;
        }

        if (kind == PointerDeviceKind.touch) {
          if (_isOversized(radiusMajor: radiusMajor, size: size)) {
            return PalmFilterAction.ignore;
          }
          _activePointerId = pointer;
          _isActivePointerStylus = false;
          _isDeferred = true;
          _deferredSampleCount = 1;
          _downTimeStamp = timeStamp;
          return PalmFilterAction.defer;
        }

        // Non-touch, non-stylus inputs (e.g. mouse, trackpad).
        _activePointerId = pointer;
        _isActivePointerStylus = false;
        _isDeferred = false;
        _deferredSampleCount = 0;
        _downTimeStamp = timeStamp;
        return PalmFilterAction.accept;
    }
  }

  /// Processes a pointer-move event and returns the resulting [PalmFilterAction].
  PalmFilterAction onPointerMove({
    required int pointer,
    required PointerDeviceKind kind,
    double radiusMajor = 0.0,
    double size = 0.0,
    Duration timeStamp = Duration.zero,
  }) {
    switch (mode) {
      case PalmRejectionMode.off:
        return PalmFilterAction.accept;

      case PalmRejectionMode.activeStylusOnly:
        if (_activePointerId != pointer) {
          return PalmFilterAction.ignore;
        }
        return isStylus(kind)
            ? PalmFilterAction.accept
            : PalmFilterAction.ignore;

      case PalmRejectionMode.experimentalRadius:
        if (_activePointerId != pointer) {
          return PalmFilterAction.ignore;
        }
        if (isStylus(kind)) {
          return PalmFilterAction.accept;
        }
        if (kind == PointerDeviceKind.touch) {
          if (_isOversized(radiusMajor: radiusMajor, size: size)) {
            _clearActive();
            return PalmFilterAction.discard;
          }
          if (_isDeferred) {
            _deferredSampleCount++;
            final elapsedReached = _downTimeStamp != Duration.zero &&
                timeStamp > _downTimeStamp &&
                (timeStamp - _downTimeStamp) >= deferralDuration;
            if (_deferredSampleCount >= deferralSamples || elapsedReached) {
              _isDeferred = false;
              return PalmFilterAction.commit;
            }
            return PalmFilterAction.defer;
          }
        }
        return PalmFilterAction.accept;
    }
  }

  /// Processes a pointer-up event and returns the resulting [PalmFilterAction].
  PalmFilterAction onPointerUp({
    required int pointer,
    required PointerDeviceKind kind,
    double radiusMajor = 0.0,
    double size = 0.0,
    Duration timeStamp = Duration.zero,
  }) {
    switch (mode) {
      case PalmRejectionMode.off:
        if (_activePointerId == pointer) {
          _clearActive();
        }
        return PalmFilterAction.accept;

      case PalmRejectionMode.activeStylusOnly:
        if (_activePointerId != pointer) {
          return PalmFilterAction.ignore;
        }
        _clearActive();
        return isStylus(kind)
            ? PalmFilterAction.accept
            : PalmFilterAction.ignore;

      case PalmRejectionMode.experimentalRadius:
        if (_activePointerId != pointer) {
          return PalmFilterAction.ignore;
        }
        if (isStylus(kind)) {
          _clearActive();
          return PalmFilterAction.accept;
        }
        if (kind == PointerDeviceKind.touch) {
          if (_isOversized(radiusMajor: radiusMajor, size: size)) {
            _clearActive();
            return PalmFilterAction.discard;
          }
          final wasDeferred = _isDeferred;
          _clearActive();
          return wasDeferred
              ? PalmFilterAction.commit
              : PalmFilterAction.accept;
        }
        _clearActive();
        return PalmFilterAction.accept;
    }
  }

  /// Processes a pointer-cancel event and discards the active/deferred stroke.
  PalmFilterAction onPointerCancel({required int pointer}) {
    if (_activePointerId != pointer) {
      return PalmFilterAction.ignore;
    }
    _clearActive();
    return PalmFilterAction.discard;
  }

  /// Clears all active pointer tracking and deferral state.
  void reset() {
    _clearActive();
    _preemptedTouch = false;
  }

  bool _isOversized({
    required double radiusMajor,
    required double size,
  }) {
    final radiusExceeded = radiusMajor > 0 && radiusMajor > maxTouchRadius;
    final sizeExceeded = size > 0 && size > maxTouchSize;
    return radiusExceeded || sizeExceeded;
  }

  void _clearActive() {
    _activePointerId = null;
    _isActivePointerStylus = false;
    _isDeferred = false;
    _deferredSampleCount = 0;
    _downTimeStamp = Duration.zero;
  }
}
