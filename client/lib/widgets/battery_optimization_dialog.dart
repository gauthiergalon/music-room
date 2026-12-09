import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/logger/logger.dart';
import '../services/app_settings_service.dart';

Future<void> showBatteryOptimizationDialog(BuildContext context) async {
  if (kIsWeb || !Platform.isAndroid) return;

  final settings = await AppSettingsService.getInstance();

  if (settings.batteryOptimizationDismissed) {
    return;
  }

  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text('Battery Optimization'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'To ensure uninterrupted music playback, please disable battery optimization for Music Room.',
          ),
          SizedBox(height: 16),
          Text(
            'This prevents the app from being killed in the background while playing music.',
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            settings.setBatteryOptimizationDismissed(true);
            Navigator.of(ctx).pop();
          },
          child: const Text('Don\'t show again'),
        ),
        FilledButton(
          onPressed: () {
            Navigator.of(ctx).pop();
            _openBatterySettings();
          },
          child: const Text('Open Settings'),
        ),
      ],
    ),
  );
}

Future<void> _openBatterySettings() async {
  if (kIsWeb || !Platform.isAndroid) return;

  try {
    const platform = MethodChannel('com.music_room/battery');
    await platform.invokeMethod<void>('openBatteryOptimizationSettings');
  } catch (e) {
    logger.error('Could not open the battery settings', error: e);
  }
}
