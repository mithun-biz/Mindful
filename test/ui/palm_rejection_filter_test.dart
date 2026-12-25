import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindful/core/enums/palm_rejection_mode.dart';
import 'package:mindful/ui/screens/notes/palm_rejection_filter.dart';

void main() {
  group('PalmRejectionFilter.isStylus', () {
    test('recognizes stylus and invertedStylus only', () {
      expect(PalmRejectionFilter.isStylus(PointerDeviceKind.stylus), isTrue);
      expect(
        PalmRejectionFilter.isStylus(PointerDeviceKind.invertedStylus),
        isTrue,
      );
      expect(PalmRejectionFilter.isStylus(PointerDeviceKind.touch), isFalse);
      expect(PalmRejectionFilter.isStylus(PointerDeviceKind.mouse), isFalse);
      expect(PalmRejectionFilter.isStylus(PointerDeviceKind.trackpad), isFalse);
    });
  });

  group('PalmRejectionMode.off', () {
    test('accepts touch and stylus pointers unconditionally', () {
      final filter = PalmRejectionFilter(mode: PalmRejectionMode.off);

      expect(
        filter.onPointerDown(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          radiusMajor: 80.0,
          size: 0.9,
        ),
        PalmFilterAction.accept,
      );
      expect(filter.activePointerId, 1);
      expect(filter.isActivePointerStylus, isFalse);
      expect(filter.isDeferred, isFalse);
      expect(
        filter.onPointerMove(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          radiusMajor: 90.0,
          size: 1.0,
        ),
        PalmFilterAction.accept,
      );
      expect(
        filter.onPointerUp(pointer: 1, kind: PointerDeviceKind.touch),
        PalmFilterAction.accept,
      );
      expect(filter.activePointerId, isNull);

      expect(
        filter.onPointerDown(pointer: 2, kind: PointerDeviceKind.stylus),
        PalmFilterAction.accept,
      );
      expect(filter.activePointerId, 2);
      expect(filter.isActivePointerStylus, isTrue);
      expect(
        filter.onPointerMove(pointer: 2, kind: PointerDeviceKind.stylus),
        PalmFilterAction.accept,
      );
      expect(
        filter.onPointerUp(pointer: 2, kind: PointerDeviceKind.stylus),
        PalmFilterAction.accept,
      );
      expect(filter.activePointerId, isNull);
    });
  });

  group('PalmRejectionMode.activeStylusOnly', () {
    test('accepts stylus and invertedStylus, rejects touch', () {
      final filter =
          PalmRejectionFilter(mode: PalmRejectionMode.activeStylusOnly);

      expect(
        filter.onPointerDown(pointer: 1, kind: PointerDeviceKind.touch),
        PalmFilterAction.ignore,
      );
      expect(filter.activePointerId, isNull);
      expect(
        filter.onPointerMove(pointer: 1, kind: PointerDeviceKind.touch),
        PalmFilterAction.ignore,
      );
      expect(
        filter.onPointerUp(pointer: 1, kind: PointerDeviceKind.touch),
        PalmFilterAction.ignore,
      );

      expect(
        filter.onPointerDown(pointer: 2, kind: PointerDeviceKind.stylus),
        PalmFilterAction.accept,
      );
      expect(filter.isActivePointerStylus, isTrue);
      expect(
        filter.onPointerDown(
          pointer: 3,
          kind: PointerDeviceKind.invertedStylus,
        ),
        PalmFilterAction.ignore,
      );
      expect(
        filter.onPointerMove(pointer: 2, kind: PointerDeviceKind.stylus),
        PalmFilterAction.accept,
      );
      expect(
        filter.onPointerUp(pointer: 2, kind: PointerDeviceKind.stylus),
        PalmFilterAction.accept,
      );
      expect(filter.activePointerId, isNull);

      expect(
        filter.onPointerDown(
          pointer: 4,
          kind: PointerDeviceKind.invertedStylus,
        ),
        PalmFilterAction.accept,
      );
      expect(
        filter.onPointerMove(
          pointer: 4,
          kind: PointerDeviceKind.invertedStylus,
        ),
        PalmFilterAction.accept,
      );
      expect(
        filter.onPointerUp(
          pointer: 4,
          kind: PointerDeviceKind.invertedStylus,
        ),
        PalmFilterAction.accept,
      );
    });
  });

  group('PalmRejectionMode.experimentalRadius', () {
    late PalmRejectionFilter filter;

    setUp(() {
      filter = PalmRejectionFilter(
        mode: PalmRejectionMode.experimentalRadius,
        maxTouchRadius: 18.0,
        maxTouchSize: 0.08,
        deferralSamples: 3,
        deferralDuration: const Duration(milliseconds: 35),
      );
    });

    test('accepts active stylus regardless of large radius or size', () {
      expect(
        filter.onPointerDown(
          pointer: 10,
          kind: PointerDeviceKind.stylus,
          radiusMajor: 100.0,
          size: 0.95,
        ),
        PalmFilterAction.accept,
      );
      expect(filter.isDeferred, isFalse);
      expect(filter.isActivePointerStylus, isTrue);
      expect(
        filter.onPointerMove(
          pointer: 10,
          kind: PointerDeviceKind.stylus,
          radiusMajor: 120.0,
          size: 1.0,
        ),
        PalmFilterAction.accept,
      );
      expect(
        filter.onPointerUp(
          pointer: 10,
          kind: PointerDeviceKind.stylus,
          radiusMajor: 120.0,
          size: 1.0,
        ),
        PalmFilterAction.accept,
      );
      expect(filter.activePointerId, isNull);
    });

    test('rejects touch when radiusMajor or size exceeds threshold (> 0)', () {
      expect(
        filter.onPointerDown(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          radiusMajor: 18.1,
          size: 0.02,
        ),
        PalmFilterAction.ignore,
      );
      expect(filter.activePointerId, isNull);

      expect(
        filter.onPointerDown(
          pointer: 2,
          kind: PointerDeviceKind.touch,
          radiusMajor: 10.0,
          size: 0.09,
        ),
        PalmFilterAction.ignore,
      );
      expect(filter.activePointerId, isNull);

      // Exact boundary values and unreported (0) values are accepted (deferred).
      expect(
        filter.onPointerDown(
          pointer: 3,
          kind: PointerDeviceKind.touch,
          radiusMajor: 18.0,
          size: 0.08,
        ),
        PalmFilterAction.defer,
      );
      expect(filter.activePointerId, 3);
      filter.reset();

      expect(
        filter.onPointerDown(
          pointer: 4,
          kind: PointerDeviceKind.touch,
          radiusMajor: 0.0,
          size: 0.0,
        ),
        PalmFilterAction.defer,
      );
      expect(filter.activePointerId, 4);
    });

    test('defers initial touch samples then commits on sample count', () {
      expect(
        filter.onPointerDown(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          radiusMajor: 8.0,
          size: 0.03,
          timeStamp: const Duration(milliseconds: 100),
        ),
        PalmFilterAction.defer,
      );
      expect(filter.isDeferred, isTrue);

      expect(
        filter.onPointerMove(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          radiusMajor: 8.0,
          size: 0.03,
          timeStamp: const Duration(milliseconds: 110),
        ),
        PalmFilterAction.defer,
      );
      expect(filter.isDeferred, isTrue);

      // 3rd sample reaches deferralSamples -> commit.
      expect(
        filter.onPointerMove(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          radiusMajor: 8.0,
          size: 0.03,
          timeStamp: const Duration(milliseconds: 120),
        ),
        PalmFilterAction.commit,
      );
      expect(filter.isDeferred, isFalse);

      // Subsequent move events accept directly.
      expect(
        filter.onPointerMove(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          radiusMajor: 9.0,
          size: 0.04,
          timeStamp: const Duration(milliseconds: 130),
        ),
        PalmFilterAction.accept,
      );
      expect(
        filter.onPointerUp(pointer: 1, kind: PointerDeviceKind.touch),
        PalmFilterAction.accept,
      );
      expect(filter.activePointerId, isNull);
    });

    test('commits deferred touch when deferralDuration elapses', () {
      expect(
        filter.onPointerDown(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          timeStamp: const Duration(milliseconds: 100),
        ),
        PalmFilterAction.defer,
      );
      expect(
        filter.onPointerMove(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          timeStamp: const Duration(milliseconds: 135),
        ),
        PalmFilterAction.commit,
      );
      expect(filter.isDeferred, isFalse);
    });

    test('commits short deferred touch tap on pointer up', () {
      expect(
        filter.onPointerDown(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          radiusMajor: 6.0,
        ),
        PalmFilterAction.defer,
      );
      expect(
        filter.onPointerUp(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          radiusMajor: 6.0,
        ),
        PalmFilterAction.commit,
      );
      expect(filter.activePointerId, isNull);
      expect(filter.isDeferred, isFalse);
    });

    test('enforces dominant-pointer lock against secondary touch pointers', () {
      expect(
        filter.onPointerDown(pointer: 1, kind: PointerDeviceKind.touch),
        PalmFilterAction.defer,
      );
      expect(
        filter.onPointerDown(pointer: 2, kind: PointerDeviceKind.touch),
        PalmFilterAction.ignore,
      );
      expect(
        filter.onPointerMove(pointer: 2, kind: PointerDeviceKind.touch),
        PalmFilterAction.ignore,
      );
      expect(
        filter.onPointerUp(pointer: 2, kind: PointerDeviceKind.touch),
        PalmFilterAction.ignore,
      );
      expect(filter.onPointerCancel(pointer: 2), PalmFilterAction.ignore);
      expect(filter.activePointerId, 1);
    });

    test('yields discard on onPointerCancel during deferral and after commit',
        () {
      // During deferral.
      expect(
        filter.onPointerDown(pointer: 1, kind: PointerDeviceKind.touch),
        PalmFilterAction.defer,
      );
      expect(filter.onPointerCancel(pointer: 1), PalmFilterAction.discard);
      expect(filter.activePointerId, isNull);
      expect(filter.isDeferred, isFalse);

      // After commit.
      expect(
        filter.onPointerDown(pointer: 2, kind: PointerDeviceKind.touch),
        PalmFilterAction.defer,
      );
      expect(
        filter.onPointerMove(pointer: 2, kind: PointerDeviceKind.touch),
        PalmFilterAction.defer,
      );
      expect(
        filter.onPointerMove(pointer: 2, kind: PointerDeviceKind.touch),
        PalmFilterAction.commit,
      );
      expect(filter.onPointerCancel(pointer: 2), PalmFilterAction.discard);
      expect(filter.activePointerId, isNull);
    });

    test('yields discard on mid-stroke radius or size spike', () {
      // Radius spike during deferral.
      expect(
        filter.onPointerDown(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          radiusMajor: 8.0,
        ),
        PalmFilterAction.defer,
      );
      expect(
        filter.onPointerMove(
          pointer: 1,
          kind: PointerDeviceKind.touch,
          radiusMajor: 25.0,
        ),
        PalmFilterAction.discard,
      );
      expect(filter.activePointerId, isNull);
      expect(filter.isDeferred, isFalse);

      // Size spike after commit.
      expect(
        filter.onPointerDown(
          pointer: 2,
          kind: PointerDeviceKind.touch,
          size: 0.03,
        ),
        PalmFilterAction.defer,
      );
      expect(
        filter.onPointerMove(
          pointer: 2,
          kind: PointerDeviceKind.touch,
          size: 0.03,
        ),
        PalmFilterAction.defer,
      );
      expect(
        filter.onPointerMove(
          pointer: 2,
          kind: PointerDeviceKind.touch,
          size: 0.03,
        ),
        PalmFilterAction.commit,
      );
      expect(
        filter.onPointerMove(
          pointer: 2,
          kind: PointerDeviceKind.touch,
          size: 0.2,
        ),
        PalmFilterAction.discard,
      );
      expect(filter.activePointerId, isNull);

      // Oversized touch on pointer up also discards.
      expect(
        filter.onPointerDown(
          pointer: 3,
          kind: PointerDeviceKind.touch,
          radiusMajor: 8.0,
        ),
        PalmFilterAction.defer,
      );
      expect(
        filter.onPointerUp(
          pointer: 3,
          kind: PointerDeviceKind.touch,
          radiusMajor: 40.0,
        ),
        PalmFilterAction.discard,
      );
      expect(filter.activePointerId, isNull);
    });

    test('allows active stylus to preempt active touch pointer', () {
      expect(
        filter.onPointerDown(pointer: 1, kind: PointerDeviceKind.touch),
        PalmFilterAction.defer,
      );
      expect(filter.consumePreemptedTouch(), isFalse);

      expect(
        filter.onPointerDown(pointer: 2, kind: PointerDeviceKind.stylus),
        PalmFilterAction.accept,
      );
      expect(filter.activePointerId, 2);
      expect(filter.isActivePointerStylus, isTrue);
      expect(filter.isDeferred, isFalse);
      expect(filter.consumePreemptedTouch(), isTrue);
      // Flag clears after first consume.
      expect(filter.consumePreemptedTouch(), isFalse);

      // Preempted touch events are now ignored.
      expect(
        filter.onPointerMove(pointer: 1, kind: PointerDeviceKind.touch),
        PalmFilterAction.ignore,
      );
      expect(
        filter.onPointerCancel(pointer: 1),
        PalmFilterAction.ignore,
      );
      // Secondary stylus cannot preempt the active stylus.
      expect(
        filter.onPointerDown(
          pointer: 3,
          kind: PointerDeviceKind.invertedStylus,
        ),
        PalmFilterAction.ignore,
      );
    });

    test('accepts mouse input immediately without deferral', () {
      expect(
        filter.onPointerDown(pointer: 7, kind: PointerDeviceKind.mouse),
        PalmFilterAction.accept,
      );
      expect(filter.isDeferred, isFalse);
      expect(filter.isActivePointerStylus, isFalse);
      expect(
        filter.onPointerUp(pointer: 7, kind: PointerDeviceKind.mouse),
        PalmFilterAction.accept,
      );
      expect(filter.activePointerId, isNull);
    });

    test('reset clears active pointer, deferral, and preempted state', () {
      filter.onPointerDown(pointer: 1, kind: PointerDeviceKind.touch);
      filter.onPointerDown(pointer: 2, kind: PointerDeviceKind.stylus);
      expect(filter.activePointerId, 2);
      expect(filter.isActivePointerStylus, isTrue);

      filter.reset();

      expect(filter.activePointerId, isNull);
      expect(filter.isActivePointerStylus, isFalse);
      expect(filter.isDeferred, isFalse);
      expect(filter.consumePreemptedTouch(), isFalse);

      // Filter accepts fresh touch immediately after reset.
      expect(
        filter.onPointerDown(pointer: 3, kind: PointerDeviceKind.touch),
        PalmFilterAction.defer,
      );
      expect(filter.activePointerId, 3);
      expect(filter.isDeferred, isTrue);
    });
  });
}
