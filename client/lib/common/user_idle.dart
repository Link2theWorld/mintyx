import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

Duration? readUserIdle() {
  if (Platform.isMacOS) return _macOSIdle();
  if (Platform.isWindows) return _windowsIdle();
  return null;
}

/// The hardware's own events, so an agent moving the pointer does not count.
const _hidSystemState = 1;
const _anyInput = 0xFFFFFFFF;

final _secondsSinceLastEvent =
    DynamicLibrary.open(
      '/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics',
    ).lookupFunction<Double Function(Int32, Uint32), double Function(int, int)>(
      'CGEventSourceSecondsSinceLastEventType',
    );

Duration? _macOSIdle() {
  final seconds = _secondsSinceLastEvent(_hidSystemState, _anyInput);
  return seconds.isFinite && seconds >= 0
      ? Duration(milliseconds: (seconds * 1000).round())
      : null;
}

final class _LastInput extends Struct {
  @Uint32()
  external int size;

  @Uint32()
  external int tick;
}

Duration? _windowsIdle() {
  final read = DynamicLibrary.open('user32.dll')
      .lookupFunction<
        Int32 Function(Pointer<_LastInput>),
        int Function(Pointer<_LastInput>)
      >('GetLastInputInfo');
  final tickCount = DynamicLibrary.open(
    'kernel32.dll',
  ).lookupFunction<Uint32 Function(), int Function()>('GetTickCount');
  final input = calloc<_LastInput>()..ref.size = sizeOf<_LastInput>();
  try {
    if (read(input) == 0) return null;
    // Both wrap at 32 bits, every 49 days.
    return Duration(milliseconds: (tickCount() - input.ref.tick) & 0xFFFFFFFF);
  } finally {
    calloc.free(input);
  }
}
