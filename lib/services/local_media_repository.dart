import 'dart:typed_data';

import '../models/media_video.dart';
import 'local_media_storage_stub.dart'
    if (dart.library.io) 'local_media_storage_io.dart' as platform;

abstract class MediaRepository {
  Future<List<MediaVideo>> fetchVideos();
  Future<MediaVideo> saveVideo({
    required String title,
    String? description,
    required String sourceFileName,
    String? sourcePath,
    Uint8List? bytes,
  });
  Future<void> deleteVideo(MediaVideo video);
  Future<bool> localFileExists(MediaVideo video);
}

class LocalMediaRepository implements MediaRepository {
  @override
  Future<List<MediaVideo>> fetchVideos() => platform.loadLocalVideos();

  @override
  Future<MediaVideo> saveVideo({
    required String title,
    String? description,
    required String sourceFileName,
    String? sourcePath,
    Uint8List? bytes,
  }) {
    return platform.saveLocalVideo(
      title: title,
      description: description,
      sourceFileName: sourceFileName,
      sourcePath: sourcePath,
      bytes: bytes,
    );
  }

  @override
  Future<void> deleteVideo(MediaVideo video) => platform.deleteLocalVideo(video);

  @override
  Future<bool> localFileExists(MediaVideo video) =>
      platform.localVideoExists(video);
}

class InMemoryMediaRepository implements MediaRepository {
  InMemoryMediaRepository([List<MediaVideo>? initial])
      : _items = List<MediaVideo>.from(initial ?? const []);

  final List<MediaVideo> _items;

  @override
  Future<List<MediaVideo>> fetchVideos() async => List<MediaVideo>.from(_items);

  @override
  Future<MediaVideo> saveVideo({
    required String title,
    String? description,
    required String sourceFileName,
    String? sourcePath,
    Uint8List? bytes,
  }) async {
    final video = MediaVideo(
      id: 'vid-${DateTime.now().microsecondsSinceEpoch}',
      title: title.trim(),
      description: (description?.trim().isEmpty ?? true) ? null : description!.trim(),
      fileName: sourceFileName,
      localPath: sourcePath ?? '/local/$sourceFileName',
      fileSizeBytes: bytes?.length ?? 0,
      createdAt: DateTime.now(),
    );
    _items.insert(0, video);
    return video;
  }

  @override
  Future<void> deleteVideo(MediaVideo video) async {
    _items.removeWhere((item) => item.id == video.id);
  }

  @override
  Future<bool> localFileExists(MediaVideo video) async =>
      video.isStoredLocally;
}
