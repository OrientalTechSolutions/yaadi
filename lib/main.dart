import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/error_redaction.dart';
import 'core/licenses.dart';
import 'features/capture/application/capture_providers.dart';
import 'features/capture/data/http_paper_reader.dart';
import 'features/capture/data/phone_capture.dart';
import 'features/reminders/application/reminder_providers.dart';
import 'features/reminders/data/local_notifications_gateway.dart';

/// The reading server, for example `https://reader.example.com/`. Without
/// it papers are still scanned and kept, and their details are typed in.
const _readerUrl = String.fromEnvironment('YAADI_READER_URL');

/// Sent as `x-yaadi-key` when the server sets `APP_KEY`.
const _readerKey = String.fromEnvironment('YAADI_READER_KEY');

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
        if (android)
          captureGatewayProvider.overrideWithValue(phoneCaptureGateway()),
        if (android && _readerUrl != '')
          paperReaderProvider.overrideWithValue(
            httpPaperReader(
              Uri.parse(_readerUrl),
              appKey: _readerKey == '' ? null : _readerKey,
            ),
          ),
      ],
      child: const YaadiApp(),
    ),
  );
}
