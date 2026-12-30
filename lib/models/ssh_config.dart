class SshConfig {
  final String host;
  final int port;
  final String username;
  final String password;
  final String remoteDir;
  final String? knownHostKey;

  const SshConfig({
    required this.host,
    this.port = 22,
    required this.username,
    required this.password,
    required this.remoteDir,
    this.knownHostKey,
  });

  static const SshConfig defaults = SshConfig(
    host: '147.93.0.33',
    port: 22,
    username: 'root',
    password: '',
    remoteDir: '/srv/music',
  );

  bool get hasPassword => password.isNotEmpty;

  String get target => '$username@$host:$remoteDir';

  SshConfig copyWith({
    String? host,
    int? port,
    String? username,
    String? password,
    String? remoteDir,
    String? knownHostKey,
    bool clearKnownHostKey = false,
  }) {
    return SshConfig(
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      password: password ?? this.password,
      remoteDir: remoteDir ?? this.remoteDir,
      knownHostKey: clearKnownHostKey
          ? null
          : (knownHostKey ?? this.knownHostKey),
    );
  }

  Map<String, dynamic> toJson() => {
    'host': host,
    'port': port,
    'username': username,
    'password': password,
    'remoteDir': remoteDir,
    'knownHostKey': knownHostKey,
  };

  factory SshConfig.fromJson(Map<String, dynamic> json) {
    return SshConfig(
      host: json['host'] as String? ?? defaults.host,
      port: (json['port'] as int?) ?? defaults.port,
      username: json['username'] as String? ?? defaults.username,
      password: json['password'] as String? ?? '',
      remoteDir: json['remoteDir'] as String? ?? defaults.remoteDir,
      knownHostKey: json['knownHostKey'] as String?,
    );
  }
}
