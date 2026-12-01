import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/error_redaction.dart';
import 'core/licenses.dart';
import 'features/capture/application/capture_providers.dart';
import 'features/capture/data/phone_capture.dart';
import 'features/reminders/application/reminder_providers.dart';
import 'features/reminders/data/local_notifications_gateway.dart';

/// Paper capture is turned on with `--dart-define=YAADI_CAPTURE=true` until
/// reading works end to end (M3).
const _captureEnabled = bool.fromEnvironment('YAADI_CAPTURE');

void main() {
  redactErrorsInRelease();
  registerBundledLicenses();
  final phone =
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  runApp(
    ProviderScope(
      overrides: [
        // Phones remind; the web demo and tests keep the stand-in.
        if (phone)
          reminderGatewayProvider.overrideWithValue(
            LocalNotificationsGateway(),
          ),
        // The scanner needs Google Play services, so Android only.
        if (android && _captureEnabled)
          captureGatewayProvider.overrideWithValue(phoneCaptureGateway()),
      ],
      child: const YaadiApp(),
    ),
  );
}
