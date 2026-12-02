import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import 'api.dart';
import 'common.dart';
import 'ui.dart';

class MediaTools {
  MediaTools(this.api);
  final Community api;
  final picker = ImagePicker();

  Future<String?> photo({ImageSource source = ImageSource.gallery}) async {
    final selected = await picker.pickImage(
      source: source,
      maxWidth: 2500,
      maxHeight: 2500,
      requestFullMetadata: false,
    );
    if (selected == null) return null;
    Uint8List? compressed;
    for (final (size, quality) in [
      (1600, 83),
      (1300, 73),
      (1000, 64),
      (740, 54),
      (480, 43),
      (320, 35),
    ]) {
      compressed = await FlutterImageCompress.compressWithFile(
        selected.path,
        minWidth: size,
        minHeight: size,
        quality: quality,
        keepExif: false,
        format: CompressFormat.jpeg,
      );
      if (compressed != null &&
          compressed.isNotEmpty &&
          compressed.length <= maxPhoto) {
        return api.upload(compressed, 'image/jpeg');
      }
    }
    throw const ApiError('Şəkli 1 MB-a qədər sıxmaq olmadı. Başqa şəkil seç.');
  }

  Future<({String id, String type})?> video({
    ImageSource source = ImageSource.gallery,
  }) async {
    final selected = await picker.pickVideo(
      source: source,
      maxDuration: const Duration(seconds: 45),
    );
    if (selected == null) return null;
    if (await selected.length() > maxVideo) {
      throw const ApiError('Video 20 MB həddini keçir. Daha qısa video seç.');
    }
    final name = selected.name.toLowerCase();
    final type = name.endsWith('.mov') ? 'video/quicktime' : 'video/mp4';
    if (!name.endsWith('.mp4') &&
        !name.endsWith('.mov') &&
        !name.endsWith('.m4v') &&
        !name.endsWith('.3gp')) {
      throw const ApiError('MP4 və ya MOV formatlı video seç.');
    }
    return (
      id: await api.upload(await selected.readAsBytes(), type),
      type: type,
    );
  }
}

Future<Json> currentPoint() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const ApiError('Telefonda məkan xidmətini aç.');
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission != LocationPermission.whileInUse &&
      permission != LocationPermission.always) {
    throw const ApiError('Konum icazəsini telefon ayarlarından aktivləşdir.');
  }
  try {
    final result = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.medium,
        timeLimit: Duration(seconds: 18),
      ),
    );
    return {'lat': result.latitude, 'lng': result.longitude};
  } catch (_) {
    throw const ApiError('Cari konumu tapmaq olmadı.');
  }
}

Future<void> openPoint(BuildContext context, num lat, num lng) =>
    attempt(context, () async {
      final target = Uri.https('www.google.com', '/maps/search/', {
        'api': '1',
        'query': '$lat,$lng',
      });
      if (!await launchUrl(target, mode: LaunchMode.externalApplication)) {
        throw const ApiError('Xəritəni açmaq olmadı.');
      }
    });

enum Attachment { photo, camera, video, videoCamera, location }

Future<Attachment?> attachmentMenu(
  BuildContext context, {
  bool story = false,
}) => showModalBottomSheet<Attachment>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: paper,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
  ),
  builder: (sheet) => SafeArea(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              story ? 'Hekayə üçün media' : 'Mesaja əlavə et',
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w700,
                letterSpacing: -.8,
              ),
            ),
            const SizedBox(height: 22),
            LayoutBuilder(
              builder: (context, box) => Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (kind, icon, label, tint) in [
                    (
                      Attachment.photo,
                      Icons.photo_library_rounded,
                      'Qalereyadan foto',
                      const Color(0xffe3ebfc),
                    ),
                    (
                      Attachment.camera,
                      Icons.camera_alt_rounded,
                      'Foto çək',
                      const Color(0xffe8efda),
                    ),
                    (
                      Attachment.video,
                      Icons.video_library_rounded,
                      'Qalereyadan video',
                      const Color(0xffeee4f6),
                    ),
                    (
                      Attachment.videoCamera,
                      Icons.videocam_rounded,
                      'Video çək',
                      const Color(0xfffae9db),
                    ),
                    if (!story)
                      (
                        Attachment.location,
                        Icons.location_on_rounded,
                        'Cari konumu göndər',
                        const Color(0xffdcefeb),
                      ),
                  ])
                    SizedBox(
                      width: kind == Attachment.location
                          ? box.maxWidth
                          : (box.maxWidth - 12) / 2,
                      child: Material(
                        color: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: const BorderSide(color: stroke),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => Navigator.pop(sheet, kind),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 18,
                            ),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(13),
                                  decoration: BoxDecoration(
                                    color: tint,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Icon(icon, size: 26, color: forest),
                                ),
                                const SizedBox(height: 11),
                                Text(
                                  label,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  ),
);

