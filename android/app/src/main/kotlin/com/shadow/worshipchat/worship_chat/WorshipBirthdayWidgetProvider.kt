package com.shadow.worshipchat

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Calendar
import java.util.concurrent.TimeUnit

class WorshipBirthdayWidgetProvider : AppWidgetProvider() {

    companion object {
        const val KEY_BDAY_BINDINGS_JSON = "birthday_appwidget_bindings_json"
        const val ACTION_BDAY_NEXT = "com.shadow.worshipchat.WIDGET_BDAY_NEXT"
        const val ACTION_BDAY_PREV = "com.shadow.worshipchat.WIDGET_BDAY_PREV"
        const val ACTION_BDAY_PINNED = "com.shadow.worshipchat.WIDGET_BDAY_PINNED"

        private data class BirthdayEntry(
            val id: String,
            val celebrantName: String,
            val title: String,
            val month: Int,
            val day: Int,
            val year: Int,
            val isRecurring: Boolean,
            val daysUntil: Int,
            val groupId: String,
            val groupName: String,
            val avatarPath: String
        )

        private data class BirthdaySlot(
            val slotId: String,
            val name: String,
            val entries: List<BirthdayEntry>,
            val currentIndex: Int,
            val showTitle: Boolean,
            val showCounter: Boolean = true,
            val showControls: Boolean = true,
            val showUpcomingList: Boolean,
            val themePreset: String = "obsidian",
            val accentColorHex: String = "#FFFF2D78",
            val cornerRadius: Float = 20f,
            val borderWidth: Float = 1.2f,
            val backgroundOpacity: Float = 1.0f,
            val tapAction: String = "open_birthdays"
        )

        fun getInstalledCount(context: Context): Int {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(
                ComponentName(context, WorshipBirthdayWidgetProvider::class.java)
            )
            return ids.size
        }

        fun getStatusSnapshot(context: Context): Map<String, Any> {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(
                ComponentName(context, WorshipBirthdayWidgetProvider::class.java)
            )
            val prefs = context.getSharedPreferences(
                WorshipPhotoWidgetProvider.PREFS_NAME,
                Context.MODE_PRIVATE
            )
            val bindings = loadBindings(prefs)
            val installedSet = ids.toSet()
            val out = mutableMapOf<String, String>()
            bindings.forEach { (appId, sid) ->
                if (installedSet.contains(appId) && sid.isNotBlank()) {
                    out[appId.toString()] = sid
                }
            }
            return mapOf(
                "birthdayInstalledCount" to ids.size,
                "birthdayBindings" to out
            )
        }

        fun bindAppWidgetToSlot(context: Context, appWidgetId: Int, slotId: String) {
            if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID || slotId.isBlank()) return
            val prefs = context.getSharedPreferences(
                WorshipPhotoWidgetProvider.PREFS_NAME,
                Context.MODE_PRIVATE
            )
            val bindings = loadBindings(prefs).toMutableMap()
            bindings[appWidgetId] = slotId.trim()
            saveBindings(prefs, bindings)
            updateAllWidgets(context)
            WorshipPhotoWidgetProvider.onWidgetsChangedListener?.invoke()
        }

        fun stepAndRedraw(
            context: Context,
            appWidgetId: Int,
            delta: Int
        ) {
            val prefs = context.getSharedPreferences(
                WorshipPhotoWidgetProvider.PREFS_NAME,
                Context.MODE_PRIVATE
            )
            val rawSlots = prefs.getString(WorshipPhotoWidgetProvider.KEY_SLOTS_JSON, null)
                ?: return
            try {
                val arr = JSONArray(rawSlots)
                val bindings = loadBindings(prefs)
                val targetSlotId = if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                    bindings[appWidgetId]
                } else {
                    null
                }

                var targetIdx = -1
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    if (obj.optString("kind", "media") != "birthday") continue
                    val sid = obj.optString("slotId")
                    if (targetIdx == -1 || sid == targetSlotId) {
                        targetIdx = i
                        if (sid == targetSlotId) break
                    }
                }
                if (targetIdx == -1) return

