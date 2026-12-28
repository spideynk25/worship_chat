package com.shadow.worshipchat

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.media.ExifInterface
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import kotlin.random.Random

class WorshipPhotoWidgetProvider : AppWidgetProvider() {

    companion object {
        const val PREFS_NAME = "worship_photo_widget"
        const val DEFAULT_SLOT_ID = "default"
        const val KEY_PHOTOS_JSON = "photos_json"
        const val KEY_CURRENT_INDEX = "current_index"
        const val KEY_SHOW_TITLE = "show_title"
        const val KEY_INTERVAL_MINUTES = "interval_minutes"
        const val KEY_LAST_ROTATED_MS = "last_rotated_ms"
        const val KEY_SOURCE_LABEL = "source_label"
        const val KEY_SHUFFLE_ORDER = "shuffle_order"

        const val KEY_SLOTS_JSON = "slots_json"
        const val KEY_SELECTED_SLOT_ID = "selected_slot_id"
        const val KEY_BINDINGS_JSON = "appwidget_bindings_json"
        const val KEY_VIDEO_BINDINGS_JSON = "video_appwidget_bindings_json"
        const val KEY_NATIVE_EXTRA_SLOTS_JSON = "native_extra_slots_json"

        const val ACTION_NEXT_PHOTO = "com.shadow.worshipchat.WIDGET_NEXT_PHOTO"
        const val ACTION_PREV_PHOTO = "com.shadow.worshipchat.WIDGET_PREV_PHOTO"
        const val ACTION_SHUFFLE_PHOTO = "com.shadow.worshipchat.WIDGET_SHUFFLE_PHOTO"
        const val ACTION_WIDGET_PINNED = "com.shadow.worshipchat.WIDGET_PINNED"
        const val ACTION_VIDEO_PINNED = "com.shadow.worshipchat.WIDGET_VIDEO_PINNED"
        const val ACTION_WIDGET_OPEN = "com.shadow.worshipchat.WIDGET_OPEN"
        const val ACTION_NOOP = "com.shadow.worshipchat.WIDGET_NOOP"

        const val EXTRA_WIDGET_GROUP_ID = "widget_group_id"
        const val EXTRA_WIDGET_GROUP_NAME = "widget_group_name"
        const val EXTRA_WIDGET_PHOTO_ID = "widget_photo_id"
        const val EXTRA_WIDGET_TITLE = "widget_title"
        const val EXTRA_WIDGET_SLOT_ID = "widget_slot_id"
        const val EXTRA_WIDGET_OPEN_SETTINGS = "widget_open_settings"
        const val EXTRA_WIDGET_OPEN_BIRTHDAYS = "widget_open_birthdays"
        const val EXTRA_WIDGET_MEDIA_TYPE = "widget_media_type"
        const val EXTRA_PIN_SLOT_ID = "pin_slot_id"
        const val EXTRA_PIN_SLOT_NAME = "pin_slot_name"

        private const val MAX_WIDGET_BITMAP_EDGE = 820
        private const val MAX_BINDER_BITMAP_BYTES = 1_100_000

        @Volatile
        var onWidgetsChangedListener: (() -> Unit)? = null

        private data class WidgetPhotoEntry(
            val id: String,
            val path: String,
            val mediaType: String = "image",
            val videoPath: String = "",
            val title: String,
            val subtitle: String,
            val groupId: String,
            val groupName: String
        )

        private data class WidgetSlotConfig(
            val slotId: String,
            val name: String,
            val kind: String = "photo",
            val photos: List<WidgetPhotoEntry>,
            val birthdaysJson: JSONArray = JSONArray(),
            val birthdayFilter: String = "all",
            val showUpcomingList: Boolean = true,
            val currentIndex: Int,
            val showTitle: Boolean,
            val showCounter: Boolean = true,
            val showControls: Boolean = true,
            val showVideoBadge: Boolean = true,
            val intervalMinutes: Int,
            val intervalSeconds: Int = 3600,
            val sourceLabel: String,
            val shuffleOrder: Boolean,
            val themePreset: String = "obsidian",
            val accentColorHex: String = "#FFFF2D78",
            val fitMode: String = "cover",
            val cornerRadius: Float = 20f,
            val borderWidth: Float = 1.2f,
            val backgroundOpacity: Float = 1.0f,
            val tapAction: String = "open_settings",
            val lastRotatedMs: Long
        )

        private data class NativeExtraSlot(
            val slotId: String,
            val name: String,
            val kind: String = "photo"
        )

        private fun normalizeKind(raw: String?): String {
            val clean = raw?.trim()?.lowercase().orEmpty()
            return when (clean) {
                "birthday" -> "birthday"
                "video" -> "video"
                else -> "photo"
            }
        }

        private fun normalizeTapAction(raw: String?, kind: String): String {
            val clean = raw?.trim()?.lowercase().orEmpty()
            val defaultAction = when (kind) {
                "birthday" -> "open_birthdays"
                "photo" -> "open_settings"
                else -> "open_gallery"
            }
            if (clean.isEmpty()) return defaultAction
            if (kind == "photo" && (clean == "open_gallery" || clean == "open_birthdays")) {
                return "open_settings"
            }
            return clean
        }

        fun parseAccentColor(hex: String?, fallback: Int = Color.parseColor("#FF2D78")): Int {
            val clean = hex?.trim()?.removePrefix("#").orEmpty()
            if (clean.isEmpty()) return fallback
            return try {
                when (clean.length) {
                    6 -> Color.parseColor("#FF$clean")
                    8 -> Color.parseColor("#$clean")
                    else -> fallback
                }
            } catch (_: Exception) {
                fallback
            }
        }

        fun createRoundedCardBackgroundBitmap(
            widthPx: Int = 300,
            heightPx: Int = 360,
            themePreset: String = "obsidian",
            accentColorHex: String = "#FFFF2D78",
            cornerRadiusDp: Float = 20f,
            borderWidthDp: Float = 1.2f,
            backgroundOpacity: Float = 1.0f
        ): Bitmap {
            val bmp = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            val alphaFrac = backgroundOpacity.coerceIn(0.25f, 1.0f)
            val (baseR, baseG, baseB, baseAlphaFrac) = when (themePreset.lowercase()) {
                "glass" -> arrayOf(24f, 22f, 42f, minOf(alphaFrac, 0.72f))
                "gold" -> arrayOf(32f, 24f, 14f, alphaFrac)
                "rose" -> arrayOf(37f, 17f, 32f, alphaFrac)
                "minimal" -> arrayOf(13f, 13f, 20f, minOf(alphaFrac, 0.28f))
                else -> arrayOf(22f, 20f, 38f, alphaFrac)
            }
            val bgColor = Color.argb(
                (255f * baseAlphaFrac).toInt().coerceIn(0, 255),
                baseR.toInt(),
                baseG.toInt(),
                baseB.toInt()
            )
            val strokeWidthPx = (borderWidthDp.coerceIn(0f, 4f) * 2.1f)
            val radiusPx = (cornerRadiusDp.coerceIn(0f, 36f) * 1.9f)
            val inset = strokeWidthPx / 2f
            val rect = RectF(inset, inset, widthPx - inset, heightPx - inset)

            val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                color = bgColor
            }
            canvas.drawRoundRect(rect, radiusPx, radiusPx, fillPaint)

            if (strokeWidthPx > 0.2f) {
                val accent = parseAccentColor(accentColorHex)
                val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    style = Paint.Style.STROKE
                    strokeWidth = strokeWidthPx
                    color = Color.argb(
                        170,
                        Color.red(accent),
                        Color.green(accent),
                        Color.blue(accent)
                    )
                }
                canvas.drawRoundRect(rect, radiusPx, radiusPx, borderPaint)
            }
            return bmp
        }

        fun saveConfig(
            context: Context,
            photos: List<Map<String, Any?>>,
            currentIndex: Int,
            showTitle: Boolean,
            intervalMinutes: Int,
            sourceLabel: String,
            shuffleOrder: Boolean = false
        ) {
            val singleSlotMap = mapOf<String, Any?>(
                "slotId" to DEFAULT_SLOT_ID,
                "name" to "Widget 1",
                "photos" to photos,
                "currentIndex" to currentIndex,
                "showTitle" to showTitle,
                "intervalMinutes" to intervalMinutes,
                "sourceLabel" to sourceLabel,
                "shuffleOrder" to shuffleOrder
            )
            saveMultiConfig(context, listOf(singleSlotMap), DEFAULT_SLOT_ID)
        }

        fun saveMultiConfig(
            context: Context,
            rawSlots: List<Map<String, Any?>>,
            selectedSlotId: String
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val existingSlots = loadAllSlots(prefs).associateBy { it.slotId }
            val nowMs = System.currentTimeMillis()
            val parsedSlots = mutableListOf<WidgetSlotConfig>()

            for ((idx, rawSlot) in rawSlots.withIndex()) {
                val slotId = rawSlot["slotId"]?.toString()?.trim().orEmpty()
                    .ifEmpty { if (idx == 0) DEFAULT_SLOT_ID else "slot_${idx + 1}" }
                val slotName = rawSlot["name"]?.toString()?.trim().orEmpty()
                    .ifEmpty { "Widget ${idx + 1}" }
                val kind = normalizeKind(rawSlot["kind"]?.toString())
                @Suppress("UNCHECKED_CAST")
                val rawPhotos = rawSlot["photos"] as? List<Map<String, Any?>> ?: emptyList()
                val entries = parsePhotoMaps(rawPhotos)
                @Suppress("UNCHECKED_CAST")
                val rawBirthdays = rawSlot["birthdays"] as? List<Map<String, Any?>> ?: emptyList()
                val birthdaysJson = birthdayMapsToJsonArray(rawBirthdays)
                val birthdayFilter = rawSlot["birthdayFilter"]?.toString()?.trim().orEmpty().ifEmpty { "all" }
                val showUpcomingList = (rawSlot["showUpcomingList"] as? Boolean) ?: true
                val count = if (kind == "birthday") birthdaysJson.length() else entries.size
                val rawIdx = (rawSlot["currentIndex"] as? Number)?.toInt() ?: 0
                val safeIdx = if (count == 0) 0 else ((rawIdx % count) + count) % count
                val prevLastRotated = existingSlots[slotId]?.lastRotatedMs ?: nowMs
                val intMin = (rawSlot["intervalMinutes"] as? Number)?.toInt() ?: 60
                val intSec = (rawSlot["intervalSeconds"] as? Number)?.toInt() ?: (if (intMin <= 0) 0 else intMin * 60)
                parsedSlots.add(
                    WidgetSlotConfig(
                        slotId = slotId,
                        name = slotName,
                        kind = kind,
                        photos = entries,
                        birthdaysJson = birthdaysJson,
                        birthdayFilter = birthdayFilter,
                        showUpcomingList = showUpcomingList,
                        currentIndex = safeIdx,
                        showTitle = (rawSlot["showTitle"] as? Boolean) ?: true,
                        showCounter = (rawSlot["showCounter"] as? Boolean) ?: true,
                        showControls = (rawSlot["showControls"] as? Boolean) ?: true,
                        showVideoBadge = (rawSlot["showVideoBadge"] as? Boolean) ?: true,
                        intervalMinutes = intMin,
                        intervalSeconds = intSec,
                        sourceLabel = rawSlot["sourceLabel"]?.toString()?.trim().orEmpty(),
                        shuffleOrder = (rawSlot["shuffleOrder"] as? Boolean) ?: false,
                        themePreset = rawSlot["themePreset"]?.toString()?.trim()?.lowercase().orEmpty().ifEmpty { "obsidian" },
                        accentColorHex = rawSlot["accentColorHex"]?.toString()?.trim().orEmpty().ifEmpty { "#FFFF2D78" },
                        fitMode = rawSlot["fitMode"]?.toString()?.trim()?.lowercase().orEmpty().ifEmpty { "cover" },
                        cornerRadius = ((rawSlot["cornerRadius"] as? Number)?.toFloat() ?: 20f).coerceIn(0f, 36f),
                        borderWidth = ((rawSlot["borderWidth"] as? Number)?.toFloat() ?: 1.2f).coerceIn(0f, 4f),
                        backgroundOpacity = ((rawSlot["backgroundOpacity"] as? Number)?.toFloat() ?: 1.0f).coerceIn(0.25f, 1.0f),
                        tapAction = normalizeTapAction(rawSlot["tapAction"]?.toString(), kind),
                        lastRotatedMs = prevLastRotated
                    )
                )
            }

            if (parsedSlots.isEmpty()) {
                parsedSlots.add(
                    WidgetSlotConfig(
                        slotId = DEFAULT_SLOT_ID,
                        name = "Widget 1",
                        photos = emptyList(),
                        currentIndex = 0,
                        showTitle = true,
                        intervalMinutes = 60,
                        sourceLabel = "Custom Pins",
                        shuffleOrder = false,
                        lastRotatedMs = nowMs
                    )
                )
            }

            val resolvedSelected = selectedSlotId.trim().let { sel ->
                if (parsedSlots.any { it.slotId == sel }) sel else parsedSlots.first().slotId
            }

            // Reconcile native extra slots already placed from launcher so Flutter-synced IDs
            // don't linger in nativeExtraSlots once Flutter owns them.
            val ownedIds = parsedSlots.map { it.slotId }.toSet()
            val remainingNativeExtras = loadNativeExtraSlots(prefs).filterNot { ownedIds.contains(it.slotId) }

            saveAllSlotsAndLegacy(prefs, parsedSlots, resolvedSelected, remainingNativeExtras)
            updateAllWidgets(context, allowIntervalAdvance = false)
            WorshipVideoWidgetProvider.updateAllWidgets(context)
            WorshipBirthdayWidgetProvider.updateAllWidgets(context)
        }

        fun advanceAndRedraw(
            context: Context,
            slotId: String? = null,
            appWidgetId: Int = AppWidgetManager.INVALID_APPWIDGET_ID
        ): Int = stepAndRedraw(context, slotId, appWidgetId) { prev, count -> (prev + 1) % count }

        fun previousAndRedraw(
            context: Context,
            slotId: String? = null,
            appWidgetId: Int = AppWidgetManager.INVALID_APPWIDGET_ID
        ): Int = stepAndRedraw(context, slotId, appWidgetId) { prev, count -> (prev - 1 + count) % count }

        fun shuffleAndRedraw(
            context: Context,
            slotId: String? = null,
            appWidgetId: Int = AppWidgetManager.INVALID_APPWIDGET_ID
        ): Int = stepAndRedraw(context, slotId, appWidgetId) { prev, count -> pickDifferentIndex(prev, count) }

        private fun stepAndRedraw(
            context: Context,
            explicitSlotId: String?,
            appWidgetId: Int,
            computeNext: (prev: Int, count: Int) -> Int
        ): Int {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val slots = loadAllSlots(prefs).toMutableList()
            if (slots.isEmpty()) {
                updateAllWidgets(context, allowIntervalAdvance = false)
                return 0
            }

            val photoBindings = loadBindings(prefs, KEY_BINDINGS_JSON)
            val videoBindings = loadBindings(prefs, KEY_VIDEO_BINDINGS_JSON)
            val boundSlotId = if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                photoBindings[appWidgetId] ?: videoBindings[appWidgetId]
            } else {
                null
            }
            val targetSlotId = explicitSlotId?.trim().takeUnless { it.isNullOrEmpty() }
                ?: boundSlotId
                ?: prefs.getString(KEY_SELECTED_SLOT_ID, DEFAULT_SLOT_ID)
                ?: slots.first().slotId

            val slotIdx = slots.indexOfFirst { it.slotId == targetSlotId }.let {
                if (it >= 0) it else 0
            }
            val slot = slots[slotIdx]
            if (slot.photos.isEmpty()) {
                updateAllWidgets(context, allowIntervalAdvance = false)
                updateAllVideoWidgets(context, allowIntervalAdvance = false)
                return 0
            }

            val next = computeNext(slot.currentIndex, slot.photos.size)
            slots[slotIdx] = slot.copy(
                currentIndex = next,
                lastRotatedMs = System.currentTimeMillis()
            )
            val selectedId = prefs.getString(KEY_SELECTED_SLOT_ID, slots.first().slotId) ?: slots.first().slotId
            saveAllSlotsAndLegacy(prefs, slots, selectedId, loadNativeExtraSlots(prefs))
            updateAllWidgets(context, allowIntervalAdvance = false)
            updateAllVideoWidgets(context, allowIntervalAdvance = false)
            return next
        }

        private fun pickDifferentIndex(current: Int, count: Int): Int {
            if (count <= 1) return 0
            var candidate = Random.nextInt(count)
            if (candidate == current) {
                candidate = (current + 1 + Random.nextInt(count - 1)) % count
            }
            return candidate
        }

        fun getInstalledCount(context: Context): Int =
            getInstalledCountFor(context, WorshipPhotoWidgetProvider::class.java)

        fun getVideoInstalledCount(context: Context): Int =
            getInstalledCountFor(context, WorshipVideoWidgetProvider::class.java)

        private fun getInstalledCountFor(
            context: Context,
            providerClass: Class<out AppWidgetProvider>
        ): Int {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, providerClass))
            return ids.size
        }

        fun getCurrentIndex(context: Context): Int {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val slots = loadAllSlots(prefs)
            val selectedId = prefs.getString(KEY_SELECTED_SLOT_ID, DEFAULT_SLOT_ID) ?: DEFAULT_SLOT_ID
            return slots.firstOrNull { it.slotId == selectedId }?.currentIndex
                ?: slots.firstOrNull()?.currentIndex
                ?: prefs.getInt(KEY_CURRENT_INDEX, 0)
        }

        fun getStatusSnapshot(context: Context): Map<String, Any> {
            val mgr = AppWidgetManager.getInstance(context)
            val photoIds = mgr.getAppWidgetIds(ComponentName(context, WorshipPhotoWidgetProvider::class.java))
            val videoIds = mgr.getAppWidgetIds(ComponentName(context, WorshipVideoWidgetProvider::class.java))
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

            val (slots, photoBindings, extraAfterPhoto) = reconcileSlotsAndBindings(
                prefs = prefs,
                installedIds = photoIds,
                targetKind = "photo",
                bindingsKey = KEY_BINDINGS_JSON
            )
            val (finalSlots, videoBindings, finalExtras) = reconcileSlotsAndBindings(
                prefs = prefs,
                installedIds = videoIds,
                targetKind = "video",
                bindingsKey = KEY_VIDEO_BINDINGS_JSON
            )
            val allSlots = if (finalSlots.isNotEmpty()) finalSlots else slots
            val selectedId = prefs.getString(KEY_SELECTED_SLOT_ID, DEFAULT_SLOT_ID) ?: DEFAULT_SLOT_ID
            val primaryIdx = allSlots.firstOrNull { it.slotId == selectedId }?.currentIndex
                ?: allSlots.firstOrNull()?.currentIndex
                ?: 0

            val bindingsMap = mutableMapOf<String, String>()
            photoBindings.forEach { (appId, sId) -> bindingsMap[appId.toString()] = sId }

            val videoBindingsMap = mutableMapOf<String, String>()
            videoBindings.forEach { (appId, sId) -> videoBindingsMap[appId.toString()] = sId }

            val slotIndexes = mutableMapOf<String, Int>()
            allSlots.forEach { slot -> slotIndexes[slot.slotId] = slot.currentIndex }

            val installedSlotIds = (photoBindings.values + videoBindings.values).distinct()
            val mergedExtras = (extraAfterPhoto + finalExtras).distinctBy { it.slotId }
            val extraList = mergedExtras.map { extra ->
                mapOf("slotId" to extra.slotId, "name" to extra.name, "kind" to extra.kind)
            }

            return mapOf(
                "installedCount" to photoIds.size,
                "videoInstalledCount" to videoIds.size,
                "currentIndex" to primaryIdx,
                "bindings" to bindingsMap,
                "videoBindings" to videoBindingsMap,
                "slotIndexes" to slotIndexes,
                "installedSlotIds" to installedSlotIds,
                "nativeExtraSlots" to extraList
            )
        }

        fun bindAppWidgetToSlot(
            context: Context,
            appWidgetId: Int,
            slotId: String,
            isVideo: Boolean = false
        ) {
            if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID || slotId.isBlank()) return
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val key = if (isVideo) KEY_VIDEO_BINDINGS_JSON else KEY_BINDINGS_JSON
            val bindings = loadBindings(prefs, key).toMutableMap()
            bindings[appWidgetId] = slotId.trim()
            saveBindings(prefs, bindings, key)
            if (isVideo) {
                updateAllVideoWidgets(context, allowIntervalAdvance = false)
            } else {
                updateAllWidgets(context, allowIntervalAdvance = false)
            }
            onWidgetsChangedListener?.invoke()
        }

        fun handleDeletedWidgets(
            context: Context,
            appWidgetIds: IntArray,
            isVideo: Boolean = false
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val key = if (isVideo) KEY_VIDEO_BINDINGS_JSON else KEY_BINDINGS_JSON
            val bindings = loadBindings(prefs, key).toMutableMap()
            val otherBindings = loadBindings(
                prefs,
                if (isVideo) KEY_BINDINGS_JSON else KEY_VIDEO_BINDINGS_JSON
            )
            val extraSlots = loadNativeExtraSlots(prefs).toMutableList()
            var changed = false
            for (appWidgetId in appWidgetIds) {
                val removedSlotId = bindings.remove(appWidgetId)
                if (removedSlotId != null) {
                    changed = true
                    if (!bindings.values.contains(removedSlotId) && !otherBindings.values.contains(removedSlotId)) {
                        extraSlots.removeAll { it.slotId == removedSlotId }
                    }
                }
            }
            if (changed) {
                saveBindings(prefs, bindings, key)
                val slots = loadAllSlots(prefs)
                if (slots.isNotEmpty()) {
                    val selected = prefs.getString(KEY_SELECTED_SLOT_ID, DEFAULT_SLOT_ID) ?: DEFAULT_SLOT_ID
                    saveAllSlotsAndLegacy(prefs, slots, selected, extraSlots)
                }
                onWidgetsChangedListener?.invoke()
            }
        }

        fun updateAllWidgets(context: Context, allowIntervalAdvance: Boolean = false) {
            updateAllKindWidgets(
                context = context,
                allowIntervalAdvance = allowIntervalAdvance,
                providerClass = WorshipPhotoWidgetProvider::class.java,
                targetKind = "photo",
                bindingsKey = KEY_BINDINGS_JSON
            )
        }

        fun updateAllVideoWidgets(context: Context, allowIntervalAdvance: Boolean = false) {
            updateAllKindWidgets(
                context = context,
                allowIntervalAdvance = allowIntervalAdvance,
                providerClass = WorshipVideoWidgetProvider::class.java,
                targetKind = "video",
                bindingsKey = KEY_VIDEO_BINDINGS_JSON
            )
        }

        private fun updateAllKindWidgets(
            context: Context,
            allowIntervalAdvance: Boolean,
            providerClass: Class<out AppWidgetProvider>,
            targetKind: String,
            bindingsKey: String
        ) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(ComponentName(context, providerClass))
            if (ids.isEmpty()) return

            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val (reconciledSlots, bindings, extraSlots) = reconcileSlotsAndBindings(
                prefs = prefs,
                installedIds = ids,
                targetKind = targetKind,
                bindingsKey = bindingsKey
            )
            val slots = reconciledSlots.toMutableList()
            var slotsDirty = false

            if (allowIntervalAdvance) {
                val now = System.currentTimeMillis()
                for (i in slots.indices) {
                    val slot = slots[i]
                    if (slot.kind != targetKind) continue
                    val intervalMs = if (slot.intervalSeconds > 0) {
                        slot.intervalSeconds * 1000L
                    } else {
                        slot.intervalMinutes * 60_000L
                    }
                    if (slot.photos.size > 1 && intervalMs > 0L) {
                        if (slot.lastRotatedMs > 0L && (now - slot.lastRotatedMs) >= intervalMs) {
                            val next = if (slot.shuffleOrder) {
                                pickDifferentIndex(slot.currentIndex, slot.photos.size)
                            } else {
                                (slot.currentIndex + 1) % slot.photos.size
                            }
                            slots[i] = slot.copy(currentIndex = next, lastRotatedMs = now)
                            slotsDirty = true
                        }
                    }
                }
            }

            if (slotsDirty) {
                val selectedId = prefs.getString(KEY_SELECTED_SLOT_ID, DEFAULT_SLOT_ID) ?: DEFAULT_SLOT_ID
                saveAllSlotsAndLegacy(prefs, slots, selectedId, extraSlots)
            }

            val slotMap = slots.associateBy { it.slotId }
            val fallbackKindSlot = slots.firstOrNull { it.kind == targetKind }
            for (appWidgetId in ids) {
                val boundSlotId = bindings[appWidgetId] ?: fallbackKindSlot?.slotId ?: DEFAULT_SLOT_ID
                val slot = slotMap[boundSlotId]?.takeIf { it.kind == targetKind }
                    ?: fallbackKindSlot
                    ?: WidgetSlotConfig(
                        slotId = boundSlotId,
                        name = if (targetKind == "video") "Video Widget" else "Photo Widget",
                        kind = targetKind,
                        photos = emptyList(),
                        currentIndex = 0,
                        showTitle = true,
                        intervalMinutes = 60,
                        sourceLabel = if (targetKind == "video") "No Video Selected" else "No Photos Selected",
                        shuffleOrder = false,
                        lastRotatedMs = System.currentTimeMillis()
                    )
                updateSingleWidget(context, mgr, appWidgetId, slot, providerClass)
            }
        }

        private fun reconcileSlotsAndBindings(
            prefs: android.content.SharedPreferences,
            installedIds: IntArray,
            targetKind: String = "photo",
            bindingsKey: String = KEY_BINDINGS_JSON
        ): Triple<List<WidgetSlotConfig>, Map<Int, String>, List<NativeExtraSlot>> {
            val slots = loadAllSlots(prefs).toMutableList()
            val extraSlots = loadNativeExtraSlots(prefs).toMutableList()
            val bindings = loadBindings(prefs, bindingsKey).toMutableMap()
            val installedSet = installedIds.toSet()

            var changed = false
            val staleKeys = bindings.keys.filter { !installedSet.contains(it) }
            for (k in staleKeys) {
                bindings.remove(k)
                changed = true
            }

            if (installedIds.isEmpty()) {
                if (changed) saveBindings(prefs, bindings, bindingsKey)
                return Triple(slots, bindings, extraSlots)
            }

            if (slots.isEmpty() && targetKind == "photo") {
                slots.add(
                    WidgetSlotConfig(
                        slotId = DEFAULT_SLOT_ID,
                        name = "Widget 1",
                        kind = "photo",
                        photos = emptyList(),
                        currentIndex = 0,
                        showTitle = true,
                        intervalMinutes = 60,
                        sourceLabel = "No Photos Selected",
                        shuffleOrder = false,
                        lastRotatedMs = System.currentTimeMillis()
                    )
                )
                changed = true
            }

            val selectedId = prefs.getString(KEY_SELECTED_SLOT_ID, slots.firstOrNull()?.slotId ?: DEFAULT_SLOT_ID)
                ?: (slots.firstOrNull()?.slotId ?: DEFAULT_SLOT_ID)

            for (appWidgetId in installedIds.sorted()) {
                val existingSlotId = bindings[appWidgetId]
                if (existingSlotId != null && slots.any { it.slotId == existingSlotId && it.kind == targetKind }) {
                    continue
                }
                val boundSlotIds = bindings.values.toSet()
                val preferredUnbound = slots.firstOrNull {
                    it.slotId == selectedId && it.kind == targetKind && !boundSlotIds.contains(it.slotId)
                } ?: slots.firstOrNull { it.kind == targetKind && !boundSlotIds.contains(it.slotId) }
                if (preferredUnbound != null) {
                    bindings[appWidgetId] = preferredUnbound.slotId
                    changed = true
                } else {
                    val usedNames = slots.map { it.name.trim().lowercase() }.toSet()
                    var n = slots.count { it.kind == targetKind } + 1
                    val namePrefix = if (targetKind == "video") "Video Widget" else "Photo Widget"
                    while (usedNames.contains("${namePrefix.lowercase()} $n")) n++
                    val newSlotId = if (targetKind == "video") "slot_video_$appWidgetId" else "slot_$appWidgetId"
                    val newSlotName = "$namePrefix $n"
                    slots.add(
                        WidgetSlotConfig(
                            slotId = newSlotId,
                            name = newSlotName,
                            kind = targetKind,
                            photos = emptyList(),
                            currentIndex = 0,
                            showTitle = true,
                            intervalMinutes = 60,
                            sourceLabel = if (targetKind == "video") "No Video Selected" else "No Photos Selected",
                            shuffleOrder = false,
                            lastRotatedMs = System.currentTimeMillis()
                        )
                    )
                    if (extraSlots.none { it.slotId == newSlotId }) {
                        extraSlots.add(NativeExtraSlot(slotId = newSlotId, name = newSlotName, kind = targetKind))
                    }
                    bindings[appWidgetId] = newSlotId
                    changed = true
                }
            }

            if (changed) {
                saveBindings(prefs, bindings, bindingsKey)
                saveAllSlotsAndLegacy(prefs, slots, selectedId, extraSlots)
            }
            return Triple(slots, bindings, extraSlots)
        }

        private fun parsePhotoMaps(rawPhotos: List<Map<String, Any?>>): List<WidgetPhotoEntry> {
            val entries = mutableListOf<WidgetPhotoEntry>()
            for (item in rawPhotos) {
                val path = item["path"]?.toString()?.trim().orEmpty()
                val videoPath = item["videoPath"]?.toString()?.trim().orEmpty()
                val mediaType = item["mediaType"]?.toString()?.trim().orEmpty().ifEmpty { "image" }
                val hasPoster = path.isNotEmpty() && File(path).exists()
                val hasVideo = videoPath.isNotEmpty() && File(videoPath).exists()
                if (hasPoster || hasVideo) {
                    entries.add(
                        WidgetPhotoEntry(
                            id = item["id"]?.toString().orEmpty(),
                            path = if (hasPoster) path else videoPath,
                            mediaType = if (mediaType == "video" || hasVideo) "video" else "image",
                            videoPath = videoPath,
                            title = item["title"]?.toString().orEmpty(),
                            subtitle = item["subtitle"]?.toString().orEmpty(),
                            groupId = item["groupId"]?.toString().orEmpty(),
                            groupName = item["groupName"]?.toString().orEmpty()
                        )
                    )
                }
            }
            return entries
        }

        private fun parsePhotoJsonArray(arr: JSONArray?): List<WidgetPhotoEntry> {
            if (arr == null) return emptyList()
            val list = mutableListOf<WidgetPhotoEntry>()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val path = obj.optString("path").trim()
                val videoPath = obj.optString("videoPath").trim()
                val mediaType = obj.optString("mediaType", "image").trim().ifEmpty { "image" }
                val hasPoster = path.isNotEmpty() && File(path).exists()
                val hasVideo = videoPath.isNotEmpty() && File(videoPath).exists()
                if (hasPoster || hasVideo) {
                    list.add(
                        WidgetPhotoEntry(
                            id = obj.optString("id"),
                            path = if (hasPoster) path else videoPath,
                            mediaType = if (mediaType == "video" || hasVideo) "video" else "image",
                            videoPath = videoPath,
                            title = obj.optString("title"),
                            subtitle = obj.optString("subtitle"),
                            groupId = obj.optString("groupId"),
                            groupName = obj.optString("groupName")
                        )
                    )
                }
            }
            return list
        }

        private fun photoEntriesToJsonArray(entries: List<WidgetPhotoEntry>): JSONArray {
            val arr = JSONArray()
            for (entry in entries) {
                val obj = JSONObject().apply {
                    put("id", entry.id)
                    put("path", entry.path)
                    put("mediaType", entry.mediaType)
                    if (entry.videoPath.isNotEmpty()) put("videoPath", entry.videoPath)
                    put("title", entry.title)
                    put("subtitle", entry.subtitle)
                    put("groupId", entry.groupId)
                    put("groupName", entry.groupName)
                }
                arr.put(obj)
            }
            return arr
        }

        private fun birthdayMapsToJsonArray(rawList: List<Map<String, Any?>>): JSONArray {
            val arr = JSONArray()
            for (item in rawList) {
                val obj = JSONObject().apply {
                    put("id", item["id"]?.toString().orEmpty())
                    put("celebrantName", item["celebrantName"]?.toString().orEmpty())
                    put("title", item["title"]?.toString().orEmpty())
                    put("month", (item["month"] as? Number)?.toInt() ?: 1)
                    put("day", (item["day"] as? Number)?.toInt() ?: 1)
                    put("year", (item["year"] as? Number)?.toInt() ?: 2026)
                    put("isRecurring", (item["isRecurring"] as? Boolean) ?: true)
                    put("daysUntil", (item["daysUntil"] as? Number)?.toInt() ?: 0)
                    put("groupId", item["groupId"]?.toString().orEmpty())
                    put("groupName", item["groupName"]?.toString().orEmpty())
                    put("queendom", item["queendom"]?.toString().orEmpty())
                    put("avatarUrl", item["avatarUrl"]?.toString().orEmpty())
                    put("avatarPath", item["avatarPath"]?.toString().orEmpty())
                }
                arr.put(obj)
            }
            return arr
        }

        private fun loadAllSlots(prefs: android.content.SharedPreferences): List<WidgetSlotConfig> {
            val rawSlots = prefs.getString(KEY_SLOTS_JSON, null)
            if (!rawSlots.isNullOrBlank()) {
                try {
                    val arr = JSONArray(rawSlots)
                    val out = mutableListOf<WidgetSlotConfig>()
                    for (i in 0 until arr.length()) {
                        val obj = arr.optJSONObject(i) ?: continue
                        val slotId = obj.optString("slotId").trim()
                            .ifEmpty { if (i == 0) DEFAULT_SLOT_ID else "slot_${i + 1}" }
                        val slotName = obj.optString("name").trim()
                            .ifEmpty { "Widget ${i + 1}" }
                        val kind = normalizeKind(obj.optString("kind", "photo"))
                        val photos = parsePhotoJsonArray(obj.optJSONArray("photos"))
                        val birthdaysJson = obj.optJSONArray("birthdays") ?: JSONArray()
                        val itemCount = if (kind == "birthday") birthdaysJson.length() else photos.size
                        val rawIdx = obj.optInt("currentIndex", 0)
                        val safeIdx = if (itemCount == 0) 0 else ((rawIdx % itemCount) + itemCount) % itemCount
                        val intMin = obj.optInt("intervalMinutes", 60)
                        val intSec = if (obj.has("intervalSeconds")) obj.optInt("intervalSeconds", 3600) else (if (intMin <= 0) 0 else intMin * 60)
                        out.add(
                            WidgetSlotConfig(
                                slotId = slotId,
                                name = slotName,
                                kind = kind,
                                photos = photos,
                                birthdaysJson = birthdaysJson,
                                birthdayFilter = obj.optString("birthdayFilter", "all").trim().ifEmpty { "all" },
                                showUpcomingList = obj.optBoolean("showUpcomingList", true),
                                currentIndex = safeIdx,
                                showTitle = obj.optBoolean("showTitle", true),
                                showCounter = obj.optBoolean("showCounter", true),
                                showControls = obj.optBoolean("showControls", true),
                                showVideoBadge = obj.optBoolean("showVideoBadge", true),
                                intervalMinutes = intMin,
                                intervalSeconds = intSec,
                                sourceLabel = obj.optString("sourceLabel", ""),
                                shuffleOrder = obj.optBoolean("shuffleOrder", false),
                                themePreset = obj.optString("themePreset", "obsidian").trim().lowercase().ifEmpty { "obsidian" },
                                accentColorHex = obj.optString("accentColorHex", "#FFFF2D78").trim().ifEmpty { "#FFFF2D78" },
                                fitMode = obj.optString("fitMode", "cover").trim().lowercase().ifEmpty { "cover" },
                                cornerRadius = obj.optDouble("cornerRadius", 20.0).toFloat().coerceIn(0f, 36f),
                                borderWidth = obj.optDouble("borderWidth", 1.2).toFloat().coerceIn(0f, 4f),
                                backgroundOpacity = obj.optDouble("backgroundOpacity", 1.0).toFloat().coerceIn(0.25f, 1.0f),
                                tapAction = normalizeTapAction(obj.optString("tapAction", ""), kind),
                                lastRotatedMs = obj.optLong("lastRotatedMs", System.currentTimeMillis())
                            )
                        )
                    }
                    if (out.isNotEmpty()) return out
                } catch (e: Exception) {
                    android.util.Log.e("WorshipPhotoWidget", "Failed to parse slots JSON: $e")
                }
            }

            // Legacy single-slot upgrade path
            val legacyEntries = try {
                val raw = prefs.getString(KEY_PHOTOS_JSON, null)
                if (raw.isNullOrBlank()) emptyList() else parsePhotoJsonArray(JSONArray(raw))
            } catch (_: Exception) {
                emptyList()
            }
            if (legacyEntries.isEmpty() && prefs.getString(KEY_PHOTOS_JSON, null) == null) {
                return emptyList()
            }
            val rawIdx = prefs.getInt(KEY_CURRENT_INDEX, 0)
            val safeIdx = if (legacyEntries.isEmpty()) 0 else ((rawIdx % legacyEntries.size) + legacyEntries.size) % legacyEntries.size
            return listOf(
                WidgetSlotConfig(
                    slotId = DEFAULT_SLOT_ID,
                    name = "Widget 1",
                    photos = legacyEntries,
                    currentIndex = safeIdx,
                    showTitle = prefs.getBoolean(KEY_SHOW_TITLE, true),
                    intervalMinutes = prefs.getInt(KEY_INTERVAL_MINUTES, 60),
                    sourceLabel = prefs.getString(KEY_SOURCE_LABEL, "").orEmpty(),
                    shuffleOrder = prefs.getBoolean(KEY_SHUFFLE_ORDER, false),
                    lastRotatedMs = prefs.getLong(KEY_LAST_ROTATED_MS, System.currentTimeMillis())
                )
            )
        }

        private fun saveAllSlotsAndLegacy(
            prefs: android.content.SharedPreferences,
            slots: List<WidgetSlotConfig>,
            selectedSlotId: String,
            extraSlots: List<NativeExtraSlot>
        ) {
            val slotsArray = JSONArray()
            for (slot in slots) {
                val obj = JSONObject().apply {
                    put("slotId", slot.slotId)
                    put("name", slot.name)
                    put("kind", slot.kind)
                    put("photos", photoEntriesToJsonArray(slot.photos))
                    put("birthdays", slot.birthdaysJson)
                    put("birthdayFilter", slot.birthdayFilter)
                    put("showUpcomingList", slot.showUpcomingList)
                    put("currentIndex", slot.currentIndex)
                    put("showTitle", slot.showTitle)
                    put("showCounter", slot.showCounter)
                    put("showControls", slot.showControls)
                    put("showVideoBadge", slot.showVideoBadge)
                    put("intervalMinutes", slot.intervalMinutes)
                    put("intervalSeconds", slot.intervalSeconds)
                    put("sourceLabel", slot.sourceLabel)
                    put("shuffleOrder", slot.shuffleOrder)
                    put("themePreset", slot.themePreset)
                    put("accentColorHex", slot.accentColorHex)
                    put("fitMode", slot.fitMode)
                    put("cornerRadius", slot.cornerRadius.toDouble())
                    put("borderWidth", slot.borderWidth.toDouble())
                    put("backgroundOpacity", slot.backgroundOpacity.toDouble())
                    put("tapAction", slot.tapAction)
                    put("lastRotatedMs", slot.lastRotatedMs)
                }
                slotsArray.put(obj)
            }

            val extraArray = JSONArray()
            for (extra in extraSlots) {
                extraArray.put(JSONObject().apply {
                    put("slotId", extra.slotId)
                    put("name", extra.name)
                    put("kind", extra.kind)
                })
            }

            val primary = slots.firstOrNull { it.slotId == selectedSlotId } ?: slots.firstOrNull() ?: return
            prefs.edit()
                .putString(KEY_SLOTS_JSON, slotsArray.toString())
                .putString(KEY_SELECTED_SLOT_ID, primary.slotId)
                .putString(KEY_NATIVE_EXTRA_SLOTS_JSON, extraArray.toString())
                .putString(KEY_PHOTOS_JSON, photoEntriesToJsonArray(primary.photos).toString())
                .putInt(KEY_CURRENT_INDEX, primary.currentIndex)
                .putBoolean(KEY_SHOW_TITLE, primary.showTitle)
                .putInt(KEY_INTERVAL_MINUTES, primary.intervalMinutes)
                .putString(KEY_SOURCE_LABEL, primary.sourceLabel)
                .putBoolean(KEY_SHUFFLE_ORDER, primary.shuffleOrder)
                .putLong(KEY_LAST_ROTATED_MS, primary.lastRotatedMs)
                .apply()
        }

        private fun loadBindings(
            prefs: android.content.SharedPreferences,
            key: String = KEY_BINDINGS_JSON
        ): Map<Int, String> {
            val raw = prefs.getString(key, null) ?: return emptyMap()
            val out = mutableMapOf<Int, String>()
            try {
                val obj = JSONObject(raw)
                val keys = obj.keys()
                while (keys.hasNext()) {
                    val keyName = keys.next()
                    val appId = keyName.toIntOrNull()
                    val slotId = obj.optString(keyName).trim()
                    if (appId != null && slotId.isNotEmpty()) {
                        out[appId] = slotId
                    }
                }
            } catch (_: Exception) {}
            return out
        }

        private fun saveBindings(
            prefs: android.content.SharedPreferences,
            bindings: Map<Int, String>,
            key: String = KEY_BINDINGS_JSON
        ) {
            val obj = JSONObject()
            bindings.forEach { (appId, slotId) -> obj.put(appId.toString(), slotId) }
            prefs.edit().putString(key, obj.toString()).apply()
        }

        private fun loadNativeExtraSlots(prefs: android.content.SharedPreferences): List<NativeExtraSlot> {
            val raw = prefs.getString(KEY_NATIVE_EXTRA_SLOTS_JSON, null) ?: return emptyList()
            val out = mutableListOf<NativeExtraSlot>()
            try {
                val arr = JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val id = obj.optString("slotId").trim()
                    val name = obj.optString("name").trim()
                    val kind = normalizeKind(obj.optString("kind", "photo"))
                    if (id.isNotEmpty()) out.add(NativeExtraSlot(slotId = id, name = name, kind = kind))
                }
            } catch (_: Exception) {}
            return out
        }

        private fun bindBroadcastControl(
            context: Context,
            views: RemoteViews,
            viewId: Int,
            actionName: String,
            appWidgetId: Int,
            requestCode: Int,
            providerClass: Class<out AppWidgetProvider> = WorshipPhotoWidgetProvider::class.java
        ) {
            val intent = Intent(context, providerClass).apply {
                action = actionName
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            }
            val pending = PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(viewId, pending)
        }

        /**
         * Builds an explicit Activity launch PendingIntent targeting [MainActivity].
         * Avoids [PackageManager.getLaunchIntentForPackage] (ACTION_MAIN/CATEGORY_LAUNCHER),
         * which OEM launchers often treat as a plain task-resume without invoking onNewIntent
         * or preserving widget intent extras.
         */
        fun buildWidgetLaunchPendingIntent(
            context: Context,
            appWidgetId: Int,
            slotId: String,
            requestCode: Int,
            openSettings: Boolean = false,
            openBirthdays: Boolean = false,
            mediaType: String = "image",
            groupId: String = "",
            groupName: String = "",
            photoId: String = "",
            title: String = ""
        ): PendingIntent {
            val cleanSlotId = slotId.trim()
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                action = ACTION_WIDGET_OPEN
                data = Uri.Builder()
                    .scheme("worshipchat")
                    .authority("widget")
                    .appendPath(appWidgetId.toString())
                    .appendPath(if (cleanSlotId.isNotEmpty()) cleanSlotId else DEFAULT_SLOT_ID)
                    .appendQueryParameter("settings", if (openSettings) "1" else "0")
                    .appendQueryParameter("birthdays", if (openBirthdays) "1" else "0")
                    .appendQueryParameter("mediaType", mediaType)
                    .appendQueryParameter("groupId", groupId)
                    .appendQueryParameter("groupName", groupName)
                    .appendQueryParameter("photoId", photoId)
                    .appendQueryParameter("title", title)
                    .build()
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                )
                putExtra(EXTRA_WIDGET_SLOT_ID, cleanSlotId)
                putExtra(EXTRA_WIDGET_OPEN_SETTINGS, openSettings)
                putExtra(EXTRA_WIDGET_OPEN_BIRTHDAYS, openBirthdays)
                putExtra(EXTRA_WIDGET_MEDIA_TYPE, mediaType)
                if (groupId.isNotEmpty()) putExtra(EXTRA_WIDGET_GROUP_ID, groupId)
                if (groupName.isNotEmpty()) putExtra(EXTRA_WIDGET_GROUP_NAME, groupName)
                if (photoId.isNotEmpty()) putExtra(EXTRA_WIDGET_PHOTO_ID, photoId)
                if (title.isNotEmpty()) putExtra(EXTRA_WIDGET_TITLE, title)
            }
            return PendingIntent.getActivity(
                context,
                requestCode,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        private fun updateSingleWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            slot: WidgetSlotConfig,
            providerClass: Class<out AppWidgetProvider> = WorshipPhotoWidgetProvider::class.java
        ) {
            val views = RemoteViews(context.packageName, R.layout.worship_photo_widget)
            views.setImageViewBitmap(
                R.id.widget_card_bg,
                createRoundedCardBackgroundBitmap(
                    themePreset = slot.themePreset,
                    accentColorHex = slot.accentColorHex,
                    cornerRadiusDp = slot.cornerRadius,
                    borderWidthDp = slot.borderWidth,
                    backgroundOpacity = slot.backgroundOpacity
                )
            )

            bindBroadcastControl(context, views, R.id.widget_prev_btn, ACTION_PREV_PHOTO, appWidgetId, 10_000 + appWidgetId, providerClass)
            bindBroadcastControl(context, views, R.id.widget_shuffle_btn, ACTION_SHUFFLE_PHOTO, appWidgetId, 20_000 + appWidgetId, providerClass)
            bindBroadcastControl(context, views, R.id.widget_next_btn, ACTION_NEXT_PHOTO, appWidgetId, 30_000 + appWidgetId, providerClass)

            val entries = slot.photos
            if (entries.isEmpty()) {
                val launchPending = buildWidgetLaunchPendingIntent(
                    context = context,
                    appWidgetId = appWidgetId,
                    slotId = slot.slotId,
                    requestCode = 40_000 + appWidgetId,
                    openSettings = true,
                    mediaType = if (slot.kind == "video") "video" else "image"
                )
                views.setOnClickPendingIntent(R.id.widget_root, launchPending)
                views.setOnClickPendingIntent(R.id.widget_empty_container, launchPending)
                views.setTextViewText(R.id.widget_empty_title, slot.name.ifBlank { "Worship Chat" })
                views.setTextViewText(
                    R.id.widget_empty_subtitle,
                    if (slot.kind == "video") {
                        "Tap to add a single video from device or gallery"
                    } else {
                        "Tap to add photos, a bookmark, or galleries"
                    }
                )
                views.setViewVisibility(R.id.widget_empty_container, View.VISIBLE)
                views.setViewVisibility(R.id.widget_photo, View.GONE)
                views.setViewVisibility(R.id.widget_photo_fit, View.GONE)
                views.setViewVisibility(R.id.widget_video_badge, View.GONE)
                views.setViewVisibility(R.id.widget_footer, View.GONE)
                appWidgetManager.updateAppWidget(appWidgetId, views)
                return
            }

            val safeIndex = ((slot.currentIndex % entries.size) + entries.size) % entries.size
            val entry = entries[safeIndex]
            when (slot.tapAction) {
                "next_item" -> {
                    bindBroadcastControl(context, views, R.id.widget_root, ACTION_NEXT_PHOTO, appWidgetId, 41_000 + appWidgetId, providerClass)
                }
                "none" -> {
                    bindBroadcastControl(context, views, R.id.widget_root, ACTION_NOOP, appWidgetId, 42_000 + appWidgetId, providerClass)
                }
                else -> {
                    val openSettings = (slot.kind == "photo" && slot.tapAction != "next_item" && slot.tapAction != "none") ||
                        slot.tapAction == "open_settings"
                    val openBirthdays = !openSettings && slot.tapAction == "open_birthdays"
                    val launchPending = buildWidgetLaunchPendingIntent(
                        context = context,
                        appWidgetId = appWidgetId,
                        slotId = slot.slotId,
                        requestCode = 40_000 + appWidgetId,
                        openSettings = openSettings,
                        openBirthdays = openBirthdays,
                        mediaType = entry.mediaType,
                        groupId = if (openSettings) "" else entry.groupId,
                        groupName = if (openSettings) "" else entry.groupName,
                        photoId = if (openSettings) "" else entry.id,
                        title = if (openSettings) "" else entry.title
                    )
                    views.setOnClickPendingIntent(R.id.widget_root, launchPending)
                }
            }

            val roundedBitmap = decodeRoundedBitmap(entry.path, cornerRadiusDp = slot.cornerRadius)
                ?: (if (entry.videoPath.isNotEmpty()) decodeRoundedVideoFrameBitmap(entry.videoPath, cornerRadiusDp = slot.cornerRadius) else null)
                ?: (if (entry.mediaType == "video") decodeRoundedVideoFrameBitmap(entry.path, cornerRadiusDp = slot.cornerRadius) else null)
            if (roundedBitmap == null) {
                val fallbackPending = buildWidgetLaunchPendingIntent(
                    context = context,
                    appWidgetId = appWidgetId,
                    slotId = slot.slotId,
                    requestCode = 40_000 + appWidgetId,
                    openSettings = true,
                    mediaType = if (slot.kind == "video") "video" else entry.mediaType
                )
                views.setOnClickPendingIntent(R.id.widget_root, fallbackPending)
                views.setOnClickPendingIntent(R.id.widget_empty_container, fallbackPending)
                views.setViewVisibility(R.id.widget_empty_container, View.VISIBLE)
                views.setViewVisibility(R.id.widget_photo, View.GONE)
                views.setViewVisibility(R.id.widget_photo_fit, View.GONE)
                views.setViewVisibility(R.id.widget_video_badge, View.GONE)
                views.setViewVisibility(R.id.widget_footer, View.GONE)
                appWidgetManager.updateAppWidget(appWidgetId, views)
                return
            }

            views.setViewVisibility(R.id.widget_empty_container, View.GONE)
            if (slot.fitMode == "contain") {
                views.setViewVisibility(R.id.widget_photo, View.GONE)
                views.setViewVisibility(R.id.widget_photo_fit, View.VISIBLE)
                views.setImageViewBitmap(R.id.widget_photo_fit, roundedBitmap)
            } else {
                views.setViewVisibility(R.id.widget_photo_fit, View.GONE)
                views.setViewVisibility(R.id.widget_photo, View.VISIBLE)
                views.setImageViewBitmap(R.id.widget_photo, roundedBitmap)
            }
            views.setViewVisibility(
                R.id.widget_video_badge,
                if (entry.mediaType == "video" && slot.showVideoBadge) View.VISIBLE else View.GONE
            )

            val showTitle = slot.showTitle
            val showCounter = slot.showCounter
            val sourceLabel = slot.sourceLabel.trim()
            val showControls = slot.showControls && entries.size > 1
            views.setViewVisibility(
                R.id.widget_controls,
                if (showControls) View.VISIBLE else View.GONE
            )

            val counter = if (showCounter && entries.size > 1) "${safeIndex + 1} / ${entries.size}" else ""
            val primaryTitle = when {
                !showTitle -> ""
                entry.title.isNotBlank() -> entry.title
                sourceLabel.isNotBlank() -> sourceLabel
                else -> slot.name.ifBlank { "Worship Chat" }
            }
            val secondaryText = when {
                showTitle && entry.subtitle.isNotBlank() && counter.isNotBlank() -> "${entry.subtitle} • $counter"
                showTitle && entry.subtitle.isNotBlank() -> entry.subtitle
                counter.isNotBlank() -> counter
                else -> ""
            }

            if (primaryTitle.isEmpty() && secondaryText.isEmpty() && !showControls) {
                views.setViewVisibility(R.id.widget_footer, View.GONE)
            } else {
                views.setViewVisibility(R.id.widget_footer, View.VISIBLE)
                views.setTextViewText(R.id.widget_title, primaryTitle)
                views.setViewVisibility(
                    R.id.widget_title,
                    if (primaryTitle.isNotEmpty()) View.VISIBLE else View.GONE
                )
                views.setTextViewText(R.id.widget_subtitle, secondaryText)
                views.setTextColor(R.id.widget_subtitle, parseAccentColor(slot.accentColorHex, Color.parseColor("#FFD700")))
                views.setViewVisibility(
                    R.id.widget_subtitle,
                    if (secondaryText.isNotEmpty()) View.VISIBLE else View.GONE
                )
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        fun extractVideoFrameToFile(videoPath: String, outputPath: String): String? {
            if (videoPath.isBlank() || !File(videoPath).exists()) return null
            val retriever = MediaMetadataRetriever()
            return try {
                retriever.setDataSource(videoPath)
                var frame = retriever.getFrameAtTime(1_000_000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: retriever.getFrameAtTime(0L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: return null
                val maxSide = maxOf(frame.width, frame.height)
                if (maxSide > MAX_WIDGET_BITMAP_EDGE) {
                    val ratio = MAX_WIDGET_BITMAP_EDGE.toFloat() / maxSide.toFloat()
                    val w = maxOf(1, (frame.width * ratio).toInt())
                    val h = maxOf(1, (frame.height * ratio).toInt())
                    val scaled = Bitmap.createScaledBitmap(frame, w, h, true)
                    if (scaled != frame) {
                        frame.recycle()
                        frame = scaled
                    }
                }
                val outFile = File(outputPath)
                outFile.parentFile?.mkdirs()
                java.io.FileOutputStream(outFile).use { fos ->
                    frame.compress(Bitmap.CompressFormat.JPEG, 90, fos)
                }
                frame.recycle()
                if (outFile.exists() && outFile.length() > 0) outFile.absolutePath else null
            } catch (e: Exception) {
                android.util.Log.e("WorshipPhotoWidget", "Video thumbnail extraction failed: $e")
                null
            } finally {
                try {
                    retriever.release()
                } catch (_: Exception) {}
            }
        }

        private fun decodeRoundedVideoFrameBitmap(
            videoPath: String,
            cornerRadiusDp: Float = 20f
        ): Bitmap? {
            if (videoPath.isBlank() || !File(videoPath).exists()) return null
            val retriever = MediaMetadataRetriever()
            return try {
                retriever.setDataSource(videoPath)
                val frame = retriever.getFrameAtTime(1_000_000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: retriever.getFrameAtTime(0L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: return null
                roundAndScaleBitmap(frame, cornerRadiusDp = cornerRadiusDp)
            } catch (e: Exception) {
                android.util.Log.e("WorshipPhotoWidget", "Video frame decode failed: $e")
                null
            } finally {
                try {
                    retriever.release()
                } catch (_: Exception) {}
            }
        }

        private fun roundAndScaleBitmap(
            initialBitmap: Bitmap,
            cornerRadiusDp: Float = 20f
        ): Bitmap {
            var decoded = initialBitmap
            val maxSide = maxOf(decoded.width, decoded.height)
            if (maxSide > MAX_WIDGET_BITMAP_EDGE) {
                val ratio = MAX_WIDGET_BITMAP_EDGE.toFloat() / maxSide.toFloat()
                val w = maxOf(1, (decoded.width * ratio).toInt())
                val h = maxOf(1, (decoded.height * ratio).toInt())
                val scaled = Bitmap.createScaledBitmap(decoded, w, h, true)
                if (scaled != decoded) {
                    decoded.recycle()
                    decoded = scaled
                }
            }

            while (decoded.byteCount > MAX_BINDER_BITMAP_BYTES && minOf(decoded.width, decoded.height) > 96) {
                val w = maxOf(1, (decoded.width * 0.85f).toInt())
                val h = maxOf(1, (decoded.height * 0.85f).toInt())
                val shrunk = Bitmap.createScaledBitmap(decoded, w, h, true)
                decoded.recycle()
                decoded = shrunk
            }

            val baseRadius = (minOf(decoded.width, decoded.height) * 0.055f).coerceIn(18f, 44f)
            val cornerPx = if (cornerRadiusDp <= 0.5f) {
                0f
            } else {
                (baseRadius * (cornerRadiusDp / 20f)).coerceIn(2f, 80f)
            }
            val out = Bitmap.createBitmap(decoded.width, decoded.height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(out)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            val rect = RectF(0f, 0f, decoded.width.toFloat(), decoded.height.toFloat())
            canvas.drawRoundRect(rect, cornerPx, cornerPx, paint)
            paint.xfermode = android.graphics.PorterDuffXfermode(android.graphics.PorterDuff.Mode.SRC_IN)
            canvas.drawBitmap(decoded, 0f, 0f, paint)
            decoded.recycle()
            return out
        }

        fun decodeRoundedBitmap(
            path: String,
            cornerRadiusDp: Float = 20f
        ): Bitmap? {
            return try {
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(path, bounds)
                if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null

                var sampleSize = 1
                while (maxOf(bounds.outWidth / sampleSize, bounds.outHeight / sampleSize) > MAX_WIDGET_BITMAP_EDGE * 2) {
                    sampleSize *= 2
                }

                val opts = BitmapFactory.Options().apply {
                    inSampleSize = sampleSize
                    inPreferredConfig = Bitmap.Config.ARGB_8888
                }
                var decoded = BitmapFactory.decodeFile(path, opts) ?: return null

                val rotationDegrees = readExifRotation(path)
                if (rotationDegrees != 0f) {
                    val matrix = Matrix().apply { postRotate(rotationDegrees) }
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
                        decoded = rotated
                    }
                }

                roundAndScaleBitmap(decoded, cornerRadiusDp = cornerRadiusDp)
            } catch (e: Exception) {
                android.util.Log.e("WorshipPhotoWidget", "Bitmap decode failed: $e")
                null
            }
        }

        private fun readExifRotation(path: String): Float {
            return try {
                val exif = ExifInterface(path)
                when (exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                    ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                    ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                    ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                    else -> 0f
                }
            } catch (_: Exception) {
                0f
            }
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        updateAllWidgets(context, allowIntervalAdvance = true)
        onWidgetsChangedListener?.invoke()
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        handleDeletedWidgets(context, appWidgetIds, isVideo = false)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val appWidgetId = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        )
        when (intent.action) {
            ACTION_NEXT_PHOTO -> advanceAndRedraw(context, appWidgetId = appWidgetId)
            ACTION_PREV_PHOTO -> previousAndRedraw(context, appWidgetId = appWidgetId)
            ACTION_SHUFFLE_PHOTO -> shuffleAndRedraw(context, appWidgetId = appWidgetId)
            ACTION_WIDGET_PINNED -> {
                val slotId = intent.getStringExtra(EXTRA_PIN_SLOT_ID).orEmpty()
                if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID && slotId.isNotBlank()) {
                    bindAppWidgetToSlot(context, appWidgetId, slotId)
                }
            }
        }
    }
}
