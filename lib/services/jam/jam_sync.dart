import 'jam_protocol.dart';

class JamSync {
  /// Above this gap the guest jumps straight to the host position.
  static const int seekThresholdMs = 350;

  /// Below this gap the guest plays at normal speed.
  static const int deadbandMs = 60;

  /// Largest temporary speed adjustment used to close a small gap.
  static const double maxRateDelta = 0.05;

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

  static bool needsSeek(int driftMs) => driftMs.abs() > seekThresholdMs;

  /// Playback rate that closes [driftMs] smoothly: ahead slows down, behind
  /// speeds up. Returns 1.0 when a seek is needed or the gap is negligible.
  static double rateForDrift(int driftMs) {
    if (needsSeek(driftMs) || driftMs.abs() <= deadbandMs) return 1.0;
    final delta = (-driftMs / 2000).clamp(-maxRateDelta, maxRateDelta);
    return 1 + delta;
  }
}
