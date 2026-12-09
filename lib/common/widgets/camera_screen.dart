import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:worship_chat/colors.dart';
import 'package:worship_chat/common/utils/utils.dart';

class CameraScreen extends StatefulWidget {
  final Future<List<CameraDescription>> Function()? camerasLoader;
  final Future<XFile?> Function()? systemVideoFallback;

  const CameraScreen({
    super.key,
    this.camerasLoader,
    this.systemVideoFallback,
  });

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  List<CameraDescription>? _cameras;
  bool _isInitialized = false;
  bool _initFailed = false;
  bool _isRecording = false;
  bool _isTogglingRecording = false;
  bool _isCapturingPhoto = false;
  bool _isBackCamera = true;
  ResolutionPreset _activePreset = ResolutionPreset.high;
  String? _capturedFilePath;
  bool _capturedIsVideo = false;
  Duration _recordingDuration = Duration.zero;
  Timer? _recordingTimer;

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  Future<void> _initializeCamera() async {
    try {
      _cameras = await (widget.camerasLoader?.call() ?? availableCameras());
      if (_cameras == null || _cameras!.isEmpty) {
        if (mounted) {
          setState(() => _initFailed = true);
        }
        _showError('No cameras found');
        return;
      }

      await _setupCamera(_resolveCameraIndex(_isBackCamera));
    } catch (e) {
      if (mounted) {
        setState(() => _initFailed = true);
      }
      _showError('Failed to initialize camera: $e');
    }
  }

  int _resolveCameraIndex(bool backCamera) {
    final list = _cameras;
    if (list == null || list.isEmpty) return 0;
    final desired = backCamera
        ? CameraLensDirection.back
        : CameraLensDirection.front;
    final found = list.indexWhere((c) => c.lensDirection == desired);
    if (found != -1) return found;
    return backCamera ? 0 : (list.length > 1 ? 1 : 0);
  }

  Future<void> _disposeController() async {
    final old = _controller;
    _controller = null;
    if (old != null) {
      try {
        await old.dispose();
      } catch (_) {}
    }
  }

  Future<bool> _setupCamera(
    int cameraIndex, {
    ResolutionPreset preset = ResolutionPreset.high,
  }) async {
    if (_cameras == null || _cameras!.isEmpty) return false;

    await _disposeController();

    final camera = _cameras![cameraIndex < _cameras!.length ? cameraIndex : 0];
    final nextController = CameraController(
      camera,
      preset,
      enableAudio: true,
    );

    try {
      await nextController.initialize();
      unawaited(nextController.prepareForVideoRecording().catchError((_) {}));
      if (!mounted) {
        await nextController.dispose();
        return false;
      }
      setState(() {
        _controller = nextController;
        _activePreset = preset;
        _isInitialized = true;
        _initFailed = false;
      });
      return true;
    } catch (e) {
      await nextController.dispose();
      if (preset == ResolutionPreset.high && mounted) {
        return _setupCamera(cameraIndex, preset: ResolutionPreset.medium);
      }
      if (mounted) {
        setState(() => _initFailed = true);
      }
      _showError('Failed to setup camera: $e');
      return false;
    }
  }

  void _showError(String message) {
    if (mounted) {
      AppSnackBar.error(context, message);
    }
  }

