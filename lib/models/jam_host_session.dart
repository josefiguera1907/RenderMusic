import 'song.dart';

/// What the host of a Jam keeps in local storage so a page reload can put the
/// Jam back together: the room, the shared queue and where it was.
class JamHostSession {
  const JamHostSession({
    required this.relay,
    required this.token,
    required this.serverHash,
    required this.everyoneControls,
    required this.addedBy,
    required this.queue,
    required this.index,
    required this.positionMs,
    required this.playing,
    required this.savedAtMs,
  });

  /// Base WebSocket URL of the relay the room lives on.
  final String relay;
  final String token;
  final String serverHash;
  final bool everyoneControls;

  /// Who added each song, by song id.
  final Map<String, String> addedBy;
  final List<Song> queue;
  final int index;
  final int positionMs;
  final bool playing;

  /// Wall clock (ms) at which the position was read.
  final int savedAtMs;

  Song? get current => index >= 0 && index < queue.length ? queue[index] : null;

  /// Where the queue is at [nowMs]: the saved position plus whatever played
  /// since, never past the end of the song.
  int expectedPositionMs(int nowMs) {
    var expected = positionMs;
    if (playing && nowMs > savedAtMs) expected += nowMs - savedAtMs;
    if (expected < 0) expected = 0;
    final seconds = current?.duration;
    if (seconds != null && seconds > 0 && expected > seconds * 1000) {
      expected = seconds * 1000;
    }
    return expected;
  }

  Map<String, dynamic> toJson() => {
    'relay': relay,
    'token': token,
    'server': serverHash,
    'open': everyoneControls,
    'addedBy': addedBy,
    'queue': queue.map((s) => s.toJson()).toList(),
    'idx': index,
    'pos': positionMs,
    'playing': playing,
    'at': savedAtMs,
  };

  factory JamHostSession.fromJson(Map<String, dynamic> json) => JamHostSession(
    relay: json['relay'] as String? ?? '',
    token: json['token'] as String? ?? '',
    serverHash: json['server'] as String? ?? '',
    everyoneControls: json['open'] as bool? ?? true,
    addedBy: (json['addedBy'] as Map<String, dynamic>? ?? {}).cast<String, String>(),
    queue:
        (json['queue'] as List? ?? [])
            .map((s) => Song.fromJson(s as Map<String, dynamic>))
            .toList(),
    index: json['idx'] as int? ?? -1,
    positionMs: json['pos'] as int? ?? 0,
    playing: json['playing'] as bool? ?? false,
    savedAtMs: json['at'] as int? ?? 0,
  );
}
