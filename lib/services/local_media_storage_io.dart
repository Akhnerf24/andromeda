import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/media_video.dart';

Future<Directory> _mediaDir() async {
  final docDir = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docDir.path, 'media_videos'));
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

Future<File> _indexFile() async {
  final dir = await _mediaDir();
  return File(p.join(dir.path, 'index.json'));
}

Future<List<MediaVideo>> loadLocalVideos() async {
  try {
    final file = await _indexFile();
    if (!await file.exists()) return [];
    final raw = await file.readAsString();
    if (raw.trim().isEmpty) return [];
    final decoded = jsonDecode(raw);
    if (decoded is! List) return [];
    final list = decoded
        .whereType<Map>()
        .map((m) => MediaVideo.fromMap(Map<String, dynamic>.from(m)))
        .toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  } catch (_) {
    return [];
  }
}

Future<void> _writeIndex(List<MediaVideo> items) async {
  final file = await _indexFile();
  final payload = jsonEncode(items.map((e) => e.toMap()).toList());
  await file.writeAsString(payload, flush: true);
}

String _extractVideoExt(String fileName) {
  final ext = p.extension(fileName).toLowerCase();
  const allowed = {'.mp4', '.mov', '.mkv', '.avi', '.webm', '.m4v', '.3gp'};
  if (allowed.contains(ext)) return ext;
  return '.mp4';
}

Future<MediaVideo> saveLocalVideo({
  required String title,
  String? description,
  required String sourceFileName,
  String? sourcePath,
  Uint8List? bytes,
}) async {
  final dir = await _mediaDir();
  final id = 'vid_${DateTime.now().microsecondsSinceEpoch}';
  final ext = _extractVideoExt(sourceFileName);
  final targetPath = p.join(dir.path, '$id$ext');
  final targetFile = File(targetPath);

  int fileSize;
  if (sourcePath != null && sourcePath.isNotEmpty) {
    final sourceFile = File(sourcePath);
    if (await sourceFile.exists()) {
      await sourceFile.copy(targetPath);
      fileSize = await targetFile.length();
    } else if (bytes != null) {
      await targetFile.writeAsBytes(bytes, flush: true);
      fileSize = bytes.length;
    } else {
      throw Exception('File video sumber tidak ditemukan.');
    }
  } else if (bytes != null) {
    await targetFile.writeAsBytes(bytes, flush: true);
    fileSize = bytes.length;
  } else {
    throw Exception('Data video kosong.');
  }

  final video = MediaVideo(
    id: id,
    title: title.trim(),
    description:
        (description?.trim().isEmpty ?? true) ? null : description!.trim(),
    fileName: sourceFileName.trim().isEmpty ? '$id$ext' : sourceFileName.trim(),
    localPath: targetPath,
    fileSizeBytes: fileSize,
    createdAt: DateTime.now(),
  );

  final current = await loadLocalVideos();
  current.insert(0, video);
  await _writeIndex(current);
  return video;
}

Future<void> deleteLocalVideo(MediaVideo video) async {
  final current = await loadLocalVideos();
  current.removeWhere((item) => item.id == video.id);
  await _writeIndex(current);

  final path = video.localPath;
  if (path != null && path.isNotEmpty) {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Abaikan jika file sudah terhapus di luar aplikasi.
    }
  }
}

Future<bool> localVideoExists(MediaVideo video) async {
  final path = video.localPath;
  if (path == null || path.isEmpty) return false;
  try {
    return await File(path).exists();
  } catch (_) {
    return false;
  }
}
