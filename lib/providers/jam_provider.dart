import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/song.dart';
import '../providers/player_provider.dart';
import '../services/jam/jam_client.dart';
import '../services/jam/jam_protocol.dart';
import '../services/jam/jam_server.dart';
import '../services/jam/jam_sync.dart';

export '../services/jam/jam_protocol.dart' show JamMember, JamState, JamEntry;
export '../services/jam/jam_client.dart' show JamClientStatus;

enum JamRole { none, host, guest }

class JamReaction {
  final String emoji;
  final String from;
  final DateTime at;

  const JamReaction(this.emoji, this.from, this.at);
}

class JamProvider extends ChangeNotifier {
  static const List<String> reactionEmoji = ['👍', '❤️', '🔥', '😂', '🎉'];

  JamRole _role = JamRole.none;
  JamState _state = JamState.empty;
  String? _error;
  String? _notice;
  final List<JamReaction> _reactions = [];
  final Map<String, String> _addedBy = {};

  JamServer? _server;
  JamClient? _client;
  PlayerProvider? _player;
  String _serverHash = '';
  int _revision = 0;
  double _rate = 1;
  bool _applying = false;
  JamState? _pending;
  int _lastPosMs = 0;
  DateTime? _lastSeekAt;
  double? _driftAvg;
  String _lastSongId = '';
  bool _lastPlaying = false;
  String _lastQueueKey = '';
  Timer? _hostTick;
  Timer? _guestTick;
  Timer? _debounce;
  StreamSubscription? _clientMessages;
  StreamSubscription? _clientStatus;
  StreamSubscription? _posSub;

  JamRole get role => _role;
  JamState get state => _state;
  String? get error => _error;
  String? get notice => _notice;
  bool get isActive => _role != JamRole.none;
  bool get isHost => _role == JamRole.host;
  bool get isGuest => _role == JamRole.guest;
  int get port => _server?.port ?? 0;
  String get token => _server?.token ?? '';
  List<JamReaction> get reactions => List.unmodifiable(_reactions);

  List<JamReaction> get liveReactions {
    final now = DateTime.now();
    return _reactions.where((r) => now.difference(r.at).inSeconds < 5).toList();
  }

  /// Where Jams hosted over the internet are relayed.
  static String get relayUrl => JamLink.relayUrl;

  /// The room lives on the relay instead of this machine.
  bool get isRelay => _server?.relayUrl != null;

  /// Invite link of a Jam hosted through the relay.
  String? get inviteLink {
    final url = _server?.relayUrl;
    return url == null ? null : JamLink.viaRelay(url, token).uri;
  }

  String linkFor(String address) =>
      JamLink(host: address, port: port, token: token).uri;

