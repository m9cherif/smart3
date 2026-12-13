import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import 'package:smart_student_ai/app_strings.dart';

/// True on desktop platforms where image_picker cannot open a camera.
bool get hasDesktopCameraCapture => !Platform.isAndroid && !Platform.isIOS;

/// Opens the first available camera with a live preview and returns the path
/// of the captured photo, or null when the user cancels or no camera works.
Future<String?> capturePhotoFromDesktopCamera(BuildContext context) async {
  final strings = AppStrings.of(context);
  final messenger = ScaffoldMessenger.of(context);

  void unavailable() => messenger.showSnackBar(
    SnackBar(content: Text(strings.cameraUnavailable)),
  );

  List<CameraDescription> cameras;
  try {
    cameras = await availableCameras();
  } catch (_) {
    unavailable();
    return null;
  }
  if (cameras.isEmpty) {
    unavailable();
    return null;
  }

  final camera = cameras.firstWhere(
    (description) => description.lensDirection == CameraLensDirection.back,
    orElse: () => cameras.first,
  );
  final controller = CameraController(
    camera,
    ResolutionPreset.high,
    enableAudio: false,
  );
  try {
    await controller.initialize();
  } catch (_) {
    await controller.dispose();
    unavailable();
    return null;
  }

  if (!context.mounted) {
    await controller.dispose();
    return null;
  }
  final path = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CameraCaptureDialog(controller: controller),
  );
  await controller.dispose();
  return path;
}

class _CameraCaptureDialog extends StatefulWidget {
  const _CameraCaptureDialog({required this.controller});

  final CameraController controller;

  @override
  State<_CameraCaptureDialog> createState() => _CameraCaptureDialogState();
}

class _CameraCaptureDialogState extends State<_CameraCaptureDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _capture() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final file = await widget.controller.takePicture();
      if (mounted) Navigator.of(context).pop(file.path);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = AppStrings.of(context).cameraCaptureFailed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final previewSize = widget.controller.value.previewSize;
    final aspectRatio = previewSize == null || previewSize.height == 0
        ? 4 / 3
        : previewSize.width / previewSize.height;

    return AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      content: SizedBox(
        width: 620,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: AspectRatio(
                aspectRatio: aspectRatio,
                child: CameraPreview(widget.controller),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: Text(strings.cancelLabel),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _capture,
          icon: const Icon(Icons.photo_camera_rounded),
          label: Text(_busy ? '...' : strings.cameraTakePhoto),
        ),
      ],
    );
  }
}
