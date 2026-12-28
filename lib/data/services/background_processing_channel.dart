/// Contract of the background book processing channel between Dart and
/// Android Kotlin (`BackgroundProcessingChannel.kt`).
///
/// `background_processing_channel_test` verifies that both copies stay equal.
abstract final class BackgroundProcessingChannel {
  static const name = 'app.fusionreflow/background_processing';

  // Dart -> Android
  static const methodRequestNotificationPermission =
      'requestNotificationPermission';
  static const methodUpdateProgress = 'updateProgress';
  static const methodNotifyCompleted = 'notifyCompleted';
  static const methodNotifyFailed = 'notifyFailed';
  static const methodStop = 'stop';
  static const methodConsumePendingBookId = 'consumePendingBookId';
  static const methodIsPowerSaveMode = 'isPowerSaveMode';

  // Android -> Dart
  static const methodOnCancelRequested = 'onCancelRequested';
  static const methodOnOpenBook = 'onOpenBook';

  // Arguments
  static const argTitle = 'title';
  static const argStatusText = 'statusText';
  static const argDone = 'done';
  static const argTotal = 'total';
  static const argCancellable = 'cancellable';
  static const argCancelLabel = 'cancelLabel';
  static const argBookId = 'bookId';
  static const argHeader = 'header';
  static const argMessage = 'message';
}