  static Future<List<String>> localAddresses() async {
    if (kIsWeb) return const [];
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    );
    final addresses = <String>[];
    for (final iface in interfaces) {
      for (final addr in iface.addresses) {
        if (addr.isLoopback || addr.address.startsWith('169.254.')) continue;
        addresses.add(addr.address);
      }
    }
    addresses.sort((a, b) => _addressRank(a).compareTo(_addressRank(b)));
    return addresses;
  }

  static int _addressRank(String address) {
    if (address.startsWith('100.')) return 0;
    if (address.startsWith('192.168.') || address.startsWith('10.')) return 1;
    if (address.startsWith('172.')) return 2;
    return 3;
  }

  void clearMessages() {
    _error = null;
    _notice = null;
    notifyListeners();
  }

  Future<void> startJam(
    PlayerProvider player, {
    required String userName,
    required String serverUrl,
    bool viaRelay = false,
  }) async {
    if (_role != JamRole.none) return;
    _error = null;
    if (!viaRelay && kIsWeb) {
      _error =
          'Hosting on your network is not available in the web version. '
          'Start the Jam over the internet instead.';
      notifyListeners();
      return;
    }
    _player = player;
    _serverHash = JamLink.serverHash(serverUrl);
    final server = JamServer(hostName: userName, serverHash: _serverHash);
    server.onRequest = _onGuestRequest;
    server.onMembersChanged = () => _scheduleBroadcast();
    server.onRelayLost = _relayLost;
    try {
      if (viaRelay) {
        await server.startRelay(relayUrl);
      } else {
        await server.start();
      }
    } catch (e) {
      _error = 'Could not start the Jam: $e';
      notifyListeners();
      return;
    }
    _server = server;
    _role = JamRole.host;
    _addedBy.clear();
    for (final song in player.queue) {
      _addedBy[song.id] = server.hostId;
    }
    _posSub = player.service.positionStream.listen((pos) {
      _lastPosMs = pos.inMilliseconds;
    });
    player.addListener(_playerChanged);
    player.jamControl = _hostControl;
    player.jamAutoAdvance = true;
    _hostTick = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _broadcastState(),
    );
    _snapshotPlayer();
    notifyListeners();
    _broadcastState();
  }

  Future<void> joinJam(
    String input,
    PlayerProvider player, {
    required String userName,
    required String serverUrl,
  }) async {
    if (_role != JamRole.none) return;
    _error = null;
    final link = JamLink.parse(input);
    if (link == null || !link.isValid) {
      _error = 'That is not a valid Jam link';
      notifyListeners();
      return;
    }
    _error = null;
    _notice = 'Connecting to ${link.host}…';
    _player = player;
    _serverHash = JamLink.serverHash(serverUrl);
    final client = JamClient(
      link: link,
      name: userName,
      serverHash: _serverHash,
    );
    _client = client;
    _role = JamRole.guest;
    _clientMessages = client.messages.listen(_onMessage);
    _clientStatus = client.status.listen(_onStatus);
    player.jamControl = _guestControl;
    player.jamAutoAdvance = false;
    _guestTick = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _guestSync(),
    );
    notifyListeners();
    await client.connect();
  }

  Future<void> leave() async {
    if (_role == JamRole.none) return;
    final player = _player;
    _posSub?.cancel();
    _posSub = null;
    _hostTick?.cancel();
    _guestTick?.cancel();
    _debounce?.cancel();
    _clientMessages?.cancel();
    _clientStatus?.cancel();
    if (player != null) {
      player.removeListener(_playerChanged);
      player.jamControl = null;
      player.jamAutoAdvance = true;
      if (_rate != 1) await player.setJamRate(1);
      _rate = 1;
    }
    final server = _server;
    final client = _client;
    _server = null;
    _client = null;
    _role = JamRole.none;
    _state = JamState.empty;
    _addedBy.clear();
    _reactions.clear();
    _lastSeekAt = null;
    _driftAvg = null;
    _applying = false;
    _pending = null;
    _revision = 0;
    notifyListeners();
    await server?.stop();
    await client?.close();
  }

  void setEveryoneControls(bool value) {
    if (_server == null) return;
    _state = _buildState(everyoneControls: value);
    _server!.state = _state;
    _broadcastState();
  }

  void kick(String memberId) {
    _server?.kick(memberId);
    _scheduleBroadcast();
  }

  void react(String emoji) {
    final from = _myName();
    _addReaction(emoji, from);
    if (_role == JamRole.host) {
      _server?.broadcast(
        JamMessage(JamMessage.reaction, {'emoji': emoji, 'from': from}),
      );
    } else {
      _client?.send(JamMessage(JamMessage.reaction, {'emoji': emoji}));
    }
  }

  void addToQueue(Song song, {bool play = false}) {
    final player = _player;
    if (_role == JamRole.host && player != null) {
      player.enqueueLocal(song);
      _addedBy[song.id] = _server?.hostId ?? 'host';
      if (play && _state.everyoneControls) {
        player.playAtIndex(player.queue.length - 1);
      }
      _snapshotPlayer();
      _scheduleBroadcast();
    } else if (_role == JamRole.guest) {
      _client?.send(
        JamMessage(play ? JamMessage.queuePlay : JamMessage.enqueue, {
          'song': song.toJson(),
        }),
      );
    }
  }

  void requestPlay(int index) {
    if (_role == JamRole.host) {
      _player?.playAtIndex(index);
      _scheduleBroadcast();
    } else {
      _client?.send(JamMessage(JamMessage.play, {'index': index}));
    }
  }

  void requestRemove(int index) {
    if (_role == JamRole.host) {
      _player?.removeFromQueueLocal(index);
      _scheduleBroadcast();
    } else {
      _client?.send(JamMessage(JamMessage.dequeue, {'index': index}));
    }
  }

  String _myName() {
    if (_role == JamRole.host) return _server?.hostName ?? 'Host';
    return _client?.name ?? '';
  }

  String memberName(String id) => _state.member(id)?.name ?? 'Someone';

  bool get canControl => _role == JamRole.host || _state.everyoneControls;

  bool addedByMe(JamEntry entry) =>
      entry.addedBy == _server?.hostId || entry.addedBy == _client?.me?.id;

  void _addReaction(String emoji, String from) {
    _reactions.insert(0, JamReaction(emoji, from, DateTime.now()));
    if (_reactions.length > 20) _reactions.removeLast();
    notifyListeners();
    Timer(const Duration(seconds: 6), notifyListeners);
  }

  void _snapshotPlayer() {
    final player = _player;
    if (player == null) return;
    _lastSongId = player.currentSong?.id ?? '';
    _lastPlaying = player.isPlaying;
    _lastQueueKey = player.queue.map((s) => s.id).join(',');
    _lastPosMs = player.position.inMilliseconds;
  }

  int _hostPositionMs(PlayerProvider? player) =>
      player?.position.inMilliseconds ?? _lastPosMs;

  void _playerChanged() {
    final player = _player;
    if (player == null || _role != JamRole.host) return;
    final songId = player.currentSong?.id ?? '';
    final queueKey = player.queue.map((s) => s.id).join(',');
    if (songId == _lastSongId &&
        player.isPlaying == _lastPlaying &&
        queueKey == _lastQueueKey) {
      return;
    }
    _snapshotPlayer();
    _scheduleBroadcast();
  }

  void _scheduleBroadcast() {
    if (_role != JamRole.host) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 80), () {
      _debounce = null;
      _broadcastState();
    });
  }

  JamState _buildState({bool? everyoneControls}) {
    final player = _player;
    final server = _server;
    final queue = player?.queue ?? const <Song>[];
    return JamState(
      revision: ++_revision,
      hostId: server?.hostId ?? '',
      members: server?.members ?? const [],
      queue: queue
          .map((s) => JamEntry(song: s, addedBy: _addedBy[s.id] ?? 'host'))
          .toList(),
      currentIndex: player?.currentIndex ?? -1,
      positionMs: _hostPositionMs(player),
      playing: player?.isPlaying ?? false,
      hostTimeMs: DateTime.now().millisecondsSinceEpoch,
      everyoneControls: everyoneControls ?? _state.everyoneControls,
      serverHash: _serverHash,
    );
  }

  void _broadcastState() {
    final server = _server;
    if (server == null) return;
    _state = _buildState();
    server.state = _state;
    server.broadcast(JamMessage(JamMessage.state, {'state': _state.toJson()}));
    notifyListeners();
  }

  void _hostControl(String action, [Object? arg]) {
    final player = _player;
    if (player == null) return;
    switch (action) {
      case 'togglePlay':
        player.isPlaying ? player.pauseJam() : player.playJam();
      case 'playSong':
        final (song, queue, index) = arg as (Song, List<Song>?, int?);
        unawaited(() async {
          await player.playSongLocal(song, queue: queue, index: index);
          for (final s in player.queue) {
            _addedBy[s.id] = _server?.hostId ?? 'host';
          }
        }());
      case 'next':
        if (player.currentIndex + 1 < player.queue.length) {
          player.playAtIndex(player.currentIndex + 1);
        }
      case 'previous':
        if (player.position.inSeconds > 3) {
          player.seekJam(Duration.zero);
        } else if (player.currentIndex > 0) {
          player.playAtIndex(player.currentIndex - 1);
        }
      case 'seek':
        player.seekJam(arg as Duration);
      case 'enqueue':
        final song = arg as Song;
        player.enqueueLocal(song);
        _addedBy[song.id] = _server?.hostId ?? 'host';
      case 'remove':
        player.removeFromQueueLocal(arg as int);
    }
    _snapshotPlayer();
    _scheduleBroadcast();
  }

  void _onGuestRequest(JamMember member, JamMessage message) {
    final player = _player;
    if (player == null) return;
    final payload = message.payload;
    switch (message.type) {
      case JamMessage.enqueue:
      case JamMessage.queuePlay:
        final song = Song.fromJson(payload['song'] as Map<String, dynamic>);
        player.enqueueLocal(song);
        _addedBy[song.id] = member.id;
        if (message.type == JamMessage.queuePlay && _state.everyoneControls) {
          player.playAtIndex(player.queue.length - 1);
        }
      case JamMessage.dequeue:
        final index = (payload['index'] as num?)?.toInt() ?? -1;
        final song = index >= 0 && index < player.queue.length
            ? player.queue[index]
            : null;
        if (song != null &&
            (_state.everyoneControls || _addedBy[song.id] == member.id)) {
          player.removeFromQueueLocal(index);
        }
      case JamMessage.play:
        if (_state.everyoneControls) {
          final index = (payload['index'] as num?)?.toInt() ?? -1;
          if (index >= 0 && index < player.queue.length) {
            player.playAtIndex(index);
          }
        }
      case JamMessage.pause:
        if (_state.everyoneControls) player.pauseJam();
      case JamMessage.resume:
        if (_state.everyoneControls) player.playJam();
      case JamMessage.skip:
        if (_state.everyoneControls) _hostControl('next');
      case JamMessage.seek:
        if (_state.everyoneControls) {
          player.seekJam(
            Duration(milliseconds: (payload['ms'] as num?)?.toInt() ?? 0),
          );
        }
      case JamMessage.reaction:
        final emoji = payload['emoji'] as String? ?? '';
        _addReaction(emoji, member.name);
        _server?.broadcast(
          JamMessage(JamMessage.reaction, {
            'emoji': emoji,
            'from': member.name,
          }),
          except: member.id,
        );
    }
    _snapshotPlayer();
    _scheduleBroadcast();
  }

  void _guestControl(String action, [Object? arg]) {
    final client = _client;
    final player = _player;
    if (client == null) return;
    switch (action) {
      case 'togglePlay':
        final playing = player?.isPlaying ?? false;
        client.send(JamMessage(playing ? JamMessage.pause : JamMessage.resume));
      case 'next':
        client.send(const JamMessage(JamMessage.skip));
      case 'previous':
        client.send(JamMessage(JamMessage.seek, {'ms': 0}));
      case 'seek':
        client.send(
          JamMessage(JamMessage.seek, {'ms': (arg as Duration).inMilliseconds}),
        );
      case 'playSong':
      case 'enqueue':
        final song = action == 'playSong'
            ? (arg as (Song, List<Song>?, int?)).$1
            : arg as Song;
        client.send(
          JamMessage(
            action == 'playSong' ? JamMessage.queuePlay : JamMessage.enqueue,
            {'song': song.toJson()},
          ),
        );
      case 'remove':
        client.send(JamMessage(JamMessage.dequeue, {'index': arg}));
    }
  }

  void _onMessage(JamMessage message) {
    switch (message.type) {
      case JamMessage.welcome:
      case JamMessage.state:
        final raw = message.payload['state'];
        if (raw is Map<String, dynamic>) {
          unawaited(_applyState(JamState.fromJson(raw)));
        }
      case JamMessage.reaction:
        _addReaction(
          message.payload['emoji'] as String? ?? '',
          message.payload['from'] as String? ?? 'Someone',
        );
      case JamMessage.error:
        final text = switch (message.payload['message']) {
          'different-server' => 'That Jam is on a different music server',
          'no-host' => 'The host is not connected right now',
          'room-full' => 'That Jam is full',
          'bad-room' => 'That is not a valid Jam link',
          _ => 'The host rejected the connection',
        };
        unawaited(leave());
        _error = text;
        notifyListeners();
    }
  }

  void _relayLost() {
    if (_role != JamRole.host) return;
    unawaited(leave());
    _error = 'Lost the connection to the Jam relay';
    notifyListeners();
  }

  void _onStatus(JamClientStatus status) {
    switch (status) {
      case JamClientStatus.connecting:
        _notice = 'Connecting…';
      case JamClientStatus.reconnecting:
        final reason = _client?.lastError;
        _notice = reason == null
            ? 'Connection lost, retrying…'
            : '$reason — retrying…';
      case JamClientStatus.connected:
        _notice = null;
      case JamClientStatus.ended:
        unawaited(leave());
        _notice = 'The host ended the Jam';
      case JamClientStatus.rejected:
        final reason = _client?.lastError;
        unawaited(leave());
        if (reason == null) {
          _notice = 'Disconnected from the Jam';
        } else {
          _error = reason;
        }
    }
    notifyListeners();
  }

  int _expectedPositionMs(JamState state) {
    final now = _client?.hostNowMs() ?? DateTime.now().millisecondsSinceEpoch;
    return JamSync.expectedPositionMs(state, now);
  }

  Future<void> _applyState(JamState state) async {
    if (_applying) {
      _pending = state;
      return;
    }
    _applying = true;
    try {
      await _applyStateNow(state);
    } finally {
      _applying = false;
    }
    final pending = _pending;
    if (pending != null) {
      _pending = null;
      unawaited(_applyState(pending));
    }
  }

  Future<void> _applyStateNow(JamState state) async {
    _state = state;
    notifyListeners();
    final player = _player;
    if (player == null || _role != JamRole.guest) return;
    final songs = state.queue.map((e) => e.song).toList();
    player.setJamQueue(songs, state.currentIndex);
    final current = state.current;
    if (current == null) {
      _lastSongId = '';
      await player.stopJam();
      return;
    }
    if (player.currentSong?.id != current.song.id) {
      final expected = _expectedPositionMs(state);
      _lastSongId = current.song.id;
      _lastSeekAt = DateTime.now();
      _driftAvg = null;
      await player.openJamSong(
        current.song,
        queue: songs,
        index: state.currentIndex,
        position: Duration(milliseconds: expected),
        autoplay: state.playing,
      );
      // Loading took a while: let the first correction happen right away.
      _lastSeekAt = DateTime.now().subtract(const Duration(seconds: 3));
      return;
    }
    if (state.playing != player.isPlaying) {
      if (state.playing) {
        await player.playJam();
      } else {
        await player.pauseJam();
      }
    }
    await _alignTo(player, state, 'apply');
  }

  bool _canSeek() {
    final lastSeek = _lastSeekAt;
    return lastSeek == null ||
        DateTime.now().difference(lastSeek) > const Duration(seconds: 3);
  }

  /// Jumps to the host position when the gap is too big to be closed by a
  /// small speed adjustment. The expected position is always computed afresh
  /// because the player calls above may have taken a while.
  Future<void> _alignTo(
    PlayerProvider player,
    JamState state,
    String tag,
  ) async {
    if (!state.playing) return;
    final expected = _expectedPositionMs(state);
    final drift = player.position.inMilliseconds - expected;
    if (!JamSync.needsSeek(drift) || !_canSeek()) return;
    _lastSeekAt = DateTime.now();
    _driftAvg = null;
    await _setRate(player, 1);
    await player.seekJam(Duration(milliseconds: expected));
  }

  Future<void> _setRate(PlayerProvider player, double rate) async {
    if (_rate == rate) return;
    _rate = rate;
    await player.setJamRate(rate);
  }

  Future<void> _guestSync() async {
    final player = _player;
    if (player == null || _role != JamRole.guest || _applying) return;
    if (!_state.playing) {
      await _setRate(player, 1);
      return;
    }
    final expected = _expectedPositionMs(_state);
    final drift = player.position.inMilliseconds - expected;
    final avg = _driftAvg;
    final smoothed = avg == null ? drift.toDouble() : (avg + drift) / 2;
    _driftAvg = smoothed;
    if (JamSync.needsSeek(drift)) {
      if (_canSeek()) await _alignTo(player, _state, 'tick');
      return;
    }
    await _setRate(player, JamSync.rateForDrift(smoothed.round()));
  }

  @override
  void dispose() {
    unawaited(leave());
    super.dispose();
  }
}
