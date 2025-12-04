import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:video_player/video_player.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

class ShortCreatorScreen extends StatefulWidget {
  const ShortCreatorScreen({Key? key}) : super(key: key);

  @override
  State<ShortCreatorScreen> createState() => _ShortCreatorScreenState();
}

class _ShortCreatorScreenState extends State<ShortCreatorScreen> {
  File? _videoFile;
  File? _audioFile;
  late VideoPlayerController _videoController;
  // final AudioPlayer _audioPlayer = AudioPlayer();
  final audioPlayer = AudioPlayer();

  bool _isVideoInit = false;
  bool _isExporting = false;

  String _overlayText = "Your text here";
  double _textX = 0.15; // relative 0-1
  double _textY = 0.65;

  String? _cachedFontPath;

  @override
  void dispose() {
    if (_isVideoInit) _videoController.dispose();
    // _audioPlayer.dispose();
    audioPlayer.dispose();
    super.dispose();
  }

  Future<String> _getFontPath() async {
    if (_cachedFontPath != null && await File(_cachedFontPath!).exists()) {
      return _cachedFontPath!;
    }

    final byteData = await DefaultAssetBundle.of(
      context,
    ).load("assets/fonts/Roboto/Roboto-Regular.ttf");
    final tempDir = await getTemporaryDirectory();
    final fontFile = File("${tempDir.path}/roboto_bold.ttf");
    await fontFile.writeAsBytes(byteData.buffer.asUint8List());
    _cachedFontPath = fontFile.path;
    return fontFile.path;
  }

