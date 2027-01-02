import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../models/server_config.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _urlController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  late final AuthProvider _auth;
  bool _prefilled = false;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
    // The saved session and the remembered address load asynchronously: fill
    // the form as soon as they arrive, and only once.
    _auth.addListener(_prefill);
    _prefill();
  }

  @override
  void dispose() {
    _auth.removeListener(_prefill);
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _prefill() {
    if (_prefilled) return;
    // Someone already typing knows better than what was remembered.
    if (_urlController.text.isNotEmpty) {
      _prefilled = true;
      return;
    }
    final config = _auth.config;
    final url = _auth.lastServerUrl;
    if (url == null) return;
    _prefilled = true;
    _urlController.text = url;
    if (config != null) {
      _usernameController.text = config.username;
      _passwordController.text = config.password;
    }
  }

  Future<void> _connect() async {
    final url = _urlController.text.trim();
    // Remembered even if it fails, so it is still there on the next try.
    unawaited(_auth.rememberServerUrl(url));
    await _auth.connect(
      ServerConfig(
        url: url,
        username: _usernameController.text.trim(),
        password: _passwordController.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.black,
      body: Center(
        child: Container(
          width: 420,
          padding: const EdgeInsets.all(40),
          decoration: BoxDecoration(
            color: AppTheme.dark,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Logo
              Icon(Icons.music_note_rounded, color: AppTheme.green, size: 56),
              const SizedBox(height: 16),
              Text(
                'RenderMusic',
                style: TextStyle(
                  color: AppTheme.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Connect to your music server',
                style: TextStyle(color: AppTheme.subtext, fontSize: 14),
              ),
              const SizedBox(height: 36),

              // Server URL
              TextField(
                controller: _urlController,
                decoration: InputDecoration(
                  labelText: 'Server URL',
                  hintText: 'http://your-server:4533',
                  prefixIcon: Icon(Icons.dns_rounded, color: AppTheme.subtext),
                ),
                keyboardType: TextInputType.url,
                autocorrect: false,
                onSubmitted: (_) => _connect(),
              ),
              const SizedBox(height: 16),

              // Username
              TextField(
                controller: _usernameController,
                decoration: InputDecoration(
                  labelText: 'Username',
                  prefixIcon: Icon(
                    Icons.person_rounded,
                    color: AppTheme.subtext,
                  ),
                ),
                onSubmitted: (_) => _connect(),
              ),
              const SizedBox(height: 16),

              // Password
              TextField(
                controller: _passwordController,
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: Icon(Icons.lock_rounded, color: AppTheme.subtext),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off
                          : Icons.visibility,
                      color: AppTheme.subtext,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                obscureText: _obscurePassword,
                onSubmitted: (_) => _connect(),
              ),
              const SizedBox(height: 24),

              // Error message
              Consumer<AuthProvider>(
                builder: (context, auth, _) {
                  if (auth.error != null) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        auth.error!,
                        style: TextStyle(
                          color: Colors.red.shade400,
                          fontSize: 13,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),

              // Connect button
              SizedBox(
                width: double.infinity,
                child: Consumer<AuthProvider>(
                  builder: (context, auth, _) {
                    return ElevatedButton(
                      onPressed: auth.isLoading ? null : _connect,
                      child: auth.isLoading
                          ? SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppTheme.black,
                              ),
                            )
                          : Text('Connect'),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
