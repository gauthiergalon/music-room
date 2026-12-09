import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mobile/services/media_notification.dart';

void main() {
  late MediaNotification notification;

  List<MediaAction> actions() => notification.playbackState.value.controls
      .map((control) => control.action)
      .toList();

  setUp(() {
    notification = MediaNotification();
    notification.updatePlayer(
      playing: false,
      processingState: ProcessingState.ready,
      position: Duration.zero,
      bufferedPosition: Duration.zero,
    );
  });

  test('the device in control gets previous, play and next, never stop', () {
    notification.setControls(canControl: true, hasNext: true);
    expect(actions(), [
      MediaAction.skipToPrevious,
      MediaAction.play,
      MediaAction.skipToNext,
    ]);
    expect(notification.playbackState.value.androidCompactActionIndices, [
      0,
      1,
      2,
    ]);

    notification.updatePlayer(
      playing: true,
      processingState: ProcessingState.ready,
      position: Duration.zero,
      bufferedPosition: Duration.zero,
    );
    expect(actions(), [
      MediaAction.skipToPrevious,
      MediaAction.pause,
      MediaAction.skipToNext,
    ]);
  });

  test('next only shows when the queue has a track', () {
    notification.setControls(canControl: true, hasNext: false);
    expect(actions(), [MediaAction.skipToPrevious, MediaAction.play]);
  });

  test('listeners get no buttons', () {
    notification.setControls(canControl: false, hasNext: true);
    expect(actions(), isEmpty);
    expect(notification.playbackState.value.systemActions, isEmpty);
  });

  test('the buttons act on the room', () async {
    final calls = <String>[];
    notification.commands = RemoteCommands(
      play: () => calls.add('play'),
      pause: () => calls.add('pause'),
      next: () => calls.add('next'),
      restart: () => calls.add('restart'),
      seek: (position) => calls.add('seek ${position.inSeconds}'),
    );

    await notification.play();
    await notification.pause();
    await notification.skipToNext();
    await notification.skipToPrevious();
    await notification.seek(const Duration(seconds: 42));

    expect(calls, ['play', 'pause', 'next', 'restart', 'seek 42']);
  });
}
