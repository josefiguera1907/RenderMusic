import 'jam_protocol.dart';

class JamSync {
  static const int seekThresholdMs = 1500;
  static const int nudgeThresholdMs = 250;

  static int expectedPositionMs(JamState state, int hostNowMs) {
    if (!state.playing) return state.positionMs;
    final elapsed = hostNowMs - state.hostTimeMs;
    var expected = state.positionMs + (elapsed < 0 ? 0 : elapsed);
    final seconds = state.current?.song.duration;
    if (seconds != null && seconds > 0 && expected > seconds * 1000) {
      expected = seconds * 1000;
    }
    return expected;
  }

  static int rateModeFor(int driftMs) {
    if (driftMs.abs() > seekThresholdMs) return 2;
    if (driftMs > nudgeThresholdMs) return -1;
    if (driftMs < -nudgeThresholdMs) return 1;
    return 0;
  }

  static double rateFor(int mode) => mode == 0 ? 1.0 : (mode < 0 ? 0.98 : 1.02);
}
