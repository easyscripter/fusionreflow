import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:fusionreflow/data/services/background_processing_channel.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'background_processing_service.g.dart';

/// Stateless wrapper around [BackgroundProcessingChannel] for controlling the
/// Android foreground service and notifications.
///
/// Safe no-op on non-Android platforms and when the plugin channel is not
/// registered (e.g. widget tests).
class BackgroundProcessingService {
  /// Creates the service; channel and platform check are injectable for tests.
  const new({
    this._channel = const MethodChannel(BackgroundProcessingChannel.name),
    this._isAndroid,
  });

  final MethodChannel _channel;
  final bool Function()? _isAndroid;

  bool get _supported =>
      _isAndroid?.call() ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  /// Registers callbacks for Android -> Dart channel invocations.
  void setEventHandlers({
    VoidCallback? onCancelRequested,
    ValueChanged<String>? onOpenBook,
  }) {
    if (!_supported) return;
    if (onCancelRequested == null && onOpenBook == null) {
      _channel.setMethodCallHandler(null);
      return;
    }
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case BackgroundProcessingChannel.methodOnCancelRequested:
          onCancelRequested?.call();
        case BackgroundProcessingChannel.methodOnOpenBook:
          final args = call.arguments;
          if (args is Map<Object?, Object?>) {
            final bookId = args[BackgroundProcessingChannel.argBookId];
            if (bookId is String && bookId.isNotEmpty) {
              onOpenBook?.call(bookId);
            }
          }
      }
    });
  }

  /// Requests `POST_NOTIFICATIONS` on Android 13+ once. Never throws.
  Future<bool> requestNotificationPermission() async {
    if (!_supported) return true;
    try {
      return await _channel.invokeMethod<bool>(
            BackgroundProcessingChannel.methodRequestNotificationPermission,
          ) ??
          true;
    } on MissingPluginException {
      return true;
    } on PlatformException {
      return false;
    }
  }

  /// Starts or updates the ongoing foreground notification.
  Future<void> updateProgress({
    required String title,
    required String statusText,
    required int done,
    required int total,
    required bool cancellable,
    String cancelLabel = '',
  }) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>(
        BackgroundProcessingChannel.methodUpdateProgress,
        {
          BackgroundProcessingChannel.argTitle: title,
          BackgroundProcessingChannel.argStatusText: statusText,
          BackgroundProcessingChannel.argDone: done,
          BackgroundProcessingChannel.argTotal: total,
          BackgroundProcessingChannel.argCancellable: cancellable,
          BackgroundProcessingChannel.argCancelLabel: cancelLabel,
        },
      );
    } on MissingPluginException {
      // No-op when channel is absent (tests / non-Android).
    } on PlatformException {
      // Native side logs FGS errors; never break import flow.
    }
  }

  /// Posts a completion notification if the app UI is not visible.
  Future<void> notifyCompleted({
    required String bookId,
    required String title,
    required String header,
  }) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>(
        BackgroundProcessingChannel.methodNotifyCompleted,
        {
          BackgroundProcessingChannel.argBookId: bookId,
          BackgroundProcessingChannel.argTitle: title,
          BackgroundProcessingChannel.argHeader: header,
        },
      );
    } on MissingPluginException {
      // No-op when channel is absent.
    } on PlatformException {
      // Notification failure must not crash background processing.
    }
  }

  /// Posts a failure notification if the app UI is not visible.
  Future<void> notifyFailed({
    required String title,
    required String header,
    String message = '',
  }) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>(
        BackgroundProcessingChannel.methodNotifyFailed,
        {
          BackgroundProcessingChannel.argTitle: title,
          BackgroundProcessingChannel.argHeader: header,
          BackgroundProcessingChannel.argMessage: message,
        },
      );
    } on MissingPluginException {
      // No-op when channel is absent.
    } on PlatformException {
      // Notification failure must not crash background processing.
    }
  }

  /// Stops the foreground service and clears the ongoing notification.
  Future<void> stop() async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>(BackgroundProcessingChannel.methodStop);
    } on MissingPluginException {
      // No-op when channel is absent.
    } on PlatformException {
      // Native side logs stop errors.
    }
  }

  /// Reads and clears a book id passed via notification tap on cold start.
  Future<String?> consumePendingBookId() async {
    if (!_supported) return null;
    try {
      return await _channel.invokeMethod<String>(
        BackgroundProcessingChannel.methodConsumePendingBookId,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// True when Android Power Save Mode is currently enabled.
  Future<bool> isPowerSaveMode() async {
    if (!_supported) return false;
    try {
      return await _channel.invokeMethod<bool>(
            BackgroundProcessingChannel.methodIsPowerSaveMode,
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

/// Provides the [BackgroundProcessingService].
@Riverpod(keepAlive: true)
BackgroundProcessingService backgroundProcessingService(Ref ref) =>
    const BackgroundProcessingService();