  void _startRecordingTimer() {
    _recordingTimer?.cancel();
    _recordingDuration = Duration.zero;
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _recordingDuration += const Duration(seconds: 1);
      });
    });
  }

  void _stopRecordingTimer() {
    _recordingTimer?.cancel();
    _recordingTimer = null;
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Future<void> _takePicture() async {
    if (_controller == null ||
        !_controller!.value.isInitialized ||
        _isRecording ||
        _isTogglingRecording ||
        _isCapturingPhoto) {
      return;
    }

    setState(() => _isCapturingPhoto = true);
    try {
      final XFile picture = await _controller!.takePicture();
      final file = File(picture.path);
      if (!file.existsSync() || file.lengthSync() <= 0) {
        _showError('Captured photo was empty. Please try again.');
        return;
      }
      if (!mounted) return;
      setState(() {
        _capturedFilePath = picture.path;
        _capturedIsVideo = false;
      });
    } catch (e) {
      _showError('Failed to take picture: $e');
    } finally {
      if (mounted) {
        setState(() => _isCapturingPhoto = false);
      }
    }
  }

  Future<void> _openSystemVideoCamera() async {
    if (_isTogglingRecording) return;
    _isTogglingRecording = true;
    try {
      if (mounted) {
        setState(() {
          _isInitialized = false;
          _isRecording = false;
        });
      }
      _stopRecordingTimer();
      await _disposeController();

      final XFile? picked = await (widget.systemVideoFallback?.call() ??
          ImagePicker().pickVideo(source: ImageSource.camera));
      if (!mounted) return;

      if (picked != null) {
        final file = File(picked.path);
        if (file.existsSync() && file.lengthSync() > 0) {
          setState(() {
            _capturedFilePath = picked.path;
            _capturedIsVideo = true;
          });
          return;
        }
        _showError('Recorded video file was empty.');
      }
      await _setupCamera(
        _resolveCameraIndex(_isBackCamera),
        preset: _activePreset,
      );
    } catch (e) {
      _showError('Could not record video: $e');
      if (mounted) {
        await _setupCamera(
          _resolveCameraIndex(_isBackCamera),
          preset: _activePreset,
        );
      }
    } finally {
      _isTogglingRecording = false;
    }
  }

  Future<void> _toggleRecording() async {
    if (_isTogglingRecording ||
        _isCapturingPhoto ||
        _controller == null ||
        !_controller!.value.isInitialized) {
      return;
    }

    _isTogglingRecording = true;
    try {
      if (_isRecording || _controller!.value.isRecordingVideo) {
        _stopRecordingTimer();
        try {
          final XFile video = await _controller!.stopVideoRecording();
          final videoFile = File(video.path);
          if (!videoFile.existsSync() || videoFile.lengthSync() <= 0) {
            if (mounted) {
              setState(() {
                _isRecording = false;
                _recordingDuration = Duration.zero;
              });
            }
            _showError('Recorded video is empty. Try holding for at least 1 second.');
            return;
          }
          if (!mounted) return;
          setState(() {
            _isRecording = false;
            _recordingDuration = Duration.zero;
            _capturedFilePath = video.path;
            _capturedIsVideo = true;
          });
        } catch (e) {
          if (mounted) {
            setState(() {
              _isRecording = _controller?.value.isRecordingVideo ?? false;
              _recordingDuration = Duration.zero;
            });
          }
          _showError('Failed to stop recording (record at least 1 second): $e');
        }
      } else {
        try {
          await _controller!.startVideoRecording();
          if (!mounted) return;
          _startRecordingTimer();
          setState(() {
            _isRecording = true;
          });
        } catch (e) {
          // Many Android CameraX devices cannot bind VideoCapture + ImageCapture at high preset.
          if (_activePreset == ResolutionPreset.high && mounted) {
            setState(() => _isInitialized = false);
            final downgraded = await _setupCamera(
              _resolveCameraIndex(_isBackCamera),
              preset: ResolutionPreset.medium,
            );
            if (downgraded && _controller != null && mounted) {
              try {
                await _controller!.startVideoRecording();
                if (!mounted) return;
                _startRecordingTimer();
                setState(() => _isRecording = true);
                return;
              } catch (_) {}
            }
          }
          // Fall back automatically to the native system video camera if embedded CameraX fails.
          _isTogglingRecording = false;
          await _openSystemVideoCamera();
          return;
        }
      }
    } finally {
      _isTogglingRecording = false;
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras == null ||
        _cameras!.length < 2 ||
        _isRecording ||
        _isTogglingRecording) {
      return;
    }

    setState(() {
      _isBackCamera = !_isBackCamera;
      _isInitialized = false;
    });

    await _setupCamera(
      _resolveCameraIndex(_isBackCamera),
      preset: _activePreset,
    );
  }

  void _sendMedia() {
    final path = _capturedFilePath;
    if (path == null) return;
    final file = File(path);
    if (!file.existsSync() || file.lengthSync() <= 0) {
      _showError('Captured media file is missing or empty. Please record again.');
      _retake();
      return;
    }
    Navigator.pop(context, {
      'file': file,
      'type': _capturedIsVideo ? 'video' : 'image',
    });
  }

  void _retake() {
    setState(() {
      _capturedFilePath = null;
      _capturedIsVideo = false;
    });
    if (_controller == null || !_controller!.value.isInitialized) {
      _setupCamera(
        _resolveCameraIndex(_isBackCamera),
        preset: _activePreset,
      );
    }
  }

  @override
  void dispose() {
    _stopRecordingTimer();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_capturedFilePath != null) {
      return _buildPreviewScreen();
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _initFailed
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.videocam_off_rounded,
                        color: Colors.white60,
                        size: 56,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'In-app camera unavailable',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 18),
                      ElevatedButton.icon(
                        onPressed: _openSystemVideoCamera,
                        icon: const Icon(Icons.video_camera_back_rounded),
                        label: const Text('Record Video'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: tabColor,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text(
                          'Close',
                          style: TextStyle(color: Colors.white60),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : !_isInitialized || _controller == null
            ? const Center(child: CircularProgressIndicator())
            : Stack(
                children: [
                  // Camera Preview
                  SizedBox.expand(
                    child: CameraPreview(_controller!),
                  ),

                  // Top Bar
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.6),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.close,
                              color: Colors.white,
                              size: 30,
                            ),
                            onPressed: () => Navigator.pop(context),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!_isRecording)
                                IconButton(
                                  tooltip: 'Use System Video Camera',
                                  icon: const Icon(
                                    Icons.video_camera_back_rounded,
                                    color: Colors.white,
                                    size: 26,
                                  ),
                                  onPressed: _openSystemVideoCamera,
                                ),
                              if (_cameras != null &&
                                  _cameras!.length > 1 &&
                                  !_isRecording)
                                IconButton(
                                  icon: const Icon(
                                    Icons.flip_camera_ios,
                                    color: Colors.white,
                                    size: 30,
                                  ),
                                  onPressed: _switchCamera,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Bottom Controls
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 32,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.6),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          // Photo Button
                          GestureDetector(
                            onTap: _isRecording ? null : _takePicture,
                            child: Container(
                              width: 70,
                              height: 70,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 4,
                                ),
                                color: _isRecording
                                    ? Colors.white.withValues(alpha: 0.3)
                                    : Colors.transparent,
                              ),
                              child: const Icon(
                                Icons.camera_alt,
                                color: Colors.white,
                                size: 35,
                              ),
                            ),
                          ),

                          // Video Button
                          GestureDetector(
                            onTap: _toggleRecording,
                            child: Container(
                              width: 70,
                              height: 70,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _isRecording ? Colors.red : Colors.white,
                                  width: 4,
                                ),
                                color: _isRecording
                                    ? Colors.red
                                    : Colors.transparent,
                              ),
                              child: Icon(
                                _isRecording ? Icons.stop : Icons.videocam,
                                color: Colors.white,
                                size: 35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Recording Indicator
                  if (_isRecording)
                    Positioned(
                      top: 80,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.fiber_manual_record,
                                color: Colors.white,
                                size: 16,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Recording ${_formatDuration(_recordingDuration)}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _buildPreviewScreen() {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Preview
            Center(
              child: _capturedIsVideo
                  ? _RecordedVideoPreview(filePath: _capturedFilePath!)
                  : Image.file(
                      File(_capturedFilePath!),
                      fit: BoxFit.contain,
                    ),
            ),

            // Top Bar
            Positioned(
              top: 16,
              left: 16,
              child: IconButton(
                icon: const Icon(
                  Icons.close,
                  color: Colors.white,
                  size: 30,
                ),
                onPressed: () => Navigator.pop(context),
              ),
            ),

            // Bottom Actions
            Positioned(
              bottom: 32,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  // Retake Button
                  GestureDetector(
                    onTap: _retake,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.refresh,
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                  ),

                  // Send Button
                  GestureDetector(
                    onTap: _sendMedia,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: const BoxDecoration(
                        color: tabColor,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.send,
                        color: Colors.white,
                        size: 32,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordedVideoPreview extends StatefulWidget {
  final String filePath;

  const _RecordedVideoPreview({required this.filePath});

  @override
  State<_RecordedVideoPreview> createState() => _RecordedVideoPreviewState();
}

class _RecordedVideoPreviewState extends State<_RecordedVideoPreview> {
  VideoPlayerController? _videoController;
  bool _initialized = false;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    final controller = VideoPlayerController.file(File(widget.filePath));
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _videoController = controller;
        _initialized = true;
      });
    } catch (_) {
      await controller.dispose();
      if (mounted) {
        setState(() => _loadFailed = true);
      }
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loadFailed) {
      return const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.videocam_rounded, color: Colors.white70, size: 76),
          SizedBox(height: 12),
          Text(
            'Recorded video ready to send',
            style: TextStyle(color: Colors.white70, fontSize: 15),
          ),
        ],
      );
    }

    if (!_initialized || _videoController == null) {
      return const CircularProgressIndicator(color: Colors.white);
    }

    final isPlaying = _videoController!.value.isPlaying;
    return GestureDetector(
      onTap: () async {
        if (isPlaying) {
          await _videoController!.pause();
        } else {
          await _videoController!.play();
        }
        if (mounted) setState(() {});
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          AspectRatio(
            aspectRatio: _videoController!.value.aspectRatio > 0
                ? _videoController!.value.aspectRatio
                : 9 / 16,
            child: VideoPlayer(_videoController!),
          ),
          if (!isPlaying)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 52,
              ),
            ),
        ],
      ),
    );
  }
}