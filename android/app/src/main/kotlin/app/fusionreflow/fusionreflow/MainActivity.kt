package app.fusionreflow.fusionreflow

import android.Manifest
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * UI-хост поверх общего [FlutterEngine] из [FusionReflowApplication].
 * Обрабатывает Activity-зависимые контракты: выбор файла (SAF), запрос
 * разрешения на уведомления и открытие книги по тапу на уведомление.
 */
class MainActivity : FlutterFragmentActivity() {
    private var pendingPick: MethodChannel.Result? = null

    private val app: FusionReflowApplication
        get() = application as FusionReflowApplication

    // У FB2 на Android часто нет MIME-типа, поэтому выбор открыт для любых файлов.
    private val openDocument =
        registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
            val result = pendingPick ?: return@registerForActivityResult
            pendingPick = null
            if (uri == null) {
                result.success(null) // человек закрыл выбор
                return@registerForActivityResult
            }
            try {
                result.success(describe(uri))
            } catch (e: Exception) {
                result.error(DocumentChannel.ERROR_PICK_FAILED, e.message, null)
            }
        }

    private val requestNotificationPermission =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
            app.onNotificationPermissionResult(granted)
        }

    override fun getCachedEngineId(): String {
        app.ensureEngine()
        return FusionReflowApplication.ENGINE_ID
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine = app.ensureEngine()

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        app.ensureEngine()
        super.onCreate(savedInstanceState)
        app.activeActivity = this
        consumeOpenBookIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        consumeOpenBookIntent(intent)
    }

    override fun onStart() {
        super.onStart()
        app.isUiVisible = true
    }

    override fun onStop() {
        app.isUiVisible = false
        super.onStop()
    }

    override fun onDestroy() {
        pendingPick?.error(DocumentChannel.ERROR_PICK_FAILED, "Activity destroyed", null)
        pendingPick = null
        app.onActivityDestroyed(this, isFinishing, isChangingConfigurations)
        super.onDestroy()
    }

    fun pick(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error(DocumentChannel.ERROR_BUSY, "A file picker is already open", null)
            return
        }
        pendingPick = result
        try {
            openDocument.launch(arrayOf("*/*"))
        } catch (e: Exception) {
            // Нет приложения для выбора файла: иначе все следующие pick отвечали бы busy.
            pendingPick = null
            result.error(DocumentChannel.ERROR_PICK_FAILED, e.message, null)
        }
    }

    fun launchNotificationPermissionRequest() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            requestNotificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
        } else {
            app.onNotificationPermissionResult(true)
        }
    }

    private fun consumeOpenBookIntent(intent: Intent?) {
        val bookId = intent?.getStringExtra(BookProcessingService.EXTRA_OPEN_BOOK_ID) ?: return
        intent.removeExtra(BookProcessingService.EXTRA_OPEN_BOOK_ID)
        app.handleOpenBookIntent(bookId)
    }

    private fun describe(uri: Uri): Map<String, Any?> {
        var name: String? = null
        var size: Long? = null
        contentResolver.query(uri, null, null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (nameIndex >= 0) name = cursor.getString(nameIndex)
                if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) size = cursor.getLong(sizeIndex)
            }
        }
        return mapOf(
            DocumentChannel.KEY_URI to uri.toString(),
            DocumentChannel.KEY_NAME to (name ?: uri.lastPathSegment ?: ""),
            DocumentChannel.KEY_SIZE to size,
        )
    }
}
