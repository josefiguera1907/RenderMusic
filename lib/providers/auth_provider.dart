import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/server_config.dart';
import '../services/subsonic_api.dart';

class AuthProvider extends ChangeNotifier {
  static const String _configKey = 'server_config';
  static const String _lastUrlKey = 'last_server_url';

  ServerConfig? _config;
  SubsonicApi? _api;
  bool _isConnected = false;
  bool _isLoading = false;
  bool _isAdmin = false;
  String? _error;

  /// The server address typed in the login the last time. Kept whether or not
  /// it connected, and after signing out.
  String? _lastUrl;
  final Completer<void> _ready = Completer();

  ServerConfig? get config => _config;
  SubsonicApi? get api => _api;
  bool get isConnected => _isConnected;
  bool get isLoading => _isLoading;
  bool get isAdmin => _isAdmin;
  String? get error => _error;

  /// Completes once the saved session and the remembered address were read.
  Future<void> get ready => _ready.future;

  /// The address to show in the login: that of the saved session, or else the
  /// last one typed.
  String? get lastServerUrl => _config?.url ?? _lastUrl;

  AuthProvider() {
    _loadSavedConfig();
  }

  Future<void> _loadSavedConfig() async {
    final prefs = await SharedPreferences.getInstance();
    _lastUrl ??= prefs.getString(_lastUrlKey);
    final json = prefs.getString(_configKey);
    if (json == null) {
      // No session to restore: the login form fills in the remembered address.
      notifyListeners();
    }
    if (!_ready.isCompleted) _ready.complete();
    if (json == null) return;
    try {
      _config = ServerConfig.fromJson(jsonDecode(json));
      notifyListeners();
      await connect(_config!);
    } catch (e) {
      // ignore corrupted config
    }
  }

  Future<bool> connect(ServerConfig config) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _api = SubsonicApi(config);
      final connected = await _api!.ping();
      if (connected) {
        _config = config;
        _lastUrl = config.url;
        _isConnected = true;
        _isAdmin = await _api!.getCurrentUserIsAdmin();
        await _saveConfig(config);
      } else {
        _error = 'Could not connect to server';
        _isConnected = false;
      }
    } catch (e) {
      _error = e.toString();
      _isConnected = false;
    }

    _isLoading = false;
    notifyListeners();
    return _isConnected;
  }

  /// Remembers [url] for the next login, whether or not it connects, so a
  /// mistyped address does not have to be typed again after fixing it.
  Future<void> rememberServerUrl(String url) async {
    final value = url.trim();
    if (value.isEmpty || value == _lastUrl) return;
    _lastUrl = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastUrlKey, value);
  }

  Future<void> _saveConfig(ServerConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_configKey, jsonEncode(config.toJson()));
    await prefs.setString(_lastUrlKey, config.url);
  }

  /// Signs out. The session goes; the remembered address stays for the login.
  Future<void> disconnect() async {
    _config = null;
    _api = null;
    _isConnected = false;
    _isAdmin = false;
    _error = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_configKey);
    notifyListeners();
  }
}
