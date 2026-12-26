import 'dart:io';

import 'package:video_player/video_player.dart';

VideoPlayerController? createLocalController(String localPath) {
  final file = File(localPath);
  if (!file.existsSync()) return null;
  return VideoPlayerController.file(file);
}
