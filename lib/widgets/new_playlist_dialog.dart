import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class PlaylistFormResult {
  final String name;
  final Uint8List? coverBytes;
  final bool removeCover;
  final bool isPublic;

  const PlaylistFormResult(
    this.name, {
    this.coverBytes,
    this.removeCover = false,
    this.isPublic = true,
  });
}

class PlaylistFormDialog extends StatefulWidget {
  final String? initialName;
  final String? initialCoverPath;
  final bool? initialIsPublic;
  final bool isEdit;

  const PlaylistFormDialog({
    super.key,
    this.initialName,
    this.initialCoverPath,
    this.initialIsPublic,
    this.isEdit = false,
  });

  @override
  State<PlaylistFormDialog> createState() => _PlaylistFormDialogState();
}

class _PlaylistFormDialogState extends State<PlaylistFormDialog> {
  late final TextEditingController _controller;
  Uint8List? _coverBytes;
  String? _coverPath;
  bool _removeCover = false;
  late bool _isPublic;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName ?? '');
    _coverPath = widget.initialCoverPath;
    _isPublic = widget.initialIsPublic ?? true;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _hasImage =>
      !_removeCover && (_coverBytes != null || _coverPath != null);

  Future<void> _pickImage() async {
    final file = await FilePicker.pickFile(type: FileType.image);
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    setState(() {
      _coverBytes = bytes;
      _coverPath = null;
      _removeCover = false;
    });
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      PlaylistFormResult(
        name,
        coverBytes: _coverBytes,
        removeCover: _removeCover,
        isPublic: _isPublic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = _hasImage
        ? ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: _coverBytes != null
                ? Image.memory(
                    _coverBytes!,
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                  )
                : Image.file(
                    File(_coverPath!),
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                  ),
          )
        : Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppTheme.dark,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.music_note_rounded,
              color: AppTheme.subtext,
              size: 28,
            ),
          );

    return AlertDialog(
      backgroundColor: AppTheme.card,
      title: Text(
        widget.isEdit ? 'Edit playlist' : 'New playlist',
        style: TextStyle(color: AppTheme.white),
      ),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                preview,
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    autofocus: true,
                    style: TextStyle(color: AppTheme.white),
                    decoration: const InputDecoration(
                      labelText: 'Playlist name',
                      hintText: 'My awesome playlist',
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                TextButton.icon(
                  icon: Icon(
                    _hasImage
                        ? Icons.edit_rounded
                        : Icons.add_photo_alternate_rounded,
                    color: AppTheme.green,
                    size: 18,
                  ),
                  label: Text(
                    _hasImage ? 'Change cover' : 'Add cover',
                    style: TextStyle(color: AppTheme.green),
                  ),
                  onPressed: _pickImage,
                ),
                if (_hasImage)
                  TextButton.icon(
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: AppTheme.subtext,
                      size: 18,
                    ),
                    label: Text(
                      'Remove',
                      style: TextStyle(color: AppTheme.subtext),
                    ),
                    onPressed: () => setState(() {
                      _removeCover = true;
                      _coverBytes = null;
                      _coverPath = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Public playlist',
                style: TextStyle(color: AppTheme.white, fontSize: 14),
              ),
              subtitle: Text(
                _isPublic
                    ? 'Visible to all users of this server'
                    : 'Only visible to you',
                style: TextStyle(color: AppTheme.subtext, fontSize: 12),
              ),
              value: _isPublic,
              activeTrackColor: AppTheme.green,
              onChanged: (value) => setState(() => _isPublic = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: Text(widget.isEdit ? 'Save' : 'Create'),
        ),
      ],
    );
  }
}
