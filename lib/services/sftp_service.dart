import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../models/ssh_config.dart';

class SftpException implements Exception {
  final String message;

  const SftpException(this.message);

  @override
  String toString() => message;
}

class SftpUploadResult {
  final String remotePath;
  final String? newHostKey;
  final bool skipped;

  const SftpUploadResult({
    required this.remotePath,
    this.newHostKey,
    this.skipped = false,
  });
}

class SftpService {
  Future<SftpUploadResult> upload({
    required SshConfig config,
    required File file,
    required void Function(int sent, int total) onProgress,
    bool overwrite = false,
  }) async {
    if (!config.hasPassword) {
      throw const SftpException(
        'SSH password is not set. Tap the edit icon next to Destination to add it.',
      );
    }

    final total = await file.length();
    var hostKeyMismatch = false;
    String? newHostKey;

    final SSHSocket socket;
    try {
      socket = await SSHSocket.connect(
        config.host,
        config.port,
        timeout: const Duration(seconds: 20),
      );
    } on SocketException catch (e) {
      throw SftpException(
        'Could not connect to ${config.host}:${config.port} '
        '(${e.osError?.message ?? e.message})',
      );
    }

    final client = SSHClient(
      socket,
      username: config.username,
      onPasswordRequest: () => config.password,
      keepAliveInterval: const Duration(seconds: 15),
      handshakeTimeout: const Duration(seconds: 20),
      authTimeout: const Duration(seconds: 20),
      onVerifyHostKeyBlob: (type, fingerprint, hostKey) {
        final key = '$type ${base64Encode(hostKey)}';
        final known = config.knownHostKey;
        if (known == null) {
          newHostKey = key;
          return true;
        }
        if (known != key) {
          hostKeyMismatch = true;
          return false;
        }
        return true;
      },
    );

    try {
      final remotePath =
          '${config.remoteDir.replaceAll(RegExp(r'/+$'), '')}/${file.uri.pathSegments.last}';
      final tempPath = '$remotePath.part';

      final sftp = await client.sftp();
      if (await _exists(sftp, remotePath)) {
        if (!overwrite) {
          await sftp.close();
          return SftpUploadResult(
            remotePath: remotePath,
            newHostKey: newHostKey,
            skipped: true,
          );
        }
        await sftp.remove(remotePath);
      }

      final handle = await sftp.open(
        tempPath,
        mode:
            SftpFileOpenMode.create |
            SftpFileOpenMode.write |
            SftpFileOpenMode.truncate,
      );
      final writer = handle.write(
        file.openRead().map(
          (chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk),
        ),
        onProgress: (sent) => onProgress(sent, total),
      );
      await writer.done;
      await handle.close();
      await sftp.rename(tempPath, remotePath);
      await sftp.close();

      return SftpUploadResult(remotePath: remotePath, newHostKey: newHostKey);
    } on SSHAuthFailError {
      throw SftpException(
        'SSH authentication failed for ${config.username}@${config.host}',
      );
    } on SSHHostkeyError {
      throw SftpException(
        hostKeyMismatch
            ? 'The host key of ${config.host} changed. Verify the server and '
                  'forget the saved key in Destination settings.'
            : 'Host key verification failed for ${config.host}',
      );
    } on SSHSocketError catch (e) {
      throw SftpException('SSH connection error: ${e.error}');
    } on SftpStatusError catch (e) {
      throw SftpException(
        'SFTP error writing to ${config.remoteDir}: ${e.message}',
      );
    } on SftpError catch (e) {
      throw SftpException('SFTP error: ${e.message}');
    } finally {
      client.close();
    }
  }

  static Future<bool> _exists(SftpClient sftp, String path) async {
    try {
      await sftp.stat(path);
      return true;
    } on SftpStatusError {
      return false;
    }
  }
}
