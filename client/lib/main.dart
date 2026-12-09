import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:app_links/app_links.dart';
import 'package:audio_service/audio_service.dart' as audio_service;
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';

import 'core/email_link.dart';
import 'core/logger/logger.dart';
import 'core/theme.dart';
import 'core/utils/ui_utils.dart';
import 'core/network/api_client.dart';
import 'controllers/auth_controller.dart';
import 'controllers/friends_controller.dart';
import 'controllers/invitations_controller.dart';
import 'controllers/room_controller.dart';
import 'controllers/theme_controller.dart';
import 'services/app_settings_service.dart';
import 'services/audio_service.dart';
import 'services/media_notification.dart';
import 'widgets/battery_optimization_dialog.dart';
import 'screens/login_page.dart';
import 'screens/main_screen.dart';
import 'screens/reset_password_page.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

bool get _isDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  logger.init();

  await dotenv.load(fileName: '.env');

  await ApiClient.init();

  MediaNotification? notification;
  if (_isDesktop) {
    // just_audio has no Linux/Windows implementation of its own: playback
    // goes through libmpv. There are no background controls on desktop.
    try {
      JustAudioMediaKit.ensureInitialized();
    } catch (e) {
      // libmpv is not installed: the app still works, without playback.
      logger.error('Audio playback unavailable: libmpv not found', error: e);
    }
  } else {
    // The media notification (lock screen, headphones and Bluetooth controls
    // too). Its buttons act on the room, see MediaNotification.
    notification = await audio_service.AudioService.init(
      builder: MediaNotification.new,
      config: const audio_service.AudioServiceConfig(
        androidNotificationChannelId: 'com.music_room.bg_audio.channel.audio',
        androidNotificationChannelName: 'Music Room Playback',
        androidNotificationOngoing: true,
        androidNotificationIcon: 'drawable/ic_notification',
      ),
    );
  }

  // The theme choice is read before the first frame: no flash of the wrong one.
  final settings = await AppSettingsService.getInstance();

  logger.info('App started');

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthController()),
        ChangeNotifierProvider(
          create: (_) => AudioService(notification: notification),
        ),
        // The room controller needs to know who is logged in to tell whether
        // this device controls the playback.
        ChangeNotifierProxyProvider<AuthController, RoomController>(
          create: (context) =>
              RoomController(audioService: context.read<AudioService>()),
          update: (_, auth, previous) =>
              previous!..setCurrentUserId(auth.user?.id),
        ),
        ChangeNotifierProvider(create: (_) => FriendsController()),
        ChangeNotifierProvider(create: (_) => InvitationsController()),
        ChangeNotifierProxyProvider<AudioService, ThemeController>(
          create: (context) => ThemeController(
            context.read<AudioService>(),
            settings: settings,
            themeMode: settings.themeMode,
          ),
          update: (_, audio, previous) =>
              previous ??
              ThemeController(
                audio,
                settings: settings,
                themeMode: settings.themeMode,
              ),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _appLinks = AppLinks();
  StreamSubscription<Uri>? _linkSubscription;

  @override
  void initState() {
    super.initState();
    // Everything that belongs to the user goes away with the session.
    context.read<AuthController>().onLoggedOut = _clearUserState;
    _initDeepLinks();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final navContext = navigatorKey.currentContext;
      if (navContext != null && navContext.mounted) {
        try {
          logger.info('Showing battery optimization dialog...');
          await showBatteryOptimizationDialog(navContext);
          logger.info('Battery optimization dialog finished.');
        } catch (e, st) {
          logger.error(
            'Battery optimization dialog error',
            error: e,
            stackTrace: st,
          );
        }
      } else {
        logger.info(
          'Battery optimization dialog skipped: context null or not mounted',
        );
      }
    });
  }

  void _clearUserState() {
    context.read<RoomController>().reset();
    context.read<FriendsController>().clear();
    context.read<InvitationsController>().clear();
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    super.dispose();
  }

  void _initDeepLinks() {
    _linkSubscription = _appLinks.uriLinkStream.listen(
      _handleIncomingUri,
      onError: (err) => logger.error('Deep Link Error', error: err),
    );
  }

  void _handleIncomingUri(Uri uri) {
    // The query carries a single-use token: keep it out of the logs.
    logger.debug('Received Deep Link: ${uri.replace(query: '')}');

    final link = parseEmailLink(uri);
    if (link == null) return;

    // A link that launched the app arrives before the first frame, when there
    // is no navigator yet to show anything with.
    if (navigatorKey.currentContext == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openEmailLink(link));
    } else {
      _openEmailLink(link);
    }
  }

  void _openEmailLink(EmailLink link) {
    switch (link.action) {
      case EmailLinkAction.confirmEmail:
        _handleConfirmEmail(link.token);
      case EmailLinkAction.resetPassword:
        _handleResetPassword(link.token);
    }
  }

  Future<void> _handleConfirmEmail(String token) async {
    final currentContext = navigatorKey.currentContext;
    if (currentContext == null) return;

    // The token alone proves the address: no session is needed.
    final auth = currentContext.read<AuthController>();
    try {
      await auth.confirmEmail(token);
      if (currentContext.mounted) {
        UiUtils.showSuccess(
          currentContext,
          'Your email has been successfully verified!',
        );
      }
    } catch (e) {
      if (currentContext.mounted) {
        UiUtils.showError(currentContext, 'Failed to verify email');
      }
    }
  }

  void _handleResetPassword(String token) {
    final currentContext = navigatorKey.currentContext;
    if (currentContext == null) return;

    Navigator.of(currentContext).push(
      MaterialPageRoute(builder: (context) => ResetPasswordPage(token: token)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeController>(
      builder: (context, themeController, _) {
        return MaterialApp(
          title: 'Music Room',
          // Light and dark both follow the colour of the current cover.
          theme: AppTheme.lightThemeWithSeed(themeController.seedColor),
          darkTheme: AppTheme.darkThemeWithSeed(themeController.seedColor),
          themeMode: themeController.themeMode,
          navigatorKey: navigatorKey,
          home: Consumer<AuthController>(
            builder: (context, auth, _) {
              if (auth.isAuthenticated) {
                return const MainScreen();
              } else {
                return const LoginPage();
              }
            },
          ),
        );
      },
    );
  }
}
