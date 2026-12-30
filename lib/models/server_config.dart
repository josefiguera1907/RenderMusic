class ServerConfig {
  final String url;
  final String username;
  final String password;
  final String? apiToken;

  const ServerConfig({
    required this.url,
    required this.username,
    required this.password,
    this.apiToken,
  });

  ServerConfig copyWith({
    String? url,
    String? username,
    String? password,
    String? apiToken,
  }) {
    return ServerConfig(
      url: url ?? this.url,
      username: username ?? this.username,
      password: password ?? this.password,
      apiToken: apiToken ?? this.apiToken,
    );
  }

  Map<String, dynamic> toJson() => {
    'url': url,
    'username': username,
    'password': password,
    'apiToken': apiToken,
  };

  factory ServerConfig.fromJson(Map<String, dynamic> json) {
    return ServerConfig(
      url: json['url'] as String,
      username: json['username'] as String,
      password: json['password'] as String,
      apiToken: json['apiToken'] as String?,
    );
  }
}