                val slotObj = arr.optJSONObject(targetIdx) ?: return
                val bdays = slotObj.optJSONArray("birthdays") ?: JSONArray()
                var todayCount = 0
                for (j in 0 until bdays.length()) {
                    val bObj = bdays.optJSONObject(j) ?: continue
                    val month = bObj.optInt("month", 1)
                    val day = bObj.optInt("day", 1)
                    val year = bObj.optInt("year", Calendar.getInstance().get(Calendar.YEAR))
                    val isRecurring = bObj.optBoolean("isRecurring", true)
                    if (computeDaysUntil(month, day, year, isRecurring) == 0) {
                        todayCount++
                    }
                }
                if (todayCount <= 1) return

                val current = slotObj.optInt("currentIndex", 0)
                val next = ((current + delta) % todayCount + todayCount) % todayCount
                slotObj.put("currentIndex", next)
                arr.put(targetIdx, slotObj)
                prefs.edit()
                    .putString(WorshipPhotoWidgetProvider.KEY_SLOTS_JSON, arr.toString())
                    .apply()
                updateAllWidgets(context)
            } catch (e: Exception) {
                android.util.Log.e("WorshipBdayWidget", "stepAndRedraw failed: $e")
            }
        }

        fun updateAllWidgets(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(
                ComponentName(context, WorshipBirthdayWidgetProvider::class.java)
            )
            if (ids.isEmpty()) return

            val prefs = context.getSharedPreferences(
                WorshipPhotoWidgetProvider.PREFS_NAME,
                Context.MODE_PRIVATE
            )
            val slots = loadBirthdaySlots(prefs)
            val bindings = loadBindings(prefs).toMutableMap()
            val installedSet = ids.toSet()
            var bindingsDirty = false
            val staleKeys = bindings.keys.filter { !installedSet.contains(it) }
            for (k in staleKeys) {
                bindings.remove(k)
                bindingsDirty = true
            }

            if (slots.isNotEmpty()) {
                for (id in ids.sorted()) {
                    val existing = bindings[id]
                    if (existing == null || slots.none { it.slotId == existing }) {
                        val boundSet = bindings.values.toSet()
                        val chosen = slots.firstOrNull { !boundSet.contains(it.slotId) }
                            ?: slots.first()
                        bindings[id] = chosen.slotId
                        bindingsDirty = true
                    }
                }
            }

            if (bindingsDirty) {
                saveBindings(prefs, bindings)
            }

            val slotMap = slots.associateBy { it.slotId }
            for (appWidgetId in ids) {
                val boundId = bindings[appWidgetId]
                val slot = (if (boundId != null) slotMap[boundId] else null)
                    ?: slots.firstOrNull()
                updateSingleWidget(context, mgr, appWidgetId, slot)
            }
        }

        private fun computeDaysUntil(
            month: Int,
            day: Int,
            year: Int,
            isRecurring: Boolean
        ): Int {
            val today = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            val safeMonth = (month.coerceIn(1, 12) - 1)
            val target = Calendar.getInstance().apply {
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                if (!isRecurring && year > 0) {
                    set(Calendar.YEAR, year)
                } else {
                    set(Calendar.YEAR, today.get(Calendar.YEAR))
                }
                set(Calendar.MONTH, safeMonth)
                val maxDay = getActualMaximum(Calendar.DAY_OF_MONTH)
                set(Calendar.DAY_OF_MONTH, day.coerceIn(1, maxDay))
            }
            if (isRecurring && target.before(today)) {
                target.add(Calendar.YEAR, 1)
            }
            val diffMs = target.timeInMillis - today.timeInMillis
            return TimeUnit.MILLISECONDS.toDays(diffMs).toInt()
        }

        private fun formatMonthDay(month: Int, day: Int): String {
            val names = arrayOf(
                "Jan", "Feb", "Mar", "Apr", "May", "Jun",
                "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
            )
            val m = names[(month.coerceIn(1, 12)) - 1]
            return "$m $day"
        }

        private fun countdownLabel(daysUntil: Int): String = when {
            daysUntil == 0 -> "TODAY 🎂"
            daysUntil == 1 -> "TOMORROW"
            daysUntil > 1 -> "IN $daysUntil DAYS"
            else -> "RECENT"
        }

        private fun shortCountdown(daysUntil: Int): String = when {
            daysUntil == 0 -> "Today 🎂"
            daysUntil == 1 -> "Tomorrow"
            daysUntil > 1 -> "${daysUntil}d"
            else -> ""
        }

        private fun loadBirthdaySlots(prefs: android.content.SharedPreferences): List<BirthdaySlot> {
            val raw = prefs.getString(WorshipPhotoWidgetProvider.KEY_SLOTS_JSON, null)
                ?: return emptyList()
            val out = mutableListOf<BirthdaySlot>()
            try {
                val arr = JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    if (obj.optString("kind", "media") != "birthday") continue
                    val slotId = obj.optString("slotId").trim()
                    if (slotId.isEmpty()) continue
                    val name = obj.optString("name", "Birthdays").trim().ifEmpty { "Birthdays" }
                    val showTitle = obj.optBoolean("showTitle", true)
                    val showCounter = obj.optBoolean("showCounter", true)
                    val showControls = obj.optBoolean("showControls", true)
                    val showUpcoming = obj.optBoolean("showUpcomingList", true)
                    val themePreset = obj.optString("themePreset", "obsidian").trim().lowercase().ifEmpty { "obsidian" }
                    val accentColorHex = obj.optString("accentColorHex", "#FFFF2D78").trim().ifEmpty { "#FFFF2D78" }
                    val cornerRadius = obj.optDouble("cornerRadius", 20.0).toFloat().coerceIn(0f, 36f)
                    val borderWidth = obj.optDouble("borderWidth", 1.2).toFloat().coerceIn(0f, 4f)
                    val backgroundOpacity = obj.optDouble("backgroundOpacity", 1.0).toFloat().coerceIn(0.25f, 1.0f)
                    val tapAction = obj.optString("tapAction", "open_birthdays").trim().lowercase().ifEmpty { "open_birthdays" }
                    val rawEntries = obj.optJSONArray("birthdays") ?: JSONArray()
                    val parsedEntries = mutableListOf<BirthdayEntry>()
                    for (j in 0 until rawEntries.length()) {
                        val bObj = rawEntries.optJSONObject(j) ?: continue
                        val month = bObj.optInt("month", 1)
                        val day = bObj.optInt("day", 1)
                        val year = bObj.optInt("year", Calendar.getInstance().get(Calendar.YEAR))
                        val isRecurring = bObj.optBoolean("isRecurring", true)
                        val dynamicDays = computeDaysUntil(month, day, year, isRecurring)
                        parsedEntries.add(
                            BirthdayEntry(
                                id = bObj.optString("id"),
                                celebrantName = bObj.optString("celebrantName")
                                    .ifBlank { bObj.optString("title") },
                                title = bObj.optString("title"),
                                month = month,
                                day = day,
                                year = year,
                                isRecurring = isRecurring,
                                daysUntil = dynamicDays,
                                groupId = bObj.optString("groupId"),
                                groupName = bObj.optString("groupName"),
                                avatarPath = bObj.optString("avatarPath")
                            )
                        )
                    }
                    val sorted = parsedEntries
                        .filter { it.daysUntil >= 0 }
                        .ifEmpty { parsedEntries }
                        .sortedBy { it.daysUntil }
                    val rawIdx = obj.optInt("currentIndex", 0)
                    val safeIdx = if (sorted.isEmpty()) 0 else ((rawIdx % sorted.size) + sorted.size) % sorted.size
                    out.add(
                        BirthdaySlot(
                            slotId = slotId,
                            name = name,
                            entries = sorted,
                            currentIndex = safeIdx,
                            showTitle = showTitle,
                            showCounter = showCounter,
                            showControls = showControls,
                            showUpcomingList = showUpcoming,
                            themePreset = themePreset,
                            accentColorHex = accentColorHex,
                            cornerRadius = cornerRadius,
                            borderWidth = borderWidth,
                            backgroundOpacity = backgroundOpacity,
                            tapAction = tapAction
                        )
                    )
                }
            } catch (e: Exception) {
                android.util.Log.e("WorshipBdayWidget", "Failed to parse birthday slots: $e")
            }
            return out
        }

        private fun loadBindings(prefs: android.content.SharedPreferences): Map<Int, String> {
            val raw = prefs.getString(KEY_BDAY_BINDINGS_JSON, null) ?: return emptyMap()
            val out = mutableMapOf<Int, String>()
            try {
                val obj = JSONObject(raw)
                val keys = obj.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    val appId = key.toIntOrNull()
                    val sid = obj.optString(key).trim()
                    if (appId != null && sid.isNotEmpty()) out[appId] = sid
                }
            } catch (_: Exception) {}
            return out
        }

        private fun saveBindings(
            prefs: android.content.SharedPreferences,
            bindings: Map<Int, String>
        ) {
            val obj = JSONObject()
            bindings.forEach { (appId, sid) -> obj.put(appId.toString(), sid) }
            prefs.edit().putString(KEY_BDAY_BINDINGS_JSON, obj.toString()).apply()
        }

        private fun bindBroadcastControl(
            context: Context,
            views: RemoteViews,
            viewId: Int,
            actionName: String,
            appWidgetId: Int,
            requestCode: Int
        ) {
            val intent = Intent(context, WorshipBirthdayWidgetProvider::class.java).apply {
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

        private fun updateSingleWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            slot: BirthdaySlot?
        ) {
            val views = RemoteViews(context.packageName, R.layout.worship_birthday_widget)
            views.setImageViewBitmap(
                R.id.widget_bday_card_bg,
                WorshipPhotoWidgetProvider.createRoundedCardBackgroundBitmap(
                    widthPx = 380,
                    heightPx = 280,
                    themePreset = slot?.themePreset ?: "obsidian",
                    accentColorHex = slot?.accentColorHex ?: "#FFFF2D78",
                    cornerRadiusDp = slot?.cornerRadius ?: 20f,
                    borderWidthDp = slot?.borderWidth ?: 1.2f,
                    backgroundOpacity = slot?.backgroundOpacity ?: 1.0f
                )
            )
            bindBroadcastControl(
                context, views, R.id.widget_bday_prev_btn,
                ACTION_BDAY_PREV, appWidgetId, 71_000 + appWidgetId
            )
            bindBroadcastControl(
                context, views, R.id.widget_bday_next_btn,
                ACTION_BDAY_NEXT, appWidgetId, 72_000 + appWidgetId
            )

            val todayEntries = slot?.entries?.filter { it.daysUntil == 0 }.orEmpty()
            if (slot == null || todayEntries.isEmpty()) {
                val tapMode = slot?.tapAction ?: "open_settings"
                when {
                    slot != null && slot.entries.isNotEmpty() && tapMode == "none" -> {
                        bindBroadcastControl(
                            context, views, R.id.widget_bday_root,
                            WorshipPhotoWidgetProvider.ACTION_NOOP, appWidgetId, 75_000 + appWidgetId
                        )
                    }
                    else -> {
                        val openSettings = slot == null || slot.entries.isEmpty() || tapMode == "open_settings"
                        val launchPending = WorshipPhotoWidgetProvider.buildWidgetLaunchPendingIntent(
                            context = context,
                            appWidgetId = appWidgetId,
                            slotId = slot?.slotId.orEmpty(),
                            requestCode = 73_000 + appWidgetId,
                            openSettings = openSettings,
                            openBirthdays = !openSettings
                        )
                        views.setOnClickPendingIntent(R.id.widget_bday_root, launchPending)
                        views.setOnClickPendingIntent(R.id.widget_bday_empty_container, launchPending)
                    }
                }
                views.setTextViewText(R.id.widget_bday_empty_title, "No Birthday Today")
                views.setViewVisibility(R.id.widget_bday_empty_subtitle, View.GONE)
                views.setViewVisibility(R.id.widget_bday_header, View.GONE)
                views.setViewVisibility(R.id.widget_bday_content, View.GONE)
                views.setViewVisibility(R.id.widget_bday_avatar, View.GONE)
                views.setViewVisibility(R.id.widget_bday_upcoming_container, View.GONE)
                views.setViewVisibility(R.id.widget_bday_empty_container, View.VISIBLE)
                appWidgetManager.updateAppWidget(appWidgetId, views)
                return
            }

            val safeIdx = ((slot.currentIndex % todayEntries.size) + todayEntries.size) % todayEntries.size
            val active = todayEntries[safeIdx]

            views.setViewVisibility(R.id.widget_bday_empty_container, View.GONE)
            views.setViewVisibility(R.id.widget_bday_upcoming_container, View.GONE)
            views.setViewVisibility(R.id.widget_bday_avatar, View.VISIBLE)

            when (slot.tapAction) {
                "next_item" -> {
                    bindBroadcastControl(
                        context, views, R.id.widget_bday_root,
                        ACTION_BDAY_NEXT, appWidgetId, 74_000 + appWidgetId
                    )
                }
                "none" -> {
                    bindBroadcastControl(
                        context, views, R.id.widget_bday_root,
                        WorshipPhotoWidgetProvider.ACTION_NOOP, appWidgetId, 75_000 + appWidgetId
                    )
                }
                else -> {
                    val openSettings = slot.tapAction == "open_settings"
                    val openBirthdays = slot.tapAction == "open_birthdays" ||
                        (slot.tapAction == "open_gallery" && active.groupId.isBlank())
                    val launchPending = WorshipPhotoWidgetProvider.buildWidgetLaunchPendingIntent(
                        context = context,
                        appWidgetId = appWidgetId,
                        slotId = slot.slotId,
                        requestCode = 73_000 + appWidgetId,
                        openSettings = openSettings,
                        openBirthdays = openBirthdays,
                        groupId = active.groupId,
                        groupName = active.groupName,
                        title = active.celebrantName
                    )
                    views.setOnClickPendingIntent(R.id.widget_bday_root, launchPending)
                }
            }

            val avatarBitmap = if (active.avatarPath.isNotEmpty() && File(active.avatarPath).exists()) {
                WorshipPhotoWidgetProvider.decodeRoundedBitmap(active.avatarPath, cornerRadiusDp = slot.cornerRadius)
            } else {
                null
            }
            if (avatarBitmap != null) {
                views.setImageViewBitmap(R.id.widget_bday_avatar, avatarBitmap)
            } else {
                views.setImageViewResource(R.id.widget_bday_avatar, R.mipmap.launcher_icon)
            }

            val showControls = slot.showControls && todayEntries.size > 1
            views.setViewVisibility(
                R.id.widget_bday_header,
                if (slot.showTitle || showControls) View.VISIBLE else View.GONE
            )
            views.setTextViewText(R.id.widget_bday_badge, "🎂 Birthday Today")
            val accentColor = WorshipPhotoWidgetProvider.parseAccentColor(
                slot.accentColorHex,
                Color.parseColor("#FFD700")
            )
            views.setTextColor(R.id.widget_bday_badge, accentColor)
            views.setViewVisibility(
                R.id.widget_bday_badge,
                if (slot.showTitle) View.VISIBLE else View.GONE
            )
            views.setViewVisibility(
                R.id.widget_bday_controls,
                if (showControls) View.VISIBLE else View.GONE
            )

            val showCounter = slot.showCounter && todayEntries.size > 1
            if (slot.showTitle || showCounter) {
                views.setViewVisibility(R.id.widget_bday_content, View.VISIBLE)
                views.setTextViewText(R.id.widget_bday_name, active.celebrantName)
                views.setViewVisibility(
                    R.id.widget_bday_name,
                    if (slot.showTitle && active.celebrantName.isNotBlank()) View.VISIBLE else View.GONE
                )
                views.setTextViewText(R.id.widget_bday_date, "🎂 Birthday Today")
                views.setViewVisibility(
                    R.id.widget_bday_date,
                    if (slot.showTitle) View.VISIBLE else View.GONE
                )
                val counterText = if (showCounter) "${safeIdx + 1} / ${todayEntries.size} today" else ""
                views.setTextViewText(R.id.widget_bday_counter, counterText)
                views.setViewVisibility(
                    R.id.widget_bday_counter,
                    if (counterText.isNotEmpty()) View.VISIBLE else View.GONE
                )
            } else {
                views.setViewVisibility(R.id.widget_bday_content, View.GONE)
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        updateAllWidgets(context)
        WorshipPhotoWidgetProvider.onWidgetsChangedListener?.invoke()
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        val prefs = context.getSharedPreferences(
            WorshipPhotoWidgetProvider.PREFS_NAME,
            Context.MODE_PRIVATE
        )
        val bindings = loadBindings(prefs).toMutableMap()
        var changed = false
        for (id in appWidgetIds) {
            if (bindings.remove(id) != null) changed = true
        }
        if (changed) {
            saveBindings(prefs, bindings)
            WorshipPhotoWidgetProvider.onWidgetsChangedListener?.invoke()
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val appWidgetId = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        )
        when (intent.action) {
            ACTION_BDAY_NEXT -> stepAndRedraw(context, appWidgetId, +1)
            ACTION_BDAY_PREV -> stepAndRedraw(context, appWidgetId, -1)
            Intent.ACTION_DATE_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> updateAllWidgets(context)
            ACTION_BDAY_PINNED -> {
                val slotId = intent.getStringExtra(WorshipPhotoWidgetProvider.EXTRA_PIN_SLOT_ID).orEmpty()
                if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID && slotId.isNotBlank()) {
                    bindAppWidgetToSlot(context, appWidgetId, slotId)
                }
            }
        }
    }
}
