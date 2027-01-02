import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;

import '../../models/song.dart';

class JamMember {
  final String id;
  final String name;
  final bool host;

  const JamMember({required this.id, required this.name, this.host = false});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'host': host};

  factory JamMember.fromJson(Map<String, dynamic> json) => JamMember(
    id: json['id'] as String,
    name: json['name'] as String,
    host: json['host'] as bool? ?? false,
  );
}

class JamEntry {
  final Song song;
  final String addedBy;

  const JamEntry({required this.song, required this.addedBy});

  Map<String, dynamic> toJson() => {'song': song.toJson(), 'by': addedBy};

  factory JamEntry.fromJson(Map<String, dynamic> json) => JamEntry(
    song: Song.fromJson(json['song'] as Map<String, dynamic>),
    addedBy: json['by'] as String,
  );
}

class JamState {
  final int revision;
  final String hostId;
  final List<JamMember> members;
  final List<JamEntry> queue;
  final int currentIndex;
  final int positionMs;
  final bool playing;
  final int hostTimeMs;
  final bool everyoneControls;
  final String serverHash;

  const JamState({
    required this.revision,
    required this.hostId,
    required this.members,
    required this.queue,
    required this.currentIndex,
    required this.positionMs,
    required this.playing,
    required this.hostTimeMs,
    required this.everyoneControls,
    required this.serverHash,
  });

  static const JamState empty = JamState(
    revision: 0,
    hostId: '',
    members: [],
    queue: [],
    currentIndex: -1,
    positionMs: 0,
    playing: false,
    hostTimeMs: 0,
    everyoneControls: true,
    serverHash: '',
  );

  JamEntry? get current => currentIndex >= 0 && currentIndex < queue.length
      ? queue[currentIndex]
      : null;

  JamMember? member(String id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'rev': revision,
    'host': hostId,
    'members': members.map((m) => m.toJson()).toList(),
    'queue': queue.map((e) => e.toJson()).toList(),
    'idx': currentIndex,
    'pos': positionMs,
    'playing': playing,
    'now': hostTimeMs,
    'open': everyoneControls,
    'server': serverHash,
  };

  factory JamState.fromJson(Map<String, dynamic> json) => JamState(
    revision: json['rev'] as int? ?? 0,
    hostId: json['host'] as String? ?? '',
    members: (json['members'] as List? ?? [])
        .map((m) => JamMember.fromJson(m as Map<String, dynamic>))
        .toList(),
    queue: (json['queue'] as List? ?? [])
        .map((e) => JamEntry.fromJson(e as Map<String, dynamic>))
        .toList(),
    currentIndex: json['idx'] as int? ?? -1,
    positionMs: json['pos'] as int? ?? 0,
    playing: json['playing'] as bool? ?? false,
    hostTimeMs: json['now'] as int? ?? 0,
    everyoneControls: json['open'] as bool? ?? true,
    serverHash: json['server'] as String? ?? '',
  );
}

class JamMessage {
  final String type;
  final Map<String, dynamic> payload;

  const JamMessage(this.type, [this.payload = const {}]);

  static const String hello = 'hello';
  static const String welcome = 'welcome';
  static const String state = 'state';
  static const String enqueue = 'enqueue';
  static const String queuePlay = 'queuePlay';
  static const String dequeue = 'dequeue';
  static const String play = 'play';
  static const String pause = 'pause';
  static const String resume = 'resume';
  static const String skip = 'skip';
  static const String seek = 'seek';
  static const String reaction = 'reaction';
  static const String ping = 'ping';
  static const String pong = 'pong';
  static const String leave = 'leave';
  static const String ended = 'ended';
  static const String kicked = 'kicked';
  static const String error = 'error';

  String encode() => jsonEncode({'t': type, ...payload});

  factory JamMessage.parse(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final type = map.remove('t') as String? ?? '';
    return JamMessage(type, map);
  }
}

class JamLink {
  final String host;
  final int port;
  final String token;

  const JamLink({required this.host, required this.port, required this.token});

  String get uri =>
      'rendermusic://jam?h=${Uri.encodeComponent(host)}&p=$port&t=${Uri.encodeComponent(token)}';

  String get wsUrl => 'ws://$host:$port/jam?t=${Uri.encodeComponent(token)}';

  static JamLink? parse(String input) {
    var text = input.trim();
    if (text.isEmpty) return null;
    if (text.startsWith('rendermusic://')) {
      final uri = Uri.tryParse(text);
      if (uri == null) return null;
      return JamLink(
        host: uri.queryParameters['h'] ?? '',
        port: int.tryParse(uri.queryParameters['p'] ?? '') ?? 0,
        token: uri.queryParameters['t'] ?? '',
      );
    }
    text = text.replaceFirst(RegExp(r'^wss?://'), '');
    final match = RegExp(r'^([^:/\s]+):(\d{1,5})[/:?\s]+([A-Za-z0-9_-]{8,})$')
        .firstMatch(text);
    if (match == null) return null;
    return JamLink(
      host: match.group(1)!,
      port: int.parse(match.group(2)!),
      token: match.group(3)!,
    );
  }

  bool get isValid =>
      host.isNotEmpty && port > 0 && port < 65536 && token.length >= 8;

  static String serverHash(String serverUrl) {
    final normalized = serverUrl.trim().toLowerCase().replaceAll(
      RegExp(r'/+$'),
      '',
    );
    return crypto.md5.convert(utf8.encode(normalized)).toString();
  }

  static bool isLanHost(String host) {
    final h = host.trim().toLowerCase();
    if (h.isEmpty) return false;
    if (h == 'localhost' || h == '::1') return true;
    if (h.contains(':')) {
      return h.startsWith('fc') || h.startsWith('fd') || h.startsWith('fe80:');
    }
    final match = RegExp(
      r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$',
    ).firstMatch(h);
    if (match == null) return false;
    final a = int.parse(match.group(1)!);
    final b = int.parse(match.group(2)!);
    return a == 10 ||
        a == 127 ||
        (a == 169 && b == 254) ||
        (a == 192 && b == 168) ||
        (a == 172 && b >= 16 && b <= 31);
  }
}