class ProtectedPhoto extends StatelessWidget {
  const ProtectedPhoto({
    super.key,
    required this.api,
    required this.id,
    this.height = 170,
    this.fit = BoxFit.cover,
  });
  final Community api;
  final String id;
  final double height;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) => Image.network(
    api.media(id).toString(),
    headers: api.headers,
    width: double.infinity,
    height: height,
    fit: fit,
    loadingBuilder: (_, child, progress) => progress == null
        ? child
        : SizedBox(
            height: height,
            child: const Center(
              child: SizedBox.square(
                dimension: 19,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
    errorBuilder: (_, _, _) => SizedBox(
      height: height,
      child: const Center(
        child: Icon(Icons.broken_image_outlined, color: muted),
      ),
    ),
  );
}

void openMedia(
  BuildContext context,
  Community api,
  String media,
  String type,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => Scaffold(
      backgroundColor: forest,
      appBar: AppBar(
        backgroundColor: forest,
        foregroundColor: Colors.white,
        title: Text(
          type.startsWith('video/') ? 'Video' : 'Foto',
          style: const TextStyle(color: Colors.white),
        ),
      ),
      body: SafeArea(
        child: type.startsWith('video/')
            ? VideoView(api: api, media: media)
            : Center(
                child: InteractiveViewer(
                  child: ProtectedPhoto(
                    api: api,
                    id: media,
                    height: 500,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
      ),
    ),
  ),
);

class VideoView extends StatefulWidget {
  const VideoView({super.key, required this.api, required this.media});
  final Community api;
  final String media;
  @override
  State<VideoView> createState() => _VideoViewState();
}

class _VideoViewState extends State<VideoView> {
  late final controller = VideoPlayerController.networkUrl(
    widget.api.media(widget.media),
    httpHeaders: widget.api.headers,
  );
  late final Future<void> opened = controller.initialize();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: opened,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(
          child: Text(
            'Video açıla bilmədi.',
            style: TextStyle(color: Colors.white),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator(color: lime));
      }
      return ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AspectRatio(
                aspectRatio: value.aspectRatio,
                child: VideoPlayer(controller),
              ),
              VideoProgressIndicator(controller, allowScrubbing: true),
              IconButton(
                onPressed: () {
                  if (value.isPlaying) {
                    controller.pause();
                  } else {
                    controller.play();
                  }
                },
                icon: Icon(
                  value.isPlaying ? Icons.pause : Icons.play_arrow,
                  color: Colors.white,
                ),
                tooltip: 'Oynat və ya dayandır',
              ),
            ],
          ),
        ),
      );
    },
  );
}

class AudioTile extends StatefulWidget {
  const AudioTile({
    super.key,
    required this.api,
    required this.media,
    required this.type,
  });
  final Community api;
  final String media, type;
  @override
  State<AudioTile> createState() => _AudioTileState();
}

class _AudioTileState extends State<AudioTile> {
  final player = AudioPlayer();
  Directory? temp;
  File? file;
  bool loading = false;
  @override
  void dispose() {
    player.dispose();
    temp?.deleteSync(recursive: true);
    super.dispose();
  }

  Future<void> play() async {
    if (loading) return;
    if (player.state == PlayerState.playing) {
      await player.pause();
      return;
    }
    if (player.state == PlayerState.paused) {
      await player.resume();
      return;
    }
    setState(() => loading = true);
    try {
      if (file == null) {
        final bytes = await widget.api.download(widget.media);
        if (!mounted) return;
        final root = await getTemporaryDirectory();
        if (!mounted) return;
        temp = root.createTempSync('avto-audio-');
        final suffix = widget.type == 'audio/aac' ? '.aac' : '.m4a';
        file = File(temp!.uri.resolve('message$suffix').toFilePath())
          ..writeAsBytesSync(bytes);
      }
      await player.play(DeviceFileSource(file!.path));
    } catch (exception) {
      if (mounted) notice(context, exception);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: player.onPlayerStateChanged,
    initialData: player.state,
    builder: (_, state) => TextButton.icon(
      onPressed: loading ? null : play,
      icon: Icon(
        state.data == PlayerState.playing
            ? Icons.pause_circle_outline
            : Icons.play_circle_outline,
      ),
      label: Text(loading ? 'Yüklənir…' : 'Səsli mesaj'),
    ),
  );
}

ImageSource sourceFor(Attachment choice) =>
    choice == Attachment.camera || choice == Attachment.videoCamera
    ? ImageSource.camera
    : ImageSource.gallery;
