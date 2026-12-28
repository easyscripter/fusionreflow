import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fusionreflow/data/services/background_processing_channel.dart';

const _kotlin =
    'android/app/src/main/kotlin/app/fusionreflow/fusionreflow/'
    'BackgroundProcessingChannel.kt';

void main() {
  test('Kotlin background processing channel constants match Dart', () {
    final source = File(_kotlin).readAsStringSync();
    final kotlin = {
      for (final m in RegExp(r'const val (\w+) = "([^"]*)"').allMatches(source))
        m[1]!: m[2]!,
    };

    expect(kotlin, {
      'CHANNEL': BackgroundProcessingChannel.name,
      'METHOD_REQUEST_NOTIFICATION_PERMISSION':
          BackgroundProcessingChannel.methodRequestNotificationPermission,
      'METHOD_UPDATE_PROGRESS':
          BackgroundProcessingChannel.methodUpdateProgress,
      'METHOD_NOTIFY_COMPLETED':
          BackgroundProcessingChannel.methodNotifyCompleted,
      'METHOD_NOTIFY_FAILED': BackgroundProcessingChannel.methodNotifyFailed,
      'METHOD_STOP': BackgroundProcessingChannel.methodStop,
      'METHOD_CONSUME_PENDING_BOOK_ID':
          BackgroundProcessingChannel.methodConsumePendingBookId,
      'METHOD_IS_POWER_SAVE_MODE':
          BackgroundProcessingChannel.methodIsPowerSaveMode,
      'METHOD_ON_CANCEL_REQUESTED':
          BackgroundProcessingChannel.methodOnCancelRequested,
      'METHOD_ON_OPEN_BOOK': BackgroundProcessingChannel.methodOnOpenBook,
      'ARG_TITLE': BackgroundProcessingChannel.argTitle,
      'ARG_STATUS_TEXT': BackgroundProcessingChannel.argStatusText,
      'ARG_DONE': BackgroundProcessingChannel.argDone,
      'ARG_TOTAL': BackgroundProcessingChannel.argTotal,
      'ARG_CANCELLABLE': BackgroundProcessingChannel.argCancellable,
      'ARG_CANCEL_LABEL': BackgroundProcessingChannel.argCancelLabel,
      'ARG_BOOK_ID': BackgroundProcessingChannel.argBookId,
      'ARG_HEADER': BackgroundProcessingChannel.argHeader,
      'ARG_MESSAGE': BackgroundProcessingChannel.argMessage,
    });
  });
}
