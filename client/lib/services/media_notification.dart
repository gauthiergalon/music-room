import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

/// The room actions behind the buttons of the media notification (and of the
/// lock screen, headphones, Bluetooth controls...).
class RemoteCommands {
  const RemoteCommands({
    required this.play,
    required this.pause,
    required this.next,
    required this.restart,
    required this.seek,
  });

  final void Function() play;
  final void Function() pause;

  /// Skips to the next track of the queue.
  final void Function() next;

  /// "Previous": the room has no previous track, so the current one starts
  /// over, as most players do.
  final void Function() restart;
  final void Function(Duration position) seek;
}

/// The media notification. Its buttons act on the room, never on this
/// device's player alone: pausing from the notification pauses the room, so
/// the device cannot drift out of sync. Only the device in control of the
/// playback gets buttons; the others just show what is playing.
class MediaNotification extends BaseAudioHandler {
  RemoteCommands? commands;

  bool _canControl = false;
  bool _hasNext = false;
  bool _playing = false;
  ProcessingState _processingState = ProcessingState.idle;
  Duration _position = Duration.zero;
  Duration _bufferedPosition = Duration.zero;

  /// Which buttons to show: previous, play/pause and next for the device in
  /// control (next only when the queue has a track), none otherwise.
  void setControls({required bool canControl, required bool hasNext}) {
    if (canControl == _canControl && hasNext == _hasNext) return;
    _canControl = canControl;
    _hasNext = hasNext;
    _broadcast();
  }

  /// Mirrors the state of this device's player.
  void updatePlayer({
    required bool playing,
    required ProcessingState processingState,
    required Duration position,
    required Duration bufferedPosition,
  }) {
    _playing = playing;
    _processingState = processingState;
    _position = position;
    _bufferedPosition = bufferedPosition;
    _broadcast();
  }

  void _broadcast() {
    final controls = [
      if (_canControl) ...[
        MediaControl.skipToPrevious,
        _playing ? MediaControl.pause : MediaControl.play,
        if (_hasNext) MediaControl.skipToNext,
      ],
    ];

    playbackState.add(
      PlaybackState(
        controls: controls,
        systemActions: _canControl ? const {MediaAction.seek} : const {},
        androidCompactActionIndices: List.generate(controls.length, (i) => i),
        processingState: switch (_processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: _playing,
        updatePosition: _position,
        bufferedPosition: _bufferedPosition,
      ),
    );
  }

  @override
  Future<void> play() async => commands?.play();

  @override
  Future<void> pause() async => commands?.pause();

  @override
  Future<void> skipToNext() async => commands?.next();

  @override
  Future<void> skipToPrevious() async => commands?.restart();

  @override
  Future<void> seek(Duration position) async => commands?.seek(position);
}
