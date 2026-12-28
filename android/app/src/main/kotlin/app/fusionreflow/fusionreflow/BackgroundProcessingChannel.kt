package app.fusionreflow.fusionreflow

/**
 * Контракт канала фоновой обработки книг и уведомлений. Те же значения лежат
 * в Dart (`lib/data/services/background_processing_channel.dart`);
 * `background_processing_channel_test` следит, чтобы копии совпадали.
 */
object BackgroundProcessingChannel {
    const val CHANNEL = "app.fusionreflow/background_processing"

    // Dart -> Android
    const val METHOD_REQUEST_NOTIFICATION_PERMISSION = "requestNotificationPermission"
    const val METHOD_UPDATE_PROGRESS = "updateProgress"
    const val METHOD_NOTIFY_COMPLETED = "notifyCompleted"
    const val METHOD_NOTIFY_FAILED = "notifyFailed"
    const val METHOD_STOP = "stop"
    const val METHOD_CONSUME_PENDING_BOOK_ID = "consumePendingBookId"
    const val METHOD_IS_POWER_SAVE_MODE = "isPowerSaveMode"

    // Android -> Dart
    const val METHOD_ON_CANCEL_REQUESTED = "onCancelRequested"
    const val METHOD_ON_OPEN_BOOK = "onOpenBook"

    // Аргументы
    const val ARG_TITLE = "title"
    const val ARG_STATUS_TEXT = "statusText"
    const val ARG_DONE = "done"
    const val ARG_TOTAL = "total"
    const val ARG_CANCELLABLE = "cancellable"
    const val ARG_CANCEL_LABEL = "cancelLabel"
    const val ARG_BOOK_ID = "bookId"
    const val ARG_HEADER = "header"
    const val ARG_MESSAGE = "message"
}
