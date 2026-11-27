import 'dart:ffi' show Abi;

/// Whether this is a 32-bit ARM Android device, which needs its own APK.
bool get isAndroidArm32 => Abi.current() == Abi.androidArm;
