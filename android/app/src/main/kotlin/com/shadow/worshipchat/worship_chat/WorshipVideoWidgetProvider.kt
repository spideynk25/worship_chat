package com.shadow.worshipchat

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent

/**
 * Dedicated Android home-screen Single-Video Widget provider.
 * Reuses rounded rendering and slot persistence from [WorshipPhotoWidgetProvider]
 * while keeping video launcher bindings and slot lists separate from photo widgets.
 */
class WorshipVideoWidgetProvider : AppWidgetProvider() {

    companion object {
        fun getInstalledCount(context: Context): Int =
            WorshipPhotoWidgetProvider.getVideoInstalledCount(context)

        fun bindAppWidgetToSlot(context: Context, appWidgetId: Int, slotId: String) {
            WorshipPhotoWidgetProvider.bindAppWidgetToSlot(
                context = context,
                appWidgetId = appWidgetId,
                slotId = slotId,
                isVideo = true
            )
        }

        fun updateAllWidgets(context: Context, allowIntervalAdvance: Boolean = false) {
            WorshipPhotoWidgetProvider.updateAllVideoWidgets(context, allowIntervalAdvance)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        updateAllWidgets(context, allowIntervalAdvance = false)
        WorshipPhotoWidgetProvider.onWidgetsChangedListener?.invoke()
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        WorshipPhotoWidgetProvider.handleDeletedWidgets(
            context = context,
            appWidgetIds = appWidgetIds,
            isVideo = true
        )
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val appWidgetId = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        )
        when (intent.action) {
            WorshipPhotoWidgetProvider.ACTION_NEXT_PHOTO ->
                WorshipPhotoWidgetProvider.advanceAndRedraw(context, appWidgetId = appWidgetId)
            WorshipPhotoWidgetProvider.ACTION_PREV_PHOTO ->
                WorshipPhotoWidgetProvider.previousAndRedraw(context, appWidgetId = appWidgetId)
            WorshipPhotoWidgetProvider.ACTION_SHUFFLE_PHOTO ->
                WorshipPhotoWidgetProvider.shuffleAndRedraw(context, appWidgetId = appWidgetId)
            WorshipPhotoWidgetProvider.ACTION_VIDEO_PINNED -> {
                val slotId = intent.getStringExtra(WorshipPhotoWidgetProvider.EXTRA_PIN_SLOT_ID).orEmpty()
                if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID && slotId.isNotBlank()) {
                    bindAppWidgetToSlot(context, appWidgetId, slotId)
                }
            }
        }
    }
}
