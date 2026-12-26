import 'dart:typed_data';

import '../models/media_video.dart';

final List<MediaVideo> _webSessionVideos = [];

Future<List<MediaVideo>> loadLocalVideos() async =>
    List<MediaVideo>.from(_webSessionVideos);

Future<MediaVideo> saveLocalVideo({
  required String title,
  String? description,
  required String sourceFileName,
  String? sourcePath,
  Uint8List? bytes,
}) async {
  throw UnsupportedError(
    'Penyimpanan file video lokal permanen hanya didukung di aplikasi mobile/desktop (Android/iOS/Windows/macOS).',
  );
}

Future<void> deleteLocalVideo(MediaVideo video) async {
  _webSessionVideos.removeWhere((item) => item.id == video.id);
}

Future<bool> localVideoExists(MediaVideo video) async => false;
