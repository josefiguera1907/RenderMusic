import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/server_config.dart';
import '../services/subsonic_api.dart';

class AuthProvider extends ChangeNotifier {
  ServerConfig? _config;
  SubsonicApi? _api;
  bool _isConnected = false;
  bool _isLoading = false;
  bool _isAdmin = false;
  String? _error;

  ServerConfig? get config => _config;
  SubsonicApi? get api => _api;
  bool get isConnected => _isConnected;
  bool get isLoading => _isLoading;
  bool get isAdmin => _isAdmin;
  String? get error => _error;

  AuthProvider() {
    _loadSavedConfig();
  }

  Future<void> _loadSavedConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString('server_config');
    if (json != null) {
      try {
        _config = ServerConfig.fromJson(jsonDecode(json));
        notifyListeners();
        await connect(_config!);
      } catch (e) {
        // ignore corrupted config
      }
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

  Future<void> _saveConfig(ServerConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server_config', jsonEncode(config.toJson()));
  }

  Future<void> disconnect() async {
    _config = null;
    _api = null;
    _isConnected = false;
    _isAdmin = false;
    _error = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('server_config');
    notifyListeners();
  }
}
