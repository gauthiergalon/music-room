import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart' show MediaItem;

import '../core/logger/logger.dart';
import '../models/track.dart';
import 'media_notification.dart';

/// What the room logic needs from an audio player.
abstract class PlaybackEngine {
  bool get isPlaying;

  /// The loaded track has been played to its end.
  bool get isCompleted;

  Duration get position;
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;

  /// Emits once each time playback reaches the end of the loaded track.
  Stream<void> get completedStream;

  /// Loads [track] from [streamUrl] at [initialPosition] without starting
  /// playback. Completes when the source is ready.
  Future<void> load(
    Track track,
    String streamUrl, {
    Duration initialPosition = Duration.zero,
  });

  void play();
  void pause();
  Future<void> seek(Duration position);

  /// Stops playback and unloads the current track.
  Future<void> stop();

  /// The room actions the media notification triggers.
  set remoteCommands(RemoteCommands? commands);

  /// Which buttons the media notification shows.
  void showRemoteControls({required bool canControl, required bool hasNext});
}

/// Audio player. Notifies its listeners when the current track changes.
class AudioService extends ChangeNotifier implements PlaybackEngine {
  final AudioPlayer _audioPlayer = AudioPlayer();

  /// The media notification, where the platform has one (not on desktop).
  final MediaNotification? _notification;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  Track? _currentTrack;

  AudioService({MediaNotification? notification})
    : _notification = notification {
    _subscriptions.add(
      _audioPlayer.playbackEventStream.listen(
        (_) => _syncNotification(),
        onError: (Object error, StackTrace stackTrace) {
          logger.error('Audio playback error', error: error);
        },
      ),
    );
    _subscriptions.add(
      _audioPlayer.playingStream.listen((_) => _syncNotification()),
    );
    _subscriptions.add(_audioPlayer.durationStream.listen(_showDuration));
  }

  @override
  set remoteCommands(RemoteCommands? commands) =>
      _notification?.commands = commands;

  @override
  void showRemoteControls({required bool canControl, required bool hasNext}) =>
      _notification?.setControls(canControl: canControl, hasNext: hasNext);

  void _syncNotification() {
    _notification?.updatePlayer(
      playing: _audioPlayer.playing,
      processingState: _audioPlayer.processingState,
      position: _audioPlayer.position,
      bufferedPosition: _audioPlayer.bufferedPosition,
    );
  }

  void _showDuration(Duration? duration) {
    final notification = _notification;
    final item = notification?.mediaItem.value;
    if (notification == null || item == null || duration == null) return;
    notification.mediaItem.add(item.copyWith(duration: duration));
  }

  Track? get currentTrack => _currentTrack;

  @override
  bool get isPlaying => _audioPlayer.playing;

  @override
  bool get isCompleted =>
      _audioPlayer.processingState == ProcessingState.completed;

  @override
  Duration get position => _audioPlayer.position;

  @override
  Stream<Duration> get positionStream => _audioPlayer.positionStream;

  @override
  Stream<Duration?> get durationStream => _audioPlayer.durationStream;

  @override
  Stream<void> get completedStream => _audioPlayer.processingStateStream
      .map((state) => state == ProcessingState.completed)
      .distinct()
      .where((completed) => completed);

  @override
  Future<void> load(
    Track track,
    String streamUrl, {
    Duration initialPosition = Duration.zero,
  }) async {
    logger.debug('Audio loading: ${track.title} at $initialPosition');

    if (kIsWeb) {
      // The web implementation of just_audio caches the playlist it was first
      // given for as long as the player stays active, so a second
      // `setAudioSource` would keep playing the previous track. Stopping
      // releases that player; the load below starts a fresh one.
      await _audioPlayer.stop();
    } else if (_audioPlayer.playing) {
      // A playing player would start the new source as soon as it is loaded;
      // whether to play is decided by the caller once the load is done.
      await _audioPlayer.pause();
    }

    _setCurrentTrack(track);

    final imageUrl = track.imageUrl;
    _notification?.mediaItem.add(
      MediaItem(
        id: track.id.toString(),
        title: track.title,
        artist: track.artist,
        duration: track.duration > Duration.zero ? track.duration : null,
        artUri: imageUrl != null ? Uri.tryParse(imageUrl) : null,
      ),
    );
    await _audioPlayer.setAudioSource(
      AudioSource.uri(Uri.parse(streamUrl)),
      initialPosition: initialPosition,
    );
  }

  @override
  void play() {
    logger.debug('Audio play');
    // The future of `play()` only completes when playback stops.
    unawaited(
      _audioPlayer.play().catchError((Object error) {
        logger.error('Audio play failed', error: error);
      }),
    );
  }

  @override
  void pause() {
    logger.debug('Audio pause');
    unawaited(_audioPlayer.pause());
  }

  @override
  Future<void> seek(Duration position) => _audioPlayer.seek(position);

  @override
  Future<void> stop() async {
    logger.debug('Audio stop');
    _setCurrentTrack(null);
    await _audioPlayer.stop();
    // Nothing to show any more: the notification goes away.
    _notification?.mediaItem.add(null);
  }

  void _setCurrentTrack(Track? track) {
    if (_currentTrack == track) return;
    _currentTrack = track;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _audioPlayer.dispose();
    super.dispose();
  }
}
