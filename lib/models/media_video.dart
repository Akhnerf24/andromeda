import '../utils/formatters.dart';

class MediaVideo {
  const MediaVideo({
    required this.id,
    required this.title,
    this.description,
    required this.fileName,
    this.localPath,
    this.remoteUrl,
    required this.fileSizeBytes,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String? description;
  final String fileName;
  final String? localPath;
  final String? remoteUrl;
  final int fileSizeBytes;
  final DateTime createdAt;

  bool get isStoredLocally => localPath != null && localPath!.trim().isNotEmpty;

  String get formattedSize => formatFileSize(fileSizeBytes);

  String get formattedDate => formatTanggalIndonesia(createdAt);

  MediaVideo copyWith({
    String? id,
    String? title,
    String? description,
    String? fileName,
    String? localPath,
    String? remoteUrl,
    int? fileSizeBytes,
    DateTime? createdAt,
  }) {
    return MediaVideo(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      fileName: fileName ?? this.fileName,
      localPath: localPath ?? this.localPath,
      remoteUrl: remoteUrl ?? this.remoteUrl,
      fileSizeBytes: fileSizeBytes ?? this.fileSizeBytes,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'fileName': fileName,
      'localPath': localPath,
      'remoteUrl': remoteUrl,
      'fileSizeBytes': fileSizeBytes,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  factory MediaVideo.fromMap(Map<String, dynamic> map) {
    return MediaVideo(
      id: map['id']?.toString() ?? '',
      title: map['title'] as String? ?? 'Video Tanpa Judul',
      description: map['description'] as String?,
      fileName: map['fileName'] as String? ?? 'video.mp4',
      localPath: map['localPath'] as String?,
      remoteUrl: map['remoteUrl'] as String?,
      fileSizeBytes: (map['fileSizeBytes'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse(map['createdAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}
