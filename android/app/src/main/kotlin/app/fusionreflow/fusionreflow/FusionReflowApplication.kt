package app.fusionreflow.fusionreflow

import android.Manifest
import android.app.Application
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.DataInputStream
import java.io.FileNotFoundException
import java.util.concurrent.Executors

/**
 * Держит единый [FlutterEngine] в [FlutterEngineCache], чтобы конвертация и
 * подсчёт страниц не прерывались при сворачивании или смахивании
 * [MainActivity] из недавних, и освобождает движок сразу после завершения
 * фоновой работы.
 */
class FusionReflowApplication : Application() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()

    private var backgroundChannel: MethodChannel? = null
    private var pendingBookId: String? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var notificationPermissionRequested = false

    @Volatile
    var isUiVisible: Boolean = false

    @Volatile
    var isProcessingActive: Boolean = false

    var activeActivity: MainActivity? = null

    fun ensureEngine(): FlutterEngine {
        val cache = FlutterEngineCache.getInstance()
        val existing = cache.get(ENGINE_ID)
        if (existing != null) return existing

        val engine = FlutterEngine(this)
        registerChannels(engine)
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault(),
        )
        cache.put(ENGINE_ID, engine)
        return engine
    }

    private fun registerChannels(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, DocumentChannel.CHANNEL)
            .setMethodCallHandler(::onDocumentCall)

        backgroundChannel = MethodChannel(
            engine.dartExecutor.binaryMessenger,
            BackgroundProcessingChannel.CHANNEL,
        ).also { channel ->
            channel.setMethodCallHandler(::onBackgroundCall)
        }
    }

    private fun onDocumentCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            DocumentChannel.METHOD_PICK -> {
                val activity = activeActivity
                if (activity == null) {
                    result.error(DocumentChannel.ERROR_PICK_FAILED, "No active activity", null)
                } else {
                    activity.pick(result)
                }
            }
            DocumentChannel.METHOD_OPEN_FD ->
                openFd(call.argument<String>(DocumentChannel.ARG_URI), result)
            DocumentChannel.METHOD_LOAD_PDF_MODEL -> loadPdfModel(result)
            else -> result.notImplemented()
        }
    }

    private fun onBackgroundCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            BackgroundProcessingChannel.METHOD_REQUEST_NOTIFICATION_PERMISSION ->
                requestNotificationPermission(result)
            BackgroundProcessingChannel.METHOD_UPDATE_PROGRESS -> {
                isProcessingActive = true
                BookProcessingService.startOrUpdate(
                    context = this,
                    title = call.argument<String>(BackgroundProcessingChannel.ARG_TITLE).orEmpty(),
                    statusText = call
                        .argument<String>(BackgroundProcessingChannel.ARG_STATUS_TEXT)
                        .orEmpty(),
                    done = call.argument<Int>(BackgroundProcessingChannel.ARG_DONE) ?: 0,
                    total = call.argument<Int>(BackgroundProcessingChannel.ARG_TOTAL) ?: 0,
                    cancellable = call
                        .argument<Boolean>(BackgroundProcessingChannel.ARG_CANCELLABLE) ?: false,
                    cancelLabel = call
                        .argument<String>(BackgroundProcessingChannel.ARG_CANCEL_LABEL)
                        .orEmpty(),
                )
                result.success(null)
            }
            BackgroundProcessingChannel.METHOD_NOTIFY_COMPLETED -> {
                val bookId = call.argument<String>(BackgroundProcessingChannel.ARG_BOOK_ID)
                val title = call.argument<String>(BackgroundProcessingChannel.ARG_TITLE).orEmpty()
                val header = call.argument<String>(BackgroundProcessingChannel.ARG_HEADER).orEmpty()
                if (!isUiVisible && !bookId.isNullOrEmpty()) {
                    BookProcessingService.notifyCompleted(this, bookId, title, header)
                }
                result.success(null)
            }
            BackgroundProcessingChannel.METHOD_NOTIFY_FAILED -> {
                val title = call.argument<String>(BackgroundProcessingChannel.ARG_TITLE).orEmpty()
                val header = call.argument<String>(BackgroundProcessingChannel.ARG_HEADER).orEmpty()
                val message = call
                    .argument<String>(BackgroundProcessingChannel.ARG_MESSAGE)
                    .orEmpty()
                if (!isUiVisible) {
                    BookProcessingService.notifyFailed(this, title, header, message)
                }
                result.success(null)
            }
            BackgroundProcessingChannel.METHOD_STOP -> {
                isProcessingActive = false
                BookProcessingService.stop(this)
                result.success(null)
                destroyEngineIfOrphaned()
            }
            BackgroundProcessingChannel.METHOD_CONSUME_PENDING_BOOK_ID -> {
                val id = pendingBookId
                pendingBookId = null
                result.success(id)
            }
            BackgroundProcessingChannel.METHOD_IS_POWER_SAVE_MODE -> {
                val powerManager = getSystemService(PowerManager::class.java)
                result.success(powerManager?.isPowerSaveMode ?: false)
            }
            else -> result.notImplemented()
        }
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            result.success(true)
            return
        }
        if (notificationPermissionRequested) {
            result.success(false)
            return
        }
        val activity = activeActivity
        if (activity == null) {
            result.success(false)
            return
        }
        if (pendingPermissionResult != null) {
            result.success(false)
            return
        }
        notificationPermissionRequested = true
        pendingPermissionResult = result
        activity.launchNotificationPermissionRequest()
    }

    fun onNotificationPermissionResult(granted: Boolean) {
        val result = pendingPermissionResult ?: return
        pendingPermissionResult = null
        result.success(granted)
    }

    fun handleOpenBookIntent(bookId: String) {
        if (bookId.isEmpty()) return
        val channel = backgroundChannel
        if (channel == null) {
            pendingBookId = bookId
            return
        }
        mainHandler.post {
            channel.invokeMethod(
                BackgroundProcessingChannel.METHOD_ON_OPEN_BOOK,
                mapOf(BackgroundProcessingChannel.ARG_BOOK_ID to bookId),
                object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        // Handled by running Dart coordinator.
                    }

                    override fun error(code: String, message: String?, details: Any?) {
                        pendingBookId = bookId
                    }

                    override fun notImplemented() {
                        pendingBookId = bookId
                    }
                },
            )
        }
    }

    fun dispatchCancelRequested() {
        mainHandler.post {
            backgroundChannel?.invokeMethod(
                BackgroundProcessingChannel.METHOD_ON_CANCEL_REQUESTED,
                null,
            )
        }
    }

    fun onServiceTimeout() {
        isProcessingActive = false
        dispatchCancelRequested()
        destroyEngineIfOrphaned()
    }

    fun onActivityDestroyed(
        activity: MainActivity,
        isFinishing: Boolean,
        isChangingConfigurations: Boolean,
    ) {
        if (activeActivity === activity) {
            activeActivity = null
            pendingPermissionResult?.success(false)
            pendingPermissionResult = null
        }
        if (isFinishing && !isChangingConfigurations && !isProcessingActive) {
            destroyCachedEngine()
        }
    }

    private fun destroyEngineIfOrphaned() {
        if (activeActivity == null && !isProcessingActive) {
            mainHandler.post {
                if (activeActivity == null && !isProcessingActive) {
                    destroyCachedEngine()
                }
            }
        }
    }

    private fun destroyCachedEngine() {
        val cache = FlutterEngineCache.getInstance()
        val engine = cache.get(ENGINE_ID) ?: return
        cache.remove(ENGINE_ID)
        backgroundChannel = null
        engine.destroy()
    }

    /** Новый дескриптор: владение переходит Dart и дальше мосту (он закроет). */
    private fun openFd(uri: String?, result: MethodChannel.Result) {
        if (uri == null) {
            result.error(DocumentChannel.ERROR_BAD_ARGS, "uri is required", null)
            return
        }
        try {
            val fd = contentResolver.openFileDescriptor(Uri.parse(uri), "r")?.detachFd()
            if (fd == null) {
                result.error(DocumentChannel.ERROR_NO_FILE, "Cannot open $uri", null)
            } else {
                result.success(fd)
            }
        } catch (e: Exception) {
            result.error(DocumentChannel.ERROR_NO_ACCESS, e.message, null)
        }
    }

    /** Читает байты ONNX-модели раскладки PDF из assets в фоновом потоке; null в открытой сборке. */
    private fun loadPdfModel(result: MethodChannel.Result) {
        ioExecutor.execute {
            try {
                val bytes = readAssetBytesExact("models/egret_medium_int8.onnx")
                mainHandler.post { result.success(bytes) }
            } catch (_: FileNotFoundException) {
                mainHandler.post { result.success(null) }
            } catch (t: Throwable) {
                mainHandler.post { result.error(DocumentChannel.ERROR_NO_FILE, t.message, null) }
            }
        }
    }

    private fun readAssetBytesExact(assetPath: String): ByteArray {
        return try {
            assets.openFd(assetPath).use { afd ->
                val length = afd.length
                if (length in 0..Int.MAX_VALUE.toLong()) {
                    val buffer = ByteArray(length.toInt())
                    afd.createInputStream().use { input ->
                        DataInputStream(input).readFully(buffer)
                    }
                    buffer
                } else {
                    assets.open(assetPath).use { it.readBytes() }
                }
            }
        } catch (e: FileNotFoundException) {
            throw e
        } catch (_: Exception) {
            assets.open(assetPath).use { it.readBytes() }
        }
    }

    companion object {
        const val ENGINE_ID = "main_engine"
    }
}
