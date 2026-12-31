import 'package:flutter_test/flutter_test.dart';
import 'package:subsonic/providers/player_provider.dart';
import 'package:subsonic/widgets/sleep_timer_button.dart';

void main() {
  test('offers the requested durations', () {
    expect(
      PlayerProvider.sleepTimerOptions.map((d) => d.inMinutes),
      [5, 10, 15, 30, 60],
    );
  });

  test('formats the remaining time', () {
    expect(PlayerProvider.formatSleepRemaining(const Duration(minutes: 5)), '05:00');
    expect(PlayerProvider.formatSleepRemaining(const Duration(seconds: 59)), '00:59');
    expect(
      PlayerProvider.formatSleepRemaining(const Duration(hours: 1, seconds: 5)),
      '1:00:05',
    );
    expect(PlayerProvider.formatSleepRemaining(const Duration(seconds: -3)), '0:00');
  });

  test('short label fits the mini player badge', () {
    expect(SleepTimerButton.shortLabel(const Duration(minutes: 4, seconds: 59)), '4m');
    expect(SleepTimerButton.shortLabel(const Duration(seconds: 45)), '45s');
    expect(SleepTimerButton.shortLabel(const Duration(minutes: 60)), '1h');
  });
}
