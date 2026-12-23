package com.shadow.worshipchat

import android.accounts.AccountManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.WallpaperManager
import android.appwidget.AppWidgetManager
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Context
import android.content.res.Resources
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.view.WindowManager
import android.telephony.TelephonyManager
import android.Manifest
import android.content.pm.PackageManager
import androidx.core.app.ActivityCompat
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// ✅ Missing imports
import android.net.Uri
import android.content.ContentResolver
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.media.ExifInterface
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintManager
import android.print.pdf.PrintedPdfDocument
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val CHANNEL = "my.app/accounts"
    private var deviceChannel: MethodChannel? = null
    private var widgetEventsChannel: MethodChannel? = null
    private var pendingUpdateLaunch = false
    private var pendingWidgetLaunch: Map<String, Any?>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Consume and clear worshipchat://widget/... URI data BEFORE
        // super.onCreate so FlutterActivity does not treat it as an initial
        // deep-link route ("This page doesn't exist").
        captureUpdateIntent(intent)
        captureWidgetIntent(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        // Consume and clear worshipchat://widget/... URI data BEFORE
        // super.onNewIntent so Flutter's deep-link handler does not push it
        // onto Navigator as an unknown route.
        val hasUpdateIntent = captureUpdateIntent(intent)
        val widgetPayload = captureWidgetIntent(intent)
        super.onNewIntent(intent)
        setIntent(intent)
        if (hasUpdateIntent) {
            deviceChannel?.invokeMethod("onUpdateNotificationTapped", null)
        }
        if (widgetPayload != null) {
            // Keep pendingWidgetLaunch buffered until Dart acknowledges via
            // consumePendingWidgetLaunch (deduplicated by launchNonce) so taps
            // during splash/cold resume are never lost if the channel isn't ready.
            pendingWidgetLaunch = widgetPayload
            widgetEventsChannel?.invokeMethod("onPhotoWidgetTapped", widgetPayload)
        }
    }

    private fun captureUpdateIntent(incoming: Intent?): Boolean {
        if (incoming?.getBooleanExtra(UpdateCheckJobService.EXTRA_LAUNCH_APP_UPDATE, false) == true) {
            incoming.removeExtra(UpdateCheckJobService.EXTRA_LAUNCH_APP_UPDATE)
            pendingUpdateLaunch = true
            return true
        }
        return false
    }

    private fun captureWidgetIntent(incoming: Intent?): Map<String, Any?>? {
        if (incoming == null) return null
        val uri = incoming.data
        val widgetUri = if (uri != null && uri.scheme == "worshipchat" && uri.host == "widget") uri else null
        val uriSlotId = widgetUri?.pathSegments?.getOrNull(1)?.trim().orEmpty()

        val groupId = (incoming.getStringExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_GROUP_ID)
            ?.trim()?.ifEmpty { null }
            ?: widgetUri?.getQueryParameter("groupId")?.trim()).orEmpty()
        val groupName = (incoming.getStringExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_GROUP_NAME)
            ?.trim()?.ifEmpty { null }
            ?: widgetUri?.getQueryParameter("groupName")?.trim()).orEmpty()
        val photoId = (incoming.getStringExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_PHOTO_ID)
            ?.trim()?.ifEmpty { null }
            ?: widgetUri?.getQueryParameter("photoId")?.trim()).orEmpty()
        val title = (incoming.getStringExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_TITLE)
            ?.trim()?.ifEmpty { null }
            ?: widgetUri?.getQueryParameter("title")?.trim()).orEmpty()
        val slotId = incoming.getStringExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_SLOT_ID)
            ?.trim()?.ifEmpty { uriSlotId } ?: uriSlotId
        val mediaType = (incoming.getStringExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_MEDIA_TYPE)
            ?.trim()?.ifEmpty { null }
            ?: widgetUri?.getQueryParameter("mediaType")?.trim()).orEmpty()
        val openSettingsExtra = incoming.hasExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_OPEN_SETTINGS)
        val openSettings = if (openSettingsExtra) {
            incoming.getBooleanExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_OPEN_SETTINGS, false)
        } else {
            widgetUri?.getQueryParameter("settings") == "1"
        }
        val openBirthdaysExtra = incoming.hasExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_OPEN_BIRTHDAYS)
        val openBirthdays = if (openBirthdaysExtra) {
            incoming.getBooleanExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_OPEN_BIRTHDAYS, false)
        } else {
            widgetUri?.getQueryParameter("birthdays") == "1"
        }

        if (groupId.isEmpty() && photoId.isEmpty() && slotId.isEmpty() && !openSettings && !openBirthdays && widgetUri == null) {
            return null
        }

        val resolvedOpenSettings = openSettings || (groupId.isEmpty() && photoId.isEmpty() && !openBirthdays)

        incoming.removeExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_GROUP_ID)
        incoming.removeExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_GROUP_NAME)
        incoming.removeExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_PHOTO_ID)
        incoming.removeExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_TITLE)
        incoming.removeExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_SLOT_ID)
        incoming.removeExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_MEDIA_TYPE)
        incoming.removeExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_OPEN_SETTINGS)
        incoming.removeExtra(WorshipPhotoWidgetProvider.EXTRA_WIDGET_OPEN_BIRTHDAYS)
        if (widgetUri != null) {
            incoming.data = null
        }

        val payload = mapOf<String, Any?>(
            "launchNonce" to System.nanoTime().toString(),
            "action" to when {
                resolvedOpenSettings -> "open_settings"
                openBirthdays -> "open_birthdays"
                else -> "open_gallery"
            },
            "groupId" to groupId,
            "groupName" to groupName,
            "photoId" to photoId,
            "title" to title,
            "slotId" to slotId,
            "mediaType" to mediaType.ifEmpty { "image" },
            "openSettings" to resolvedOpenSettings,
            "openBirthdays" to openBirthdays
        )
        pendingWidgetLaunch = payload
        return payload
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        widgetEventsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "worship_chat/home_widget_events"
        )
        WorshipPhotoWidgetProvider.onWidgetsChangedListener = {
            runOnUiThread {
                widgetEventsChannel?.invokeMethod("onWidgetsChanged", null)
            }
        }
        deviceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "worship_chat/device")
        deviceChannel?.setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTablet" -> result.success(isTabletDevice())
                    "acquireWakeLock" -> {
                        acquireWakeLock()
                        result.success(true)
                    }
                    "releaseWakeLock" -> {
                        releaseWakeLock()
                        result.success(true)
                    }
                    "disableNotifications" -> {
                        if (isTabletDevice()) {
                            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                            manager.cancelAll()
                            result.success(true)
                        } else {
                            result.success(false)
                        }
                    }
                    "openGoogleLens" -> {
                        val path = call.argument<String>("path")
                        val url = call.argument<String>("url")
                        val opened = openGoogleLens(path, url)
                        result.success(opened)
                    }
                    "setWallpaper" -> {
                        val path = call.argument<String>("path")
                        val target = call.argument<String>("target") ?: "both"
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Image path is required.", null)
                        } else {
                            applyWallpaper(path, target, result)
                        }
                    }
                    "copyImageToClipboard" -> {
                        val path = call.argument<String>("path")
                        result.success(copyImageFileToClipboard(path))
                    }
                    "printImage" -> {
                        val path = call.argument<String>("path")
                        val title = call.argument<String>("title") ?: "Worship Chat Photo"
                        printImageFile(path, title, result)
                    }
                    "updatePhotoWidget" -> {
                        try {
                            @Suppress("UNCHECKED_CAST")
                            val rawSlots = call.argument<List<Map<String, Any?>>>("slots")
                            val selectedSlotId = call.argument<String>("selectedSlotId") ?: WorshipPhotoWidgetProvider.DEFAULT_SLOT_ID
                            if (!rawSlots.isNullOrEmpty()) {
                                WorshipPhotoWidgetProvider.saveMultiConfig(
                                    applicationContext,
                                    rawSlots,
                                    selectedSlotId
                                )
                            } else {
                                @Suppress("UNCHECKED_CAST")
                                val photos = call.argument<List<Map<String, Any?>>>("photos") ?: emptyList()
                                val currentIndex = call.argument<Int>("currentIndex") ?: 0
                                val showTitle = call.argument<Boolean>("showTitle") ?: true
                                val intervalMinutes = call.argument<Int>("intervalMinutes") ?: 60
                                val sourceLabel = call.argument<String>("sourceLabel") ?: ""
                                val shuffleOrder = call.argument<Boolean>("shuffleOrder") ?: false
                                WorshipPhotoWidgetProvider.saveConfig(
                                    applicationContext,
                                    photos,
                                    currentIndex,
                                    showTitle,
                                    intervalMinutes,
                                    sourceLabel,
                                    shuffleOrder
                                )
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("WIDGET_UPDATE_ERROR", e.message, null)
                        }
                    }
                    "nextPhotoWidget" -> {
                        try {
                            val slotId = call.argument<String>("slotId")
                            val nextIndex = WorshipPhotoWidgetProvider.advanceAndRedraw(applicationContext, slotId = slotId)
                            result.success(nextIndex)
                        } catch (e: Exception) {
                            result.error("WIDGET_NEXT_ERROR", e.message, null)
                        }
                    }
                    "prevPhotoWidget" -> {
                        try {
                            val slotId = call.argument<String>("slotId")
                            val prevIndex = WorshipPhotoWidgetProvider.previousAndRedraw(applicationContext, slotId = slotId)
                            result.success(prevIndex)
                        } catch (e: Exception) {
                            result.error("WIDGET_PREV_ERROR", e.message, null)
                        }
                    }
                    "shufflePhotoWidget" -> {
                        try {
                            val slotId = call.argument<String>("slotId")
                            val shuffledIndex = WorshipPhotoWidgetProvider.shuffleAndRedraw(applicationContext, slotId = slotId)
                            result.success(shuffledIndex)
                        } catch (e: Exception) {
                            result.error("WIDGET_SHUFFLE_ERROR", e.message, null)
                        }
                    }
                    "getPhotoWidgetInfo" -> {
                        val canPin = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            AppWidgetManager.getInstance(applicationContext).isRequestPinAppWidgetSupported
                        } else {
                            false
                        }
                        val snapshot = WorshipPhotoWidgetProvider.getStatusSnapshot(applicationContext).toMutableMap()
                        val bdaySnapshot = WorshipBirthdayWidgetProvider.getStatusSnapshot(applicationContext)
                        snapshot["canPin"] = canPin
                        snapshot["videoCanPin"] = canPin
                        snapshot["birthdayInstalledCount"] = WorshipBirthdayWidgetProvider.getInstalledCount(applicationContext)
                        snapshot["birthdayBindings"] = bdaySnapshot["birthdayBindings"] ?: emptyMap<String, String>()
                        snapshot["birthdayCanPin"] = canPin
                        snapshot["desktopSupported"] = false
                        snapshot["desktopVisible"] = false
                        snapshot["desktopAlwaysOnTop"] = true
                        result.success(snapshot)
                    }
                    "bindAndroidWidgetSlot" -> {
                        val appWidgetId = call.argument<Int>("appWidgetId") ?: AppWidgetManager.INVALID_APPWIDGET_ID
                        val slotId = call.argument<String>("slotId")?.trim().orEmpty()
                        val isBirthday = call.argument<Boolean>("isBirthday") ?: false
                        val isVideo = call.argument<Boolean>("isVideo") ?: false
                        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID || slotId.isEmpty()) {
                            result.success(false)
                        } else {
                            when {
                                isBirthday -> WorshipBirthdayWidgetProvider.bindAppWidgetToSlot(applicationContext, appWidgetId, slotId)
                                isVideo -> WorshipVideoWidgetProvider.bindAppWidgetToSlot(applicationContext, appWidgetId, slotId)
                                else -> WorshipPhotoWidgetProvider.bindAppWidgetToSlot(applicationContext, appWidgetId, slotId)
                            }
                            result.success(true)
                        }
                    }
                    "extractVideoThumbnail" -> {
                        val videoPath = call.argument<String>("videoPath") ?: ""
                        val outputPath = call.argument<String>("outputPath") ?: ""
                        if (videoPath.isBlank() || outputPath.isBlank()) {
                            result.success(null)
                        } else {
                            Thread {
                                val thumb = WorshipPhotoWidgetProvider.extractVideoFrameToFile(videoPath, outputPath)
                                runOnUiThread { result.success(thumb) }
                            }.start()
                        }
                    }
                    "setDesktopWidgetOptions" -> result.success(false)
                    "hasPendingWidgetLaunch" -> result.success(pendingWidgetLaunch != null)
                    "consumePendingWidgetLaunch" -> {
                        val payload = pendingWidgetLaunch
                        pendingWidgetLaunch = null
                        result.success(payload)
                    }
                    "requestPinBirthdayWidget" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val mgr = AppWidgetManager.getInstance(applicationContext)
                            if (mgr.isRequestPinAppWidgetSupported) {
                                val slotId = call.argument<String>("slotId")?.trim().orEmpty()
                                val provider = ComponentName(applicationContext, WorshipBirthdayWidgetProvider::class.java)
                                val callbackIntent = Intent(applicationContext, WorshipBirthdayWidgetProvider::class.java).apply {
                                    action = WorshipBirthdayWidgetProvider.ACTION_BDAY_PINNED
                                    putExtra(WorshipPhotoWidgetProvider.EXTRA_PIN_SLOT_ID, slotId)
                                }
                                val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
                                } else {
                                    PendingIntent.FLAG_UPDATE_CURRENT
                                }
                                val successCallback = PendingIntent.getBroadcast(
                                    applicationContext,
                                    91_000 + (slotId.hashCode() and 0x7FFF),
                                    callbackIntent,
                                    flags
                                )
                                val ok = mgr.requestPinAppWidget(provider, null, successCallback)
                                result.success(ok)
                            } else {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }
                    "requestPinVideoWidget" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val mgr = AppWidgetManager.getInstance(applicationContext)
                            if (mgr.isRequestPinAppWidgetSupported) {
                                val slotId = call.argument<String>("slotId")?.trim().orEmpty()
                                val provider = ComponentName(applicationContext, WorshipVideoWidgetProvider::class.java)
                                val callbackIntent = Intent(applicationContext, WorshipVideoWidgetProvider::class.java).apply {
                                    action = WorshipPhotoWidgetProvider.ACTION_VIDEO_PINNED
                                    putExtra(WorshipPhotoWidgetProvider.EXTRA_PIN_SLOT_ID, slotId)
                                }
                                val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
                                } else {
                                    PendingIntent.FLAG_UPDATE_CURRENT
                                }
                                val successCallback = PendingIntent.getBroadcast(
                                    applicationContext,
                                    92_000 + (slotId.hashCode() and 0x7FFF),
                                    callbackIntent,
                                    flags
                                )
                                val ok = mgr.requestPinAppWidget(provider, null, successCallback)
                                result.success(ok)
                            } else {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }
                    "requestPinPhotoWidget" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val mgr = AppWidgetManager.getInstance(applicationContext)
                            if (mgr.isRequestPinAppWidgetSupported) {
                                val slotId = call.argument<String>("slotId")?.trim().orEmpty()
                                    .ifEmpty { WorshipPhotoWidgetProvider.DEFAULT_SLOT_ID }
                                val provider = ComponentName(applicationContext, WorshipPhotoWidgetProvider::class.java)
                                val callbackIntent = Intent(applicationContext, WorshipPhotoWidgetProvider::class.java).apply {
                                    action = WorshipPhotoWidgetProvider.ACTION_WIDGET_PINNED
                                    putExtra(WorshipPhotoWidgetProvider.EXTRA_PIN_SLOT_ID, slotId)
                                }
                                val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
                                } else {
                                    PendingIntent.FLAG_UPDATE_CURRENT
                                }
                                val successCallback = PendingIntent.getBroadcast(
                                    applicationContext,
                                    90_000 + (slotId.hashCode() and 0x7FFF),
                                    callbackIntent,
                                    flags
                                )
                                val ok = mgr.requestPinAppWidget(provider, null, successCallback)
                                result.success(ok)
                            } else {
                                result.success(false)
                            }
                        } else {
                            result.success(false)
                        }
                    }
                    "scheduleUpdateCheckJob" -> {
                        UpdateCheckJobService.schedule(applicationContext)
                        result.success(true)
                    }
                    "consumePendingUpdateLaunch" -> {
                        val pending = pendingUpdateLaunch
                        pendingUpdateLaunch = false
                        result.success(pending)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {

                    "getAllAccounts" -> {
                        try {
                            val am = getSystemService(Context.ACCOUNT_SERVICE) as AccountManager
                            val accounts = am.accounts
                            val accountList = accounts.map { "${it.name} (${it.type})" }
                            result.success(accountList)
                        } catch (e: Exception) {
                            result.error("ERROR", e.message, null)
                        }
                    }

                    "getDevicePhoneNumber" -> {
                        try {
                            val telephonyManager =
                                getSystemService(Context.TELEPHONY_SERVICE) as TelephonyManager
                            if (ActivityCompat.checkSelfPermission(
                                    this,
                                    Manifest.permission.READ_PHONE_NUMBERS
                                ) == PackageManager.PERMISSION_GRANTED ||
                                ActivityCompat.checkSelfPermission(
                                    this,
                                    Manifest.permission.READ_PHONE_STATE
                                ) == PackageManager.PERMISSION_GRANTED
                            ) {
                                val phoneNumber = telephonyManager.line1Number
                                result.success(phoneNumber)
                            } else {
                                result.success(null)
                            }
                        } catch (e: Exception) {
                            result.error("ERROR", e.message, null)
                        }
                    }

                    "readContentUri" -> {
                        val uriString = call.argument<String>("uri")
                        val data = readContentUri(uriString)
                        if (data != null) {
                            result.success(data)
                        } else {
                            result.error("READ_ERROR", "Failed to read content URI", null)
                        }
                    }

                     "getFilePath" -> {
                        val uriString = call.argument<String>("uri")
                        val path = copyContentUriToFile(uriString)
                        if (path != null) {
                            result.success(path)
                        } else {
                            result.error("COPY_ERROR", "Failed to copy content URI to file", null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private var wakeLock: PowerManager.WakeLock? = null

    private fun acquireWakeLock() {
        try {
            if (wakeLock == null) {
                val powerManager = getSystemService(Context.POWER_SERVICE) as PowerManager
                wakeLock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "WorshipChat:BackgroundTransfer")
                wakeLock?.setReferenceCounted(false)
            }
            if (wakeLock?.isHeld != true) {
                wakeLock?.acquire(15 * 60 * 1000L) // 15 mins safeguard
                android.util.Log.d("MainActivity", "WakeLock acquired for background task")
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Error acquiring WakeLock: ")
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
                android.util.Log.d("MainActivity", "WakeLock released")
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Error releasing WakeLock: ")
        }
    }

    private fun isTabletDevice(): Boolean {
        // Use the full display, so split-screen and window resizing cannot enable chat.
        val shortestSideDp = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val windowManager = getSystemService(Context.WINDOW_SERVICE) as WindowManager
            val bounds = windowManager.maximumWindowMetrics.bounds
            minOf(bounds.width(), bounds.height()) / resources.displayMetrics.density
        } else {
            val metrics = Resources.getSystem().displayMetrics
            minOf(metrics.widthPixels, metrics.heightPixels) / metrics.density
        }
        return shortestSideDp >= 600f
    }

     private fun readContentUri(uriString: String?): ByteArray? {
        if (uriString == null) return null
        
        return try {
            val uri = Uri.parse(uriString)
            val inputStream = contentResolver.openInputStream(uri) ?: return null
            
            val buffer = ByteArrayOutputStream()
            val data = ByteArray(16384) // 16KB buffer
            var bytesRead: Int
            
            while (inputStream.read(data, 0, data.size).also { bytesRead = it } != -1) {
                buffer.write(data, 0, bytesRead)
            }
            
            inputStream.close()
            buffer.flush()
            
            val byteArray = buffer.toByteArray()
            android.util.Log.d("MainActivity", "Read ${byteArray.size} bytes from URI: $uriString")
            
            byteArray
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Error reading content URI: $e")
            e.printStackTrace()
            null
        }
    }

     private fun copyContentUriToFile(uriString: String?): String? {
        if (uriString.isNullOrBlank()) return null

        var tempFile: File? = null
        return try {
            val uri = Uri.parse(uriString)
            val inputStream = contentResolver.openInputStream(uri) ?: return null

            // Get file extension from MIME type or URI
            val extension = getFileExtension(uri)

            // Create unique temporary file
            val file = File(
                cacheDir,
                "kb_${System.nanoTime()}.$extension"
            )
            tempFile = file

            // Copy data to file cleanly and guarantee stream closure
            inputStream.use { input ->
                FileOutputStream(file).use { output ->
                    val buffer = ByteArray(16384)
                    var bytesRead: Int
                    while (input.read(buffer).also { bytesRead = it } != -1) {
                        output.write(buffer, 0, bytesRead)
                    }
                    output.flush()
                }
            }

            if (!file.exists() || file.length() <= 0L) {
                file.delete()
                return null
            }

            android.util.Log.d("MainActivity", "Copied to file: ${file.absolutePath}")
            file.absolutePath
        } catch (e: Exception) {
            tempFile?.delete()
            android.util.Log.e("MainActivity", "Error copying content URI: $e")
            null
        }
    }

    /**
     * Get file extension from URI or MIME type
     */
    private fun getFileExtension(uri: Uri): String {
        // Try to get from MIME type
        val mimeType = contentResolver.getType(uri)?.lowercase()
        if (!mimeType.isNullOrBlank()) {
            when {
                mimeType.contains("gif") -> return "gif"
                mimeType.contains("png") -> return "png"
                mimeType.contains("jpeg") || mimeType.contains("jpg") -> return "jpg"
                mimeType.contains("webp") -> return "webp"
                mimeType.contains("heic") -> return "heic"
                mimeType.contains("heif") -> return "heif"
                mimeType.contains("bmp") -> return "bmp"
                mimeType.contains("tiff") || mimeType.contains("tif") -> return "tiff"
                mimeType.contains("avif") -> return "avif"
            }
            val mapped = android.webkit.MimeTypeMap.getSingleton().getExtensionFromMimeType(mimeType)
            if (!mapped.isNullOrBlank()) {
                return mapped
            }
        }

        // Fallback to URI last path segment
        val path = uri.lastPathSegment ?: uri.path
        if (!path.isNullOrBlank()) {
            val cleanSegment = path.substringBefore('?').substringBefore('#')
            val lastDot = cleanSegment.lastIndexOf('.')
            if (lastDot in 0 until cleanSegment.length - 1) {
                val candidate = cleanSegment.substring(lastDot + 1).lowercase()
                if (candidate.matches(Regex("[a-z0-9]{2,5}"))) {
                    return candidate
                }
            }
        }

        return if (mimeType?.startsWith("image/") == true) "jpg" else "gif"
    }

    private fun openGoogleLens(filePath: String?, imageUrl: String?): Boolean {
        // 1. If local file exists, try native Android Intents
        if (!filePath.isNullOrBlank()) {
            try {
                val cleanPath = if (filePath.startsWith("file://")) filePath.removePrefix("file://") else filePath
                val file = File(cleanPath)
                if (file.exists() && file.isFile) {
                    val uri: Uri = FileProvider.getUriForFile(
                        this,
                        "${packageName}.fileprovider",
                        file
                    )

                    // Priority 1: Google Lens dedicated app
                    val lensIntent = Intent(Intent.ACTION_SEND).apply {
                        type = "image/*"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        setPackage("com.google.ar.lens")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    if (lensIntent.resolveActivity(packageManager) != null) {
                        startActivity(lensIntent)
                        return true
                    }

                    // Priority 2: Google QuickSearchBox (Google app with built-in Lens)
                    val googleIntent = Intent(Intent.ACTION_SEND).apply {
                        type = "image/*"
                        putExtra(Intent.EXTRA_STREAM, uri)
                        setPackage("com.google.android.googlequicksearchbox")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    if (googleIntent.resolveActivity(packageManager) != null) {
                        startActivity(googleIntent)
                        return true
                    }

                    // If no remote URL is present, launch standard chooser with ACTION_SEND
                    if (imageUrl.isNullOrBlank() || (!imageUrl.startsWith("http://") && !imageUrl.startsWith("https://"))) {
                        val shareIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "image/*"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        val chooser = Intent.createChooser(shareIntent, "Search with Google Lens")
                        chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(chooser)
                        return true
                    }
                }
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "Failed to launch native Google Lens: $e")
            }
        }

        // 2. If remote web URL is available, open Google Lens web URL
        if (!imageUrl.isNullOrBlank() && (imageUrl.startsWith("http://") || imageUrl.startsWith("https://"))) {
            try {
                val lensWebUrl = "https://lens.google.com/uploadbyurl?url=" + Uri.encode(imageUrl)
                val browserIntent = Intent(Intent.ACTION_VIEW, Uri.parse(lensWebUrl)).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(browserIntent)
                return true
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "Failed to open Lens web URL: $e")
            }
        }

        return false
    }

    private fun copyImageFileToClipboard(filePath: String?): Boolean {
        if (filePath.isNullOrBlank()) return false
        return try {
            val cleanPath = filePath.removePrefix("file://").trim()
            val sourceFile = File(cleanPath)
            if (!sourceFile.exists() || !sourceFile.isFile || sourceFile.length() <= 0L) {
                return false
            }

            var shareFile = sourceFile
            var uri: Uri? = try {
                FileProvider.getUriForFile(this, "${packageName}.fileprovider", shareFile)
            } catch (_: Exception) {
                null
            }

            if (uri == null) {
                val ext = sourceFile.extension.ifBlank { "jpg" }
                val cachedCopy = File(cacheDir, "clip_${System.currentTimeMillis()}.$ext")
                sourceFile.inputStream().use { input ->
                    cachedCopy.outputStream().use { output ->
                        input.copyTo(output)
                    }
                }
                shareFile = cachedCopy
                uri = FileProvider.getUriForFile(this, "${packageName}.fileprovider", shareFile)
            }

            val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
            val clip = ClipData.newUri(contentResolver, "Copied Image", uri)
            clipboard.setPrimaryClip(clip)
            true
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Failed to copy image to clipboard: $e")
            false
        }
    }

    private fun decodeBitmapForPrinting(file: File): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

        val maxDim = 4096
        var sampleSize = 1
        while ((bounds.outWidth / sampleSize) > maxDim ||
            (bounds.outHeight / sampleSize) > maxDim
        ) {
            sampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        val decoded = BitmapFactory.decodeFile(file.absolutePath, decodeOpts) ?: return null

        val orientation = try {
            ExifInterface(file.absolutePath).getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL
            )
        } catch (_: Exception) {
            ExifInterface.ORIENTATION_NORMAL
        }

        val matrix = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_ROTATE_90 -> matrix.postRotate(90f)
            ExifInterface.ORIENTATION_ROTATE_180 -> matrix.postRotate(180f)
            ExifInterface.ORIENTATION_ROTATE_270 -> matrix.postRotate(270f)
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> matrix.postScale(-1f, 1f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> matrix.postScale(1f, -1f)
            else -> return decoded
        }

        val rotated = Bitmap.createBitmap(
            decoded,
            0,
            0,
            decoded.width,
            decoded.height,
            matrix,
            true
        )
        if (rotated != decoded) {
            decoded.recycle()
        }
        return rotated
    }

    private fun printImageFile(
        filePath: String?,
        jobTitle: String,
        result: MethodChannel.Result
    ) {
        if (filePath.isNullOrBlank()) {
            result.success(false)
            return
        }
        val cleanPath = if (filePath.startsWith("file://")) {
            filePath.removePrefix("file://")
        } else {
            filePath
        }
        val file = File(cleanPath)
        if (!file.exists() || !file.isFile || file.length() == 0L) {
            result.success(false)
            return
        }

        Thread {
            val bitmap = try {
                decodeBitmapForPrinting(file)
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "Failed decoding image for print: $e")
                null
            }

            if (bitmap == null) {
                runOnUiThread { result.success(false) }
                return@Thread
            }

            runOnUiThread {
                try {
                    val printManager =
                        getSystemService(Context.PRINT_SERVICE) as PrintManager
                    val safeTitle = jobTitle.trim().ifEmpty { "Worship Chat Photo" }
                    val isLandscape = bitmap.width > bitmap.height
                    val attrs = PrintAttributes.Builder()
                        .setMediaSize(
                            if (isLandscape) {
                                PrintAttributes.MediaSize.UNKNOWN_LANDSCAPE
                            } else {
                                PrintAttributes.MediaSize.UNKNOWN_PORTRAIT
                            }
                        )
                        .setColorMode(PrintAttributes.COLOR_MODE_COLOR)
                        .build()

                    val adapter = object : PrintDocumentAdapter() {
                        private var printAttributes: PrintAttributes? = null

                        override fun onLayout(
                            oldAttributes: PrintAttributes?,
                            newAttributes: PrintAttributes,
                            cancellationSignal: CancellationSignal?,
                            callback: LayoutResultCallback,
                            extras: Bundle?
                        ) {
                            printAttributes = newAttributes
                            if (cancellationSignal?.isCanceled == true) {
                                callback.onLayoutCancelled()
                                return
                            }
                            val info = PrintDocumentInfo.Builder("$safeTitle.pdf")
                                .setContentType(PrintDocumentInfo.CONTENT_TYPE_PHOTO)
                                .setPageCount(1)
                                .build()
                            callback.onLayoutFinished(info, true)
                        }

                        override fun onWrite(
                            pages: Array<out PageRange>,
                            destination: ParcelFileDescriptor,
                            cancellationSignal: CancellationSignal?,
                            callback: WriteResultCallback
                        ) {
                            if (cancellationSignal?.isCanceled == true) {
                                callback.onWriteCancelled()
                                return
                            }
                            val effectiveAttrs = printAttributes ?: attrs
                            val pdfDocument = PrintedPdfDocument(this@MainActivity, effectiveAttrs)
                            try {
                                val page = pdfDocument.startPage(0)
                                if (cancellationSignal?.isCanceled == true) {
                                    pdfDocument.finishPage(page)
                                    callback.onWriteCancelled()
                                    return
                                }
                                val canvas: Canvas = page.canvas
                                val pageW = canvas.width.toFloat()
                                val pageH = canvas.height.toFloat()
                                val margin = 12f
                                val availW = (pageW - margin * 2f).coerceAtLeast(1f)
                                val availH = (pageH - margin * 2f).coerceAtLeast(1f)
                                val scale = minOf(
                                    availW / bitmap.width.toFloat(),
                                    availH / bitmap.height.toFloat()
                                )
                                val drawW = bitmap.width * scale
                                val drawH = bitmap.height * scale
                                val left = (pageW - drawW) / 2f
                                val top = (pageH - drawH) / 2f
                                val destRect = RectF(left, top, left + drawW, top + drawH)
                                val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
                                canvas.drawBitmap(bitmap, null, destRect, paint)
                                pdfDocument.finishPage(page)

                                FileOutputStream(destination.fileDescriptor).use { out ->
                                    pdfDocument.writeTo(out)
                                }
                                callback.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
                            } catch (e: Exception) {
                                android.util.Log.e("MainActivity", "Failed writing print PDF: $e")
                                callback.onWriteFailed(e.message)
                            } finally {
                                pdfDocument.close()
                            }
                        }

                        override fun onFinish() {
                            if (!bitmap.isRecycled) {
                                bitmap.recycle()
                            }
                        }
                    }

                    printManager.print(safeTitle, adapter, attrs)
                    result.success(true)
                } catch (e: Exception) {
                    if (!bitmap.isRecycled) {
                        bitmap.recycle()
                    }
                    android.util.Log.e("MainActivity", "Failed starting print job: $e")
                    result.success(false)
                }
            }
        }.start()
    }

    private fun applyWallpaper(
        filePath: String,
        target: String,
        result: MethodChannel.Result
    ) {
        val cleanPath = if (filePath.startsWith("file://")) {
            filePath.removePrefix("file://")
        } else {
            filePath
        }
        val file = File(cleanPath)
        if (!file.exists() || !file.isFile || file.length() == 0L) {
            result.error("FILE_NOT_FOUND", "Wallpaper image file not found.", null)
            return
        }

        Thread {
            try {
                val wm = WallpaperManager.getInstance(applicationContext)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    when (target) {
                        "lock" -> FileInputStream(file).use { stream ->
                            wm.setStream(stream, null, true, WallpaperManager.FLAG_LOCK)
                        }
                        "both" -> {
                            FileInputStream(file).use { stream ->
                                wm.setStream(stream, null, true, WallpaperManager.FLAG_SYSTEM)
                            }
                            FileInputStream(file).use { stream ->
                                wm.setStream(stream, null, true, WallpaperManager.FLAG_LOCK)
                            }
                        }
                        else -> FileInputStream(file).use { stream ->
                            wm.setStream(stream, null, true, WallpaperManager.FLAG_SYSTEM)
                        }
                    }
                } else {
                    FileInputStream(file).use { stream ->
                        wm.setStream(stream)
                    }
                }
                runOnUiThread { result.success(true) }
            } catch (e: Exception) {
                android.util.Log.e("MainActivity", "Failed to apply wallpaper: $e")
                runOnUiThread {
                    result.error(
                        "WALLPAPER_ERROR",
                        e.message ?: "Failed to set wallpaper",
                        null
                    )
                }
            }
        }.start()
    }

    override fun onDestroy() {
        WorshipPhotoWidgetProvider.onWidgetsChangedListener = null
        super.onDestroy()
    }
}
