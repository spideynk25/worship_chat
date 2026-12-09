package com.shoutsocial.share_handler

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.provider.OpenableColumns
import android.util.Log
import android.webkit.MimeTypeMap

import androidx.annotation.NonNull
import androidx.core.app.Person
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat

import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.net.URLConnection

private const val kEventsChannel = "com.shoutsocial.share_handler/sharedMediaStream"

/** ShareHandlerPlugin */
class ShareHandlerPlugin : FlutterPlugin, Messages.ShareHandlerApi, EventChannel.StreamHandler, ActivityAware,
  PluginRegistry.NewIntentListener {
  private var initialMedia: Messages.SharedMedia? = null
  private var eventChannel: EventChannel? = null
  private var eventSink: EventChannel.EventSink? = null

  private var binding: ActivityPluginBinding? = null
  private lateinit var applicationContext: Context

  override fun onAttachedToEngine(@NonNull flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
    applicationContext = flutterPluginBinding.applicationContext

    val messenger = flutterPluginBinding.binaryMessenger
    Messages.ShareHandlerApi.setup(messenger, this)

    eventChannel = EventChannel(messenger, kEventsChannel)
    eventChannel?.setStreamHandler(this)
  }

  override fun onDetachedFromEngine(@NonNull binding: FlutterPlugin.FlutterPluginBinding) {
    Messages.ShareHandlerApi.setup(binding.binaryMessenger, null)
  }

//  override fun getInitialSharedMedia(result: Result<SharedMedia>?) {
//    result?.let { _result -> {
//      initialMedia?.let { _media -> _result.success(_media) }
//    } }
//  }

//  override fun recordSentMessage(media: SharedMedia) {
//    val packageName = applicationContext.packageName
//    val shortcutTarget = "$packageName.dynamic_share_target"
//    val shortcutBuilder = ShortcutInfoCompat.Builder(applicationContext, media.conversationIdentifier ?: "").setShortLabel(media.speakableGroupName ?: "Unknown")
//      .setIsConversation()
//      .setCategories(setOf(shortcutTarget))
//      .setIntent(Intent(Intent.ACTION_DEFAULT))
//      .setLongLived(true)
//
//    val personBuilder = Person.Builder()
//      .setKey(media.conversationIdentifier)
//      .setName(media.speakableGroupName)
//
//    media.imageFilePath?.let {
//      val bitmap = BitmapFactory.decodeFile(it)
//      val icon = IconCompat.createWithAdaptiveBitmap(bitmap)
//      shortcutBuilder.setIcon(icon)
//      personBuilder.setIcon(icon)
//    }
//
//    val person = personBuilder.build()
//    shortcutBuilder.setPerson(person)
//
//    val shortcut = shortcutBuilder.build()
//
//    ShortcutManagerCompat.addDynamicShortcuts(applicationContext, listOf(shortcut))
//  }

  override fun getInitialSharedMedia(result: Messages.Result<Messages.SharedMedia>?) {
    result?.success(initialMedia)
  }

  override fun recordSentMessage(media: Messages.SharedMedia) {
    val packageName = applicationContext.packageName
    val intent = Intent(applicationContext, Class.forName("$packageName.MainActivity")).apply {
      action = Intent.ACTION_SEND
      putExtra("conversationIdentifier", media.conversationIdentifier)
    }
    val shortcutTarget = "$packageName.dynamic_share_target"
    val shortcutBuilder = ShortcutInfoCompat.Builder(applicationContext, media.conversationIdentifier ?: "")
      .setShortLabel(media.speakableGroupName ?: "Unknown")
      .setIsConversation()
      .setCategories(setOf(shortcutTarget))
      .setIntent(intent)
      .setLongLived(true)

    val personBuilder = Person.Builder()
      .setKey(media.conversationIdentifier)
      .setName(media.speakableGroupName)

    media.imageFilePath?.let {
      val bitmap = BitmapFactory.decodeFile(it)
      val icon = IconCompat.createWithAdaptiveBitmap(bitmap)
      shortcutBuilder.setIcon(icon)
      personBuilder.setIcon(icon)
    }

    val person = personBuilder.build()
    shortcutBuilder.setPerson(person)

    val shortcut = shortcutBuilder.build()

    ShortcutManagerCompat.addDynamicShortcuts(applicationContext, listOf(shortcut))
  }

  override fun resetInitialSharedMedia() {
    initialMedia = null
  }

  override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
    eventSink = events
  }

  override fun onCancel(arguments: Any?) {
    eventSink = null
  }

  override fun onAttachedToActivity(binding: ActivityPluginBinding) {
    this.binding = binding
    binding.addOnNewIntentListener(this)
    val flags: Int = binding.activity.intent.flags
    if ((flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) {
      // The activity was launched from history
      Log.w("TAG", "Handle skip: The activity was launched from history")
    } else {
      handleIntent(binding.activity.intent, true)
    }
  }

  override fun onDetachedFromActivityForConfigChanges() {
    binding?.removeOnNewIntentListener(this)
  }

  override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
    this.binding = binding
    binding.addOnNewIntentListener(this)
  }

  override fun onDetachedFromActivity() {
    binding?.removeOnNewIntentListener(this)
  }

  override fun onNewIntent(intent: Intent): Boolean {
    handleIntent(intent, false)
    return false
  }

  private fun handleIntent(intent: Intent, initial: Boolean) {
    val attachments: List<Messages.SharedAttachment>? = try {
      attachmentsFromIntent(intent)
    } catch (e: Exception) {
      Log.e("TAG", "Error parsing attachments", e)
      null
    }

    val text: String? = when (intent.action) {
      Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE -> intent.getStringExtra(Intent.EXTRA_TEXT)
      else -> null
    }

    val conversationIdentifier = intent.getStringExtra("android.intent.extra.shortcut.ID")
      ?: intent.getStringExtra("conversationIdentifier")

    if (attachments != null || text != null || conversationIdentifier != null) {
      val mediaBuilder = Messages.SharedMedia.Builder()
      attachments?.let { mediaBuilder.setAttachments(it) }
      text?.let { mediaBuilder.setContent(it) }
      conversationIdentifier?.let { mediaBuilder.setConversationIdentifier(it) }
      val media = mediaBuilder.build()

      if (initial) {
        synchronized(this) {
          initialMedia = media
        }
      }

      if (eventSink != null) {
        eventSink?.success(media.toMap())
      } else {
        Log.w("TAG", "EventSink is not available")
      }
    }
  }

  @Suppress("DEPRECATION")
  private fun attachmentsFromIntent(intent: Intent?): List<Messages.SharedAttachment>? {
    if (intent == null) return null
    return when (intent.action) {
      Intent.ACTION_SEND -> {
        val uris = mutableListOf<Uri>()
        intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)?.let { uris.add(it) }
        if (uris.isEmpty()) {
          val clip = intent.clipData
          if (clip != null && clip.itemCount > 0) {
            for (i in 0 until clip.itemCount) {
              clip.getItemAt(i)?.uri?.let { uris.add(it) }
            }
          }
        }
        if (uris.isEmpty()) return null
        uris.mapNotNull { attachmentForUri(it) }
      }

      Intent.ACTION_SEND_MULTIPLE -> {
        val uris = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.toMutableList()
          ?: mutableListOf()
        if (uris.isEmpty()) {
          val clip = intent.clipData
          if (clip != null) {
            for (i in 0 until clip.itemCount) {
              clip.getItemAt(i)?.uri?.let { uris.add(it) }
            }
          }
        }
        if (uris.isEmpty()) return null
        uris.mapNotNull { uri -> attachmentForUri(uri) }
      }

      else -> null
    }
  }

  private fun attachmentForUri(uri: Uri): Messages.SharedAttachment? {
    val contentResolver = applicationContext.contentResolver

    // Obtain the MIME type of the URI
    val mimeType = contentResolver.getType(uri)
    val type = resolveAttachmentType(mimeType, uri.toString())

    // 1. Direct file:// URI if readable and non-empty
    if ("file".equals(uri.scheme, ignoreCase = true)) {
      val directPath = uri.path
      if (!directPath.isNullOrBlank()) {
        val directFile = File(directPath)
        if (directFile.exists() && directFile.isFile && directFile.canRead() && directFile.length() > 0 && directFile.extension.isNotEmpty()) {
          return Messages.SharedAttachment.Builder()
            .setPath(directFile.absolutePath)
            .setType(resolveAttachmentType(mimeType, directFile.name))
            .build()
        }
      }
    }

    // 2. Try FileDirectory resolution when the returned file is actually readable and non-empty
    val resolvedPath = try {
      FileDirectory.getAbsolutePath(applicationContext, uri)
    } catch (e: Exception) {
      Log.w("ShareHandlerPlugin", "FileDirectory fallback for $uri: ${e.message}")
      null
    }

    if (!resolvedPath.isNullOrBlank()) {
      val resolvedFile = File(resolvedPath)
      if (resolvedFile.exists() && resolvedFile.isFile && resolvedFile.canRead() && resolvedFile.length() > 0 && resolvedFile.extension.isNotEmpty()) {
        return Messages.SharedAttachment.Builder()
          .setPath(resolvedFile.absolutePath)
          .setType(resolveAttachmentType(mimeType, resolvedFile.name))
          .build()
      }
    }

    // 3. Copy safely from contentResolver into an isolated, collision-safe cache directory
    val fileName = getFileNameFromUri(contentResolver, uri, mimeType) ?: return null
    val sharedDir = File(applicationContext.cacheDir, "shared_media").apply {
      if (!exists()) mkdirs()
    }
    val safeName = sanitizeFileName(fileName)
    val uniqueFile = File(sharedDir, "${System.nanoTime()}_$safeName")

    val copied = copyFile(contentResolver, uri, uniqueFile)
    if (!copied || !uniqueFile.exists() || uniqueFile.length() <= 0L) {
      uniqueFile.delete()
      return null
    }

    return Messages.SharedAttachment.Builder()
      .setPath(uniqueFile.absolutePath)
      .setType(resolveAttachmentType(mimeType, uniqueFile.name))
      .build()
  }

  private fun sanitizeFileName(raw: String): String {
    val base = File(raw).name.replace(Regex("[^A-Za-z0-9._-]"), "_")
    return if (base.isBlank() || base == "." || base == "..") {
      "shared_${System.nanoTime()}"
    } else {
      base
    }
  }

  // Function to get the file name from the URI
  private fun getFileNameFromUri(contentResolver: ContentResolver, uri: Uri, mimeType: String?): String? {
    var fileName: String? = null
    try {
      contentResolver.query(uri, null, null, null, null)?.use { c ->
        if (c.moveToFirst()) {
          val nameIndex = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
          if (nameIndex != -1) {
            fileName = c.getString(nameIndex)
          }
        }
      }
    } catch (e: Exception) {
      Log.w("ShareHandlerPlugin", "DISPLAY_NAME query failed for $uri: ${e.message}")
    }

    var resolved = fileName?.trim()?.takeIf { it.isNotEmpty() }
    if (resolved == null) {
      val prefix = when {
        mimeType?.startsWith("image") == true -> "IMG"
        mimeType?.startsWith("video") == true -> "VID"
        else -> "file"
      }
      resolved = "${prefix}_${System.currentTimeMillis()}"
    }

    val safeBase = File(resolved).name
    if (File(safeBase).extension.isEmpty()) {
      val ext = resolveExtensionFromMime(mimeType)
      if (!ext.isNullOrBlank()) {
        return "$safeBase.$ext"
      }
    }
    return safeBase
  }

  private fun resolveExtensionFromMime(mimeType: String?): String? {
    val lower = mimeType?.lowercase()?.trim() ?: return null
    return when {
      lower.contains("jpeg") || lower.contains("jpg") -> "jpg"
      lower.contains("png") -> "png"
      lower.contains("webp") -> "webp"
      lower.contains("gif") -> "gif"
      lower.contains("heic") -> "heic"
      lower.contains("heif") -> "heif"
      lower.contains("bmp") -> "bmp"
      lower.contains("tiff") || lower.contains("tif") -> "tiff"
      lower.contains("avif") -> "avif"
      else -> MimeTypeMap.getSingleton().getExtensionFromMimeType(lower)
    }
  }

  // Function to copy the file content from the URI to the destination file
  private fun copyFile(contentResolver: ContentResolver, uri: Uri, destinationFile: File): Boolean {
    return try {
      val inputStream = contentResolver.openInputStream(uri) ?: return false
      inputStream.use { input ->
        FileOutputStream(destinationFile).use { output ->
          val buffer = ByteArray(16 * 1024)
          var bytesRead: Int
          while (input.read(buffer).also { bytesRead = it } != -1) {
            output.write(buffer, 0, bytesRead)
          }
          output.flush()
        }
      }
      destinationFile.exists() && destinationFile.length() > 0L
    } catch (e: Exception) {
      e.printStackTrace()
      destinationFile.delete()
      false
    }
  }

  private fun resolveAttachmentType(mimeType: String?, fileName: String): Messages.SharedAttachmentType {
    val mimeLower = mimeType?.lowercase()
    if (mimeLower != null) {
      when {
        mimeLower.startsWith("image") -> return Messages.SharedAttachmentType.image
        mimeLower.startsWith("video") -> return Messages.SharedAttachmentType.video
        mimeLower.startsWith("audio") -> return Messages.SharedAttachmentType.audio
      }
    }
    val lower = fileName.lowercase()
    return when {
      lower.endsWith(".jpg") || lower.endsWith(".jpeg") || lower.endsWith(".png") ||
        lower.endsWith(".webp") || lower.endsWith(".gif") || lower.endsWith(".heic") ||
        lower.endsWith(".heif") || lower.endsWith(".bmp") || lower.endsWith(".tif") ||
        lower.endsWith(".tiff") || lower.endsWith(".avif") -> Messages.SharedAttachmentType.image
      lower.endsWith(".mp4") || lower.endsWith(".mov") || lower.endsWith(".mkv") ||
        lower.endsWith(".avi") || lower.endsWith(".webm") || lower.endsWith(".3gp") ->
        Messages.SharedAttachmentType.video
      else -> Messages.SharedAttachmentType.file
    }
  }

  // Function to determine the attachment type using the MIME type
  private fun getAttachmentType(mimeType: String?): Messages.SharedAttachmentType {
    return when {
      mimeType?.startsWith("image") == true -> Messages.SharedAttachmentType.image
      mimeType?.startsWith("video") == true -> Messages.SharedAttachmentType.video
      mimeType?.startsWith("audio") == true -> Messages.SharedAttachmentType.audio
      else -> Messages.SharedAttachmentType.file
    }
  }
}
