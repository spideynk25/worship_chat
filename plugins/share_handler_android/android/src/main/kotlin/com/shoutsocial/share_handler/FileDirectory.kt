package com.shoutsocial.share_handler

import android.content.ContentUris
import android.content.Context
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.MediaStore
import java.io.File
import java.io.FileOutputStream
import java.util.*
import android.webkit.MimeTypeMap
import android.util.Log


object FileDirectory {

    /**
     * Get a file path from a Uri. This will get the the path for Storage Access
     * Framework Documents, as well as the _data field for the MediaStore and
     * other file-based ContentProviders.
     *
     * @param context The context.
     * @param uri The Uri to query.
     * @author paulburke
     */
    fun getAbsolutePath(context: Context, uri: Uri): String? {

        // DocumentProvider
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.KITKAT && DocumentsContract.isDocumentUri(context, uri)) {
            // ExternalStorageProvider
            if (isExternalStorageDocument(uri)) {
                return copyUriToUniqueCacheFile(context, uri)
            } else if (isDownloadsDocument(uri)) {
                return copyUriToUniqueCacheFile(context, uri)
            } else if (isMediaDocument(uri)) {
                val docId = DocumentsContract.getDocumentId(uri)
                val split = docId.split(":".toRegex()).dropLastWhile { it.isEmpty() }.toTypedArray()
                val type = split.getOrNull(0)

                val copied = copyUriToUniqueCacheFile(context, uri)
                if (copied != null) return copied

                var contentUri: Uri? = null
                when (type) {
                    "image" -> contentUri = MediaStore.Images.Media.EXTERNAL_CONTENT_URI
                    "video" -> contentUri = MediaStore.Video.Media.EXTERNAL_CONTENT_URI
                    "audio" -> contentUri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                }

                if (contentUri == null || split.size < 2) return null

                val selection = "_id=?"
                val selectionArgs = arrayOf(split[1])
                return getDataColumn(context, contentUri, selection, selectionArgs)
            }// MediaProvider
            // DownloadsProvider
        } else if ("content".equals(uri.scheme, ignoreCase = true)) {
            return copyUriToUniqueCacheFile(context, uri)
                ?: getDataColumn(context, uri, null, null)
        }

        return uri.path
    }

    private fun copyUriToUniqueCacheFile(context: Context, uri: Uri): String? {
        return try {
            val contentResolver = context.contentResolver
            val mimeType = contentResolver.getType(uri)
            var fileName: String? = null
            contentResolver.query(uri, arrayOf("_display_name"), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val columnIndex = cursor.getColumnIndex("_display_name")
                    if (columnIndex >= 0) {
                        fileName = cursor.getString(columnIndex)
                    }
                }
            }

            val cleanName = fileName?.trim()?.takeIf { it.isNotEmpty() }?.let { raw ->
                File(raw).name.replace(Regex("[^A-Za-z0-9._-]"), "_")
            }

            var resolvedName = if (!cleanName.isNullOrBlank() && cleanName != "." && cleanName != "..") {
                cleanName
            } else {
                val prefix = with(mimeType ?: "") {
                    when {
                        startsWith("image") -> "IMG"
                        startsWith("video") -> "VID"
                        else -> "FILE"
                    }
                }
                "${prefix}_${System.currentTimeMillis()}"
            }

            if (File(resolvedName).extension.isEmpty()) {
                val ext = resolveExtensionFromMime(mimeType)
                if (!ext.isNullOrBlank()) {
                    resolvedName = "$resolvedName.$ext"
                }
            }

            val sharedDir = File(context.cacheDir, "shared_media").apply {
                if (!exists()) mkdirs()
            }
            val targetFile = File(sharedDir, "${System.nanoTime()}_$resolvedName")

            val stream = contentResolver.openInputStream(uri) ?: return null
            stream.use { input ->
                FileOutputStream(targetFile).use { fileOut ->
                    input.copyTo(fileOut)
                    fileOut.flush()
                }
            }

            if (targetFile.exists() && targetFile.length() > 0L) {
                targetFile.absolutePath
            } else {
                targetFile.delete()
                null
            }
        } catch (e: Exception) {
            Log.w("FileDirectory", "Failed copying content URI $uri: ${e.message}")
            null
        }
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

    /**
     * Get the value of the data column for this Uri. This is useful for
     * MediaStore Uris, and other file-based ContentProviders.
     *
     * @param context The context.
     * @param uri The Uri to query.
     * @param selection (Optional) Filter used in the query.
     * @param selectionArgs (Optional) Selection arguments used in the query.
     * @return The value of the _data column, which is typically a file path.
     */
    private fun getDataColumn(context: Context, uri: Uri, selection: String?,
                              selectionArgs: Array<String>?): String? {

        if (uri.authority != null && selection == null) {
            return copyUriToUniqueCacheFile(context, uri)
        }

        var cursor: Cursor? = null
        val column = "_data"
        val projection = arrayOf(column)

        try {
            cursor = context.contentResolver.query(uri, projection, selection, selectionArgs, null)
            if (cursor != null && cursor.moveToFirst()) {
                val columnIndex = cursor.getColumnIndex(column)
                if (columnIndex >= 0) {
                    val path = cursor.getString(columnIndex)
                    if (!path.isNullOrBlank()) {
                        val f = File(path)
                        if (f.exists() && f.isFile && f.canRead() && f.length() > 0L) {
                            return f.absolutePath
                        }
                    }
                }
            }
        } catch (e: Exception) {
            Log.w("FileDirectory", "getDataColumn failed for $uri: ${e.message}")
        } finally {
            cursor?.close()
        }
        return null
    }


    /**
     * @param uri The Uri to check.
     * @return Whether the Uri authority is ExternalStorageProvider.
     */
    private fun isExternalStorageDocument(uri: Uri): Boolean {
        return "com.android.externalstorage.documents" == uri.authority
    }

    /**
     * @param uri The Uri to check.
     * @return Whether the Uri authority is DownloadsProvider.
     */
    private fun isDownloadsDocument(uri: Uri): Boolean {
        return "com.android.providers.downloads.documents" == uri.authority
    }

    /**
     * @param uri The Uri to check.
     * @return Whether the Uri authority is MediaProvider.
     */
    private fun isMediaDocument(uri: Uri): Boolean {
        return "com.android.providers.media.documents" == uri.authority
    }
}