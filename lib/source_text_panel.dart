import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:smart_student_ai/ai_service.dart';
import 'package:smart_student_ai/app_strings.dart';
import 'package:smart_student_ai/desktop_camera.dart';
import 'package:smart_student_ai/google_ocr_service.dart';

enum SourceKind { photo, file, manual }

/// One input source (a photo, an imported file, or typed text). Every source
/// owns its own text, so removing the source removes its text as well.
class SourceBlock {
  SourceBlock({
    required this.id,
    required this.kind,
    this.path,
    this.label,
    this.text = '',
  });

  final String id;
  final SourceKind kind;
  final String? path;
  final String? label;
  String text;
  bool processing = false;
  bool cancelled = false;
  String? error;

  bool get isPhoto => kind == SourceKind.photo;
}

/// Collects photos, files and typed text, extracts their text and exposes the
/// combined result through [onTextChanged]. Used by the Learning Hub.
class SourceTextPanel extends StatefulWidget {
  const SourceTextPanel({
    super.key,
    required this.languageCode,
    required this.onTextChanged,
    this.initialText,
  });

  final String Function() languageCode;
  final ValueChanged<String> onTextChanged;
  final String? initialText;

  @override
  State<SourceTextPanel> createState() => SourceTextPanelState();
}

class SourceTextPanelState extends State<SourceTextPanel> {
  final ImagePicker _imagePicker = ImagePicker();
  final GoogleOCRService _ocrService = GoogleOCRService();
  final TextEditingController _manualTextController = TextEditingController();

  final List<SourceBlock> _blocks = <SourceBlock>[];
  int _blockSeq = 0;

  SourceBlock? _liveBlock;

  String get text => _blocks
      .map((block) => block.text.trim())
      .where((value) => value.isNotEmpty)
      .join('\n\n');

  bool get isProcessing => _blocks.any((block) => block.processing);

  String _newBlockId() => 'src_${_blockSeq++}';

  @override
  void initState() {
    super.initState();
    final initial = widget.initialText;
    if (initial != null && initial.trim().isNotEmpty) {
      _blocks.add(
        SourceBlock(
          id: _newBlockId(),
          kind: SourceKind.manual,
          text: initial.trim(),
        ),
      );
    }
  }

  @override
  void dispose() {
    _manualTextController.dispose();
    super.dispose();
  }

  void _notify() => widget.onTextChanged(text);

  /// Adds typed or dictated text as a new source.
  void addText(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _blocks.add(
        SourceBlock(id: _newBlockId(), kind: SourceKind.manual, text: trimmed),
      );
    });
    _notify();
  }

  /// Adds a block that grows while the learner speaks.
  void beginLiveText() {
    if (_liveBlock != null) return;
    setState(() {
      final block = SourceBlock(id: _newBlockId(), kind: SourceKind.manual);
      _blocks.add(block);
      _liveBlock = block;
    });
    _notify();
  }

  void updateLiveText(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return;
    if (_liveBlock == null) {
      beginLiveText();
    }
    setState(() {
      _liveBlock!.text = trimmed;
    });
    _notify();
  }

  void endLiveText([String? finalText]) {
    final block = _liveBlock;
    _liveBlock = null;
    if (block == null) {
      if (finalText != null) addText(finalText);
      return;
    }
    final trimmed = (finalText ?? block.text).trim();
    setState(() {
      if (trimmed.isEmpty) {
        _blocks.remove(block);
      } else {
        block.text = trimmed;
      }
    });
    _notify();
  }

  Future<void> _pickImages(ImageSource source) async {
    final strings = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);

    if (source == ImageSource.camera && hasDesktopCameraCapture) {
      final path = await capturePhotoFromDesktopCamera(context);
      if (!mounted || path == null) return;
      await _addSource(SourceKind.photo, path: path);
      return;
    }

    List<XFile> files = <XFile>[];
    try {
      if (source == ImageSource.gallery) {
        files = await _imagePicker
            .pickMultiImage(imageQuality: 98, maxWidth: 3000, maxHeight: 3000)
            .timeout(const Duration(seconds: 90), onTimeout: () => <XFile>[]);
      } else {
        final file = await _imagePicker
            .pickImage(
              source: source,
              imageQuality: 98,
              maxWidth: 3000,
              maxHeight: 3000,
            )
            .timeout(const Duration(seconds: 30), onTimeout: () => null);
        if (file != null) files = <XFile>[file];
      }
    } catch (_) {
      files = <XFile>[];
    }

    if (!mounted) return;

    // Empty means the user cancelled the picker; do not report an error.
    if (files.isEmpty) return;

    final paths = <String>[];
    for (final file in files) {
      if (file.path.isEmpty) continue;
      if (!await File(file.path).exists()) continue;
      paths.add(file.path);
    }

    if (paths.isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text(strings.dictationFileNotFound)),
      );
      return;
    }

    for (final path in paths) {
      if (!mounted) return;
      await _addSource(SourceKind.photo, path: path);
    }
  }

  Future<void> _pickFile() async {
    final strings = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final result = await FilePicker.platform
          .pickFiles(
            type: FileType.custom,
            allowedExtensions: <String>[
              'txt',
              'md',
              'csv',
              'json',
              'jpg',
              'jpeg',
              'png',
              'bmp',
              'webp',
              'heic',
              'pdf',
              'doc',
              'docx',
              'odt',
            ],
            withData: true,
          )
          .timeout(const Duration(seconds: 30), onTimeout: () => null);

      final file = result == null || result.files.isEmpty
          ? null
          : result.files.first;

      if (file == null) {
        messenger.showSnackBar(
          SnackBar(content: Text(strings.dictationFilePickerFailed)),
        );
        return;
      }

      var path = file.path ?? '';

      // Android can hand back a content:// Uri that resolves to no real path.
      // In that case fall back to the bytes and stage them in a temp file.
      if (path.isEmpty && file.bytes != null) {
        final safeName = file.name.isEmpty
            ? 'picked_${DateTime.now().millisecondsSinceEpoch}'
            : file.name;
        final tempPath =
            '${Directory.systemTemp.path}${Platform.pathSeparator}$safeName';
        await File(tempPath).writeAsBytes(file.bytes!, flush: true);
        path = tempPath;
      }

      if (path.isEmpty || !await File(path).exists()) {
        messenger.showSnackBar(
          SnackBar(content: Text(strings.dictationFileNotFound)),
        );
        return;
      }

      if (!mounted) return;
      await _addSource(SourceKind.file, path: path, label: file.name);
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text(strings.dictationFilePickerFailed)),
      );
    }
  }

  Future<void> _addSource(
    SourceKind kind, {
    required String path,
    String? label,
  }) async {
    final block = SourceBlock(
      id: _newBlockId(),
      kind: kind,
      path: path,
      label: label,
    );
    setState(() => _blocks.add(block));
    await _processBlock(block);
  }

  Future<void> _processBlock(SourceBlock block) async {
    final strings = AppStrings.of(context);
    final language = widget.languageCode();

    setState(() {
      block.processing = true;
      block.error = null;
    });

    try {
      final path = block.path!;
      final ext = path.split('.').last.toLowerCase();
      final isImage = <String>[
        'jpg',
        'jpeg',
        'png',
        'bmp',
        'webp',
        'heic',
      ].contains(ext);

      final String extracted;
      if (isImage) {
        extracted = await _ocrService.readText(path, language: language);
      } else {
        extracted = await AIService.extractTextFromFile(File(path));
      }

      if (!mounted || block.cancelled || !_blocks.contains(block)) return;

      if (extracted.trim().isEmpty) {
        setState(() => block.error = strings.dictationNoTextDetected);
        _notify();
        return;
      }

      final corrected = await AIService.correctOcrText(
        extracted,
        language: language,
      );

      if (!mounted || block.cancelled || !_blocks.contains(block)) return;

      setState(() => block.text = corrected.trim());
      _notify();
    } on UnsupportedError {
      if (!mounted || !_blocks.contains(block)) return;
      setState(() => block.error = strings.dictationUnsupportedFile);
      _notify();
    } on AiException catch (error) {
      if (!mounted || !_blocks.contains(block)) return;
      setState(() => block.error = error.message);
      _notify();
    } catch (_) {
      if (!mounted || !_blocks.contains(block)) return;
      setState(() => block.error = strings.dictationRecognitionFailed);
      _notify();
    } finally {
      if (mounted && _blocks.contains(block)) {
        setState(() => block.processing = false);
      }
    }
  }

  void _deleteBlock(SourceBlock block) {
    final index = _blocks.indexOf(block);
    if (index < 0) return;
    final strings = AppStrings.of(context);

    setState(() {
      block.cancelled = true;
      _blocks.removeAt(index);
    });
    _notify();

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(strings.dictationSourceDeleted),
          action: SnackBarAction(
            label: strings.dictationUndo,
            onPressed: () {
              if (!mounted) return;
              setState(() {
                block.cancelled = false;
                final at = index <= _blocks.length ? index : _blocks.length;
                _blocks.insert(at, block);
              });
              _notify();
            },
          ),
        ),
      );
  }

  Future<void> _editBlock(SourceBlock block) async {
    final text = await _promptForText(initial: block.text);
    if (!mounted || text == null) return;
    setState(() => block.text = text);
    _notify();
  }

  Future<void> _openManualTextEntry() async {
    final text = await _promptForText();
    if (!mounted || text == null || text.isEmpty) return;
    addText(text);
  }

  Future<String?> _promptForText({String initial = ''}) async {
    final strings = AppStrings.of(context);
    _manualTextController.text = initial;

    final submitted = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(strings.dictationManualEntryTitle),
          content: SizedBox(
            width: 420,
            child: TextField(
              controller: _manualTextController,
              minLines: 6,
              maxLines: 12,
              decoration: InputDecoration(
                hintText: strings.dictationManualEntryHint,
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(_manualTextController.text),
              child: Text(strings.dictationManualEntryAction),
            ),
          ],
        );
      },
    );

    return submitted?.trim();
  }

  String _sourceLabel(SourceBlock block, AppStrings strings) {
    switch (block.kind) {
      case SourceKind.photo:
        return strings.dictationPhotoLabel;
      case SourceKind.file:
        return block.label ?? strings.dictationFileLabel;
      case SourceKind.manual:
        return strings.dictationManualLabel;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          strings.dictationSourcesTitle,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        if (_blocks.isEmpty)
          Text(
            strings.dictationNoSources,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          for (final block in _blocks)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildSourceTile(block, strings, theme),
            ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: <Widget>[
            ElevatedButton.icon(
              onPressed: _openManualTextEntry,
              icon: const Icon(Icons.edit_note_rounded),
              label: Text(strings.dictationManualEntry),
            ),
            OutlinedButton.icon(
              onPressed: _pickFile,
              icon: const Icon(Icons.folder_open_rounded),
              label: Text(strings.dictationFile),
            ),
            OutlinedButton.icon(
              onPressed: () => _pickImages(ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(strings.dictationCamera),
            ),
            OutlinedButton.icon(
              onPressed: () => _pickImages(ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(strings.dictationGallery),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSourceTile(
    SourceBlock block,
    AppStrings strings,
    ThemeData theme,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (block.isPhoto && block.path != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(
                    File(block.path!),
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.image_not_supported_outlined,
                      size: 40,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                Icon(
                  block.kind == SourceKind.file
                      ? Icons.description_outlined
                      : Icons.edit_note_rounded,
                  size: 32,
                  color: theme.colorScheme.primary,
                ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _sourceLabel(block, strings),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                tooltip: strings.dictationEditSource,
                onPressed: block.processing ? null : () => _editBlock(block),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: strings.dictationDeleteSource,
                onPressed: () => _deleteBlock(block),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (block.processing)
            Row(
              children: <Widget>[
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    strings.dictationCleaningText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            )
          else if (block.error != null)
            Text(
              block.error!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            )
          else if (block.text.trim().isEmpty)
            Text(
              strings.dictationEmptyPassage,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: SingleChildScrollView(
                child: SelectableText(
                  block.text,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