  Future<void> _pickVideo() async {
    final picker = ImagePicker();
    final XFile? file = await picker.pickVideo(
      source: ImageSource.gallery,
      maxDuration: const Duration(seconds: 60),
    );
    if (file == null) return;

    _videoFile = File(file.path);
    _videoController =
        VideoPlayerController.file(
            _videoFile!,
            videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
          )
          ..initialize()
              .then((_) {
                setState(() => _isVideoInit = true);
              })
              .catchError((e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text("Video init failed: $e")),
                );
              });
  }

  String audioPath = "";
  Future<void> _pickAudio() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.any);
    if (result != null && result.files.single.path != null) {
      _audioFile = File(result.files.single.path!);
      print("path ${result.files.single.path}");
      // await _audioPlayer.setFilePath(_audioFile!.path);
      // await audioPlayer.setSourceDeviceFile(result.files.single.path!);
      // _audioPlayer.play();
      setState(() {
        audioPath = result.files.single.path ?? "";
      });
    }
  }

  Future<void> _togglePreview() async {
    // _audioPlayer.play();

    if (_videoController == null) return;

    if (_videoController!.value.isPlaying) {
      await Future.wait([_videoController!.pause(), audioPlayer.pause()]);
    } else {
      // final currentPos = _videoController!.value.position;

      // // Seek both to same position
      // await Future.wait([
      //   _videoController!.seekTo(currentPos),
      //   audioPlayer.seek(currentPos),
      // ]);

      // Play both together
      await Future.wait([
        _videoController.play(),
        audioPlayer.play(DeviceFileSource(audioPath)),
      ]);
    }

    setState(() {});
  }

  Future<void> _exportFinalVideo() async {
    if (_videoFile == null || !_isVideoInit) return;

    setState(() => _isExporting = true);

    try {
      final tempDir = await getTemporaryDirectory();
      final outputPath =
          "${tempDir.path}/short_${DateTime.now().millisecondsSinceEpoch}.mp4";

      print("${outputPath} outputPath");
      final fontPath = await _getFontPath();

      String videoInput = _videoFile!.path;

      // Step 1: Merge audio if provided
      if (_audioFile != null) {
        final mergedPath =
            "${tempDir.path}/merged_${DateTime.now().millisecondsSinceEpoch}.mp4";

        final mergeSession = await FFmpegKit.executeWithArguments([
          '-i', _videoFile!.path,
          '-i', _audioFile!.path,
          '-map', '0:v', '-map', '1:a',
          '-c:v', 'copy',
          '-c:a', 'aac',
          '-shortest',
          '-y', // overwrite
          mergedPath,
        ]);

        final rc = await mergeSession.getReturnCode();
        if (!ReturnCode.isSuccess(rc)) {
          final logs = await mergeSession.getLogsAsString();
          throw Exception("Audio merge failed: $logs");
        }
        videoInput = mergedPath;
      }

      // Step 2: Add text overlay (must re-encode)
      final safeText = _overlayText.replaceAll("'", "'\\''");

      final drawtextFilter = [
        "drawtext=text='$safeText'",
        "fontfile='$fontPath'",
        'fontcolor=white',
        'fontsize=(h/20)', // responsive font size
        'x=(w*$_textX)',
        'y=(h*$_textY)',
        'borderw=5',
        'bordercolor=black',
        'shadowx=3',
        'shadowy=3',
        'shadowcolor=black@0.8',
      ].join(':');

      final finalSession = await FFmpegKit.executeWithArguments([
        '-i', videoInput,
        '-vf', drawtextFilter,
        '-c:v', 'libx264',
        '-preset', 'ultrafast',
        '-crf', '23',
        '-pix_fmt', 'yuv420p', // important for mobile compatibility
        '-c:a', 'aac',
        '-b:a', '192k',
        '-y',
        outputPath,
      ]);

      final rc2 = await finalSession.getReturnCode();
      if (ReturnCode.isSuccess(rc2)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text("Exported successfully!"),
            action: SnackBarAction(
              label: "Open",
              onPressed: () {
                // You can open with video_player or share
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => VideoPreviewScreen(videoPath: outputPath),
                  ),
                );
              },
            ),
          ),
        );
      } else {
        final logs = await finalSession.getLogsAsString();
        throw Exception("Overlay failed: $logs");
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("Export failed: $e")));
    } finally {
      setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasVideo = _videoFile != null && _isVideoInit;

    return Scaffold(
      appBar: AppBar(title: const Text("Create Short Video")),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: hasVideo
                  ? AspectRatio(
                      aspectRatio: _videoController.value.aspectRatio,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final w = constraints.maxWidth;
                          final h = constraints.maxHeight;
                          return Stack(
                            children: [
                              VideoPlayer(_videoController),
                              Positioned(
                                left: _textX * w,
                                top: _textY * h,
                                child: GestureDetector(
                                  onPanUpdate: (details) {
                                    setState(() {
                                      _textX =
                                          (_textX * w + details.delta.dx) / w;
                                      _textY =
                                          (_textY * h + details.delta.dy) / h;
                                      _textX = _textX.clamp(0.0, 1.0);
                                      _textY = _textY.clamp(0.0, 1.0);
                                    });
                                  },
                                  child: Material(
                                    color: Colors.transparent,
                                    child: Text(
                                      _overlayText,
                                      style: TextStyle(
                                        fontSize: w / 12,
                                        fontWeight: FontWeight.bold,
                                        foreground: Paint()
                                          ..style = PaintingStyle.stroke
                                          ..strokeWidth = 5
                                          ..color = Colors.black,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: _textX * w,
                                top: _textY * h,
                                child: Text(
                                  _overlayText,
                                  style: TextStyle(
                                    fontSize: w / 12,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                    shadows: const [
                                      Shadow(
                                        offset: Offset(3, 3),
                                        blurRadius: 8,
                                        color: Colors.black87,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    )
                  : const Text("Pick a video to start"),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(12.0),
            child: TextField(
              decoration: const InputDecoration(
                labelText: "Overlay Text",
                border: OutlineInputBorder(),
                filled: true,
              ),
              onChanged: (v) => setState(() => _overlayText = v),
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _pickVideo,
                    icon: const Icon(Icons.video_library),
                    label: const Text("Pick Video"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _pickAudio,
                    icon: const Icon(Icons.music_note),
                    label: Text(
                      _audioFile == null ? "Add Audio" : "Change Audio",
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: hasVideo ? _togglePreview : null,
                    icon: Icon(
                      hasVideo && _videoController!.value.isPlaying
                          ? Icons.pause
                          : Icons.play_arrow,
                    ),
                    label: const Text("Preview"),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                    ),
                    onPressed: (_isExporting || !hasVideo)
                        ? null
                        : _exportFinalVideo,
                    icon: _isExporting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.video_file),
                    label: Text(
                      _isExporting ? "Exporting..." : "Export Video",
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

// Optional: Preview exported video
class VideoPreviewScreen extends StatefulWidget {
  final String videoPath;
  const VideoPreviewScreen({Key? key, required this.videoPath})
    : super(key: key);

  @override
  State<VideoPreviewScreen> createState() => _VideoPreviewScreenState();
}

class _VideoPreviewScreenState extends State<VideoPreviewScreen> {
  late VideoPlayerController controller;

  void getPermission() async {
    Map<Permission, PermissionStatus> statuses = await [
      Permission.videos,
      Permission.audio,
      Permission.storage,
    ].request();
    print(statuses);
  }

  @override
  void initState() {
    super.initState();
    getPermission();
    controller = VideoPlayerController.file(File(widget.videoPath))
      ..initialize().then((_) => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black),
      body: Center(
        child: controller.value.isInitialized
            ? AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: VideoPlayer(controller),
              )
            : const CircularProgressIndicator(),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          setState(() {
            controller.value.isPlaying ? controller.pause() : controller.play();
          });
        },
        child: Icon(
          controller.value.isPlaying ? Icons.pause : Icons.play_arrow,
        ),
      ),
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}
