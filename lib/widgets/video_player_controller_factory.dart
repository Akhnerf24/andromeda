import 'package:video_player/video_player.dart';

import 'video_player_controller_stub.dart'
    if (dart.library.io) 'video_player_controller_io.dart' as platform;

VideoPlayerController? createLocalVideoController(String localPath) {
  return platform.createLocalController(localPath);
}
