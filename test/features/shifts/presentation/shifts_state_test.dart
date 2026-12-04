import 'package:flutter_test/flutter_test.dart';

import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';

void main() {
  test('replacementShiftId survives a candidate reset', () {
    final state = const ShiftsState().copyWith(
      clearCandidates: true,
      replacementShiftId: 'shift-123',
    );
    expect(state.replacementShiftId, 'shift-123');
  });

  test('clearing candidates drops the replacement shift when not provided', () {
    const state = ShiftsState(replacementShiftId: 'shift-123');
    final cleared = state.copyWith(clearCandidates: true);
    expect(cleared.replacementShiftId, isNull);
  });
}
