package app.fusionreflow.fusionreflow

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

/**
 * Foreground-сервис (`dataSync`, `stopWithTask="false"`), удерживающий
 * процесс живым на время конвертации книги и подсчёта страниц, а также
 * управляющий уведомлениями в шторке Android.
 *
 * `startForegroundService()` и `startForeground()` вызываются **один раз**
 * при переходе в foreground-режим. Все последующие обновления прогресса идут
 * напрямую через `NotificationManagerCompat.notify()`, чтобы не нарушать
 * фоновые ограничения Android 12–17 при свёрнутом или смахнутом приложении.
 */
class BookProcessingService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureChannels(this)
        when (intent?.action) {
            ACTION_UPDATE -> {
                isStartPending = false
                val notification = buildProgressNotification(
                    context = this,
                    title = intent.getStringExtra(EXTRA_TITLE).orEmpty(),
                    statusText = intent.getStringExtra(EXTRA_STATUS_TEXT).orEmpty(),
                    done = intent.getIntExtra(EXTRA_DONE, 0),
                    total = intent.getIntExtra(EXTRA_TOTAL, 0),
                    cancellable = intent.getBooleanExtra(EXTRA_CANCELLABLE, false),
                    cancelLabel = intent.getStringExtra(EXTRA_CANCEL_LABEL).orEmpty(),
                )
                if (isForegroundRunning) {
                    notifyProgress(this, notification)
                } else {
                    enterForeground(notification)
                }
                if (stopRequested) {
                    stopRequested = false
                    isForegroundRunning = false
                    stopForeground(STOP_FOREGROUND_REMOVE)
                    stopSelf()
                }
            }
            ACTION_CANCEL -> {
                (application as? FusionReflowApplication)?.dispatchCancelRequested()
            }
            ACTION_STOP -> {
                stopRequested = false
                isStartPending = false
                isForegroundRunning = false
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }
        }
        return START_NOT_STICKY
    }

    override fun onTimeout(startId: Int, fgsType: Int) {
        Log.w(TAG, "Foreground service timeout (fgsType=$fgsType), stopping")
        isStartPending = false
        isForegroundRunning = false
        (application as? FusionReflowApplication)?.onServiceTimeout()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        stopRequested = false
        isStartPending = false
        isForegroundRunning = false
        super.onDestroy()
    }

    private fun enterForeground(notification: Notification) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    PROGRESS_NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                )
            } else {
                startForeground(PROGRESS_NOTIFICATION_ID, notification)
            }
            isForegroundRunning = true
        } catch (e: SecurityException) {
            isForegroundRunning = false
            Log.w(TAG, "Cannot start foreground service: ${e.message}")
            stopSelf()
        } catch (e: Exception) {
            isForegroundRunning = false
            Log.w(TAG, "startForeground failed: ${e.message}")
            stopSelf()
        }
    }

    companion object {
        private const val TAG = "BookProcessingService"

        const val CHANNEL_PROGRESS = "book_processing_progress"
        const val CHANNEL_RESULT = "book_processing_result"

        const val PROGRESS_NOTIFICATION_ID = 1001
        private const val RESULT_NOTIFICATION_BASE_ID = 2000

        const val EXTRA_OPEN_BOOK_ID = "app.fusionreflow.EXTRA_OPEN_BOOK_ID"

        private const val ACTION_UPDATE = "app.fusionreflow.action.UPDATE"
        private const val ACTION_CANCEL = "app.fusionreflow.action.CANCEL"
        private const val ACTION_STOP = "app.fusionreflow.action.STOP"

        private const val EXTRA_TITLE = "title"
        private const val EXTRA_STATUS_TEXT = "statusText"
        private const val EXTRA_DONE = "done"
        private const val EXTRA_TOTAL = "total"
        private const val EXTRA_CANCELLABLE = "cancellable"
        private const val EXTRA_CANCEL_LABEL = "cancelLabel"

        @Volatile
        private var isForegroundRunning: Boolean = false

        @Volatile
        private var isStartPending: Boolean = false

        @Volatile
        private var stopRequested: Boolean = false

        fun ensureChannels(context: Context) {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            val progressChannel = NotificationChannel(
                CHANNEL_PROGRESS,
                context.getString(R.string.notification_channel_processing),
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                setShowBadge(false)
                enableVibration(false)
                setSound(null, null)
            }
            val resultChannel = NotificationChannel(
                CHANNEL_RESULT,
                context.getString(R.string.notification_channel_result),
                NotificationManager.IMPORTANCE_DEFAULT,
            )
            manager.createNotificationChannel(progressChannel)
            manager.createNotificationChannel(resultChannel)
        }

        fun startOrUpdate(
            context: Context,
            title: String,
            statusText: String,
            done: Int,
            total: Int,
            cancellable: Boolean,
            cancelLabel: String,
        ) {
            stopRequested = false
            ensureChannels(context)
            // Already running in foreground: update the notification in-place
            // without calling startForegroundService() again from background.
            if (isForegroundRunning || isStartPending) {
                val notification = buildProgressNotification(
                    context = context,
                    title = title,
                    statusText = statusText,
                    done = done,
                    total = total,
                    cancellable = cancellable,
                    cancelLabel = cancelLabel,
                )
                notifyProgress(context, notification)
                return
            }

            isStartPending = true
            val intent = Intent(context, BookProcessingService::class.java).apply {
                action = ACTION_UPDATE
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_STATUS_TEXT, statusText)
                putExtra(EXTRA_DONE, done)
                putExtra(EXTRA_TOTAL, total)
                putExtra(EXTRA_CANCELLABLE, cancellable)
                putExtra(EXTRA_CANCEL_LABEL, cancelLabel)
            }
            try {
                ContextCompat.startForegroundService(context, intent)
            } catch (e: SecurityException) {
                isStartPending = false
                Log.w(TAG, "Cannot start foreground service: ${e.message}")
            } catch (e: Exception) {
                isStartPending = false
                Log.w(TAG, "startForegroundService failed: ${e.message}")
            }
        }

        fun stop(context: Context) {
            if (isStartPending && !isForegroundRunning) {
                // Avoid stopping before onStartCommand() fulfills
                // startForegroundService() (ForegroundServiceDidNotStartInTimeException).
                stopRequested = true
                return
            }
            stopRequested = false
            isStartPending = false
            isForegroundRunning = false
            val intent = Intent(context, BookProcessingService::class.java).apply {
                action = ACTION_STOP
            }
            try {
                context.stopService(intent)
            } catch (e: Exception) {
                Log.w(TAG, "stopService failed: ${e.message}")
            }
        }

        private fun buildProgressNotification(
            context: Context,
            title: String,
            statusText: String,
            done: Int,
            total: Int,
            cancellable: Boolean,
            cancelLabel: String,
        ): Notification {
            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val contentPendingIntent = PendingIntent.getActivity(
                context,
                0,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val builder = NotificationCompat.Builder(context, CHANNEL_PROGRESS)
                .setSmallIcon(R.drawable.ic_stat_book)
                .setContentTitle(title)
                .setContentText(statusText)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                .setContentIntent(contentPendingIntent)
                .setCategory(NotificationCompat.CATEGORY_PROGRESS)
                .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)

            if (total > 0) {
                builder.setProgress(total, done.coerceIn(0, total), false)
            } else {
                builder.setProgress(0, 0, true)
            }

            if (cancellable && cancelLabel.isNotEmpty()) {
                val cancelIntent = Intent(context, BookProcessingService::class.java).apply {
                    action = ACTION_CANCEL
                }
                val cancelPendingIntent = PendingIntent.getService(
                    context,
                    1,
                    cancelIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                builder.addAction(0, cancelLabel, cancelPendingIntent)
            }

            return builder.build()
        }

        private fun notifyProgress(context: Context, notification: Notification) {
            if (!canPostNotifications(context)) return
            NotificationManagerCompat.from(context).notify(PROGRESS_NOTIFICATION_ID, notification)
        }

        fun notifyCompleted(
            context: Context,
            bookId: String,
            title: String,
            header: String,
        ) {
            if (!canPostNotifications(context)) return
            ensureChannels(context)
            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(EXTRA_OPEN_BOOK_ID, bookId)
            }
            val requestCode = RESULT_NOTIFICATION_BASE_ID + (bookId.hashCode() and 0x0FFF)
            val pendingIntent = PendingIntent.getActivity(
                context,
                requestCode,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val notification = NotificationCompat.Builder(context, CHANNEL_RESULT)
                .setSmallIcon(R.drawable.ic_stat_book)
                .setContentTitle(header)
                .setContentText(title)
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .build()
            NotificationManagerCompat.from(context).notify(requestCode, notification)
        }

        fun notifyFailed(
            context: Context,
            title: String,
            header: String,
            message: String,
        ) {
            if (!canPostNotifications(context)) return
            ensureChannels(context)
            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val text = when {
                message.isNotBlank() && title.isNotBlank() -> "$title — $message"
                title.isNotBlank() -> title
                else -> message
            }
            val requestCode = RESULT_NOTIFICATION_BASE_ID + ((title + message).hashCode() and 0x0FFF)
            val pendingIntent = PendingIntent.getActivity(
                context,
                requestCode,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val notification = NotificationCompat.Builder(context, CHANNEL_RESULT)
                .setSmallIcon(R.drawable.ic_stat_book)
                .setContentTitle(header)
                .setContentText(text)
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .build()
            NotificationManagerCompat.from(context).notify(requestCode, notification)
        }

        private fun canPostNotifications(context: Context): Boolean {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                val granted = ContextCompat.checkSelfPermission(
                    context,
                    Manifest.permission.POST_NOTIFICATIONS,
                ) == PackageManager.PERMISSION_GRANTED
                if (!granted) return false
            }
            return NotificationManagerCompat.from(context).areNotificationsEnabled()
        }
    }
}
