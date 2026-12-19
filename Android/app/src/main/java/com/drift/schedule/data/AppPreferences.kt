package com.drift.schedule.data

import android.content.Context
import android.content.SharedPreferences

class AppPreferences(context: Context) {

    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    var liquidGlassEnabled: Boolean
        get() = prefs.getBoolean(KEY_LIQUID_GLASS_ENABLED, true)
        set(value) = prefs.edit().putBoolean(KEY_LIQUID_GLASS_ENABLED, value).apply()

    /**
     * Null means auto-detect from school semester / JSON.
     * Non-null (YYYY-MM-DD Monday) means user manually pinned the semester start date.
     */
    var manualSemesterStartOverride: String?
        get() = prefs.getString(KEY_MANUAL_START_OVERRIDE, null)?.takeIf { it.isNotBlank() }
        set(value) {
            val editor = prefs.edit()
            if (value.isNullOrBlank()) {
                editor.remove(KEY_MANUAL_START_OVERRIDE)
            } else {
                editor.putString(KEY_MANUAL_START_OVERRIDE, value.trim())
            }
            editor.apply()
        }

    var lastAutoSyncMillis: Long
        get() = prefs.getLong(KEY_LAST_AUTO_SYNC_MILLIS, 0L)
        set(value) = prefs.edit().putLong(KEY_LAST_AUTO_SYNC_MILLIS, value).apply()

    var remoteJsonUrl: String
        get() = prefs.getString(KEY_REMOTE_JSON_URL, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_REMOTE_JSON_URL, value.trim()).apply()

    var shareApiBaseUrl: String
        get() = ScheduleShareClient.resolveBaseUrl(prefs.getString(KEY_SHARE_API_BASE_URL, SHARE_API_BASE_URL).orEmpty())
        set(value) = prefs.edit().putString(KEY_SHARE_API_BASE_URL, ScheduleShareClient.resolveBaseUrl(value)).apply()

    var autoShareMyScheduleEnabled: Boolean
        get() = prefs.getBoolean(KEY_AUTO_SHARE_MY_SCHEDULE, false)
        set(value) = prefs.edit().putBoolean(KEY_AUTO_SHARE_MY_SCHEDULE, value).apply()

    var partnerSyncId: String
        get() = prefs.getString(KEY_PARTNER_SYNC_ID, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_PARTNER_SYNC_ID, value.trim().uppercase()).apply()

    var partnerUpdatedAt: Long
        get() = prefs.getLong(KEY_PARTNER_UPDATED_AT, 0L)
        set(value) = prefs.edit().putLong(KEY_PARTNER_UPDATED_AT, value).apply()

    var partnerShareStopped: Boolean
        get() = prefs.getBoolean(KEY_PARTNER_SHARE_STOPPED, false)
        set(value) = prefs.edit().putBoolean(KEY_PARTNER_SHARE_STOPPED, value).apply()

    var partnerBidirectionalShare: Boolean
        get() = prefs.getBoolean(KEY_PARTNER_BIDIRECTIONAL_SHARE, true)
        set(value) = prefs.edit().putBoolean(KEY_PARTNER_BIDIRECTIONAL_SHARE, value).apply()

    var partnerNickname: String
        get() = prefs.getString(KEY_PARTNER_NICKNAME, "搭").orEmpty().trim().ifBlank { "搭" }
        set(value) = prefs.edit().putString(KEY_PARTNER_NICKNAME, value.trim().take(6).ifBlank { "搭" }).apply()

    /** "self" | "overlay" | "partner" */
    var scheduleViewMode: String
        get() = prefs.getString(KEY_SCHEDULE_VIEW_MODE, "self").orEmpty().ifBlank { "self" }
        set(value) = prefs.edit().putString(KEY_SCHEDULE_VIEW_MODE, value).apply()

    fun clearPartnerSubscription() {
        prefs.edit()
            .remove(KEY_PARTNER_SYNC_ID)
            .remove(KEY_PARTNER_UPDATED_AT)
            .putBoolean(KEY_PARTNER_SHARE_STOPPED, false)
            .apply()
    }

    var widgetBgDimAlpha: Float
        get() = prefs.getFloat(KEY_WIDGET_BG_DIM_ALPHA, 0.38f).coerceIn(0f, 0.78f)
        set(value) = prefs.edit().putFloat(KEY_WIDGET_BG_DIM_ALPHA, value.coerceIn(0f, 0.78f)).apply()

    var widgetTransparentEnabled: Boolean
        get() = prefs.getBoolean(KEY_WIDGET_TRANSPARENT_ENABLED, true)
        set(value) = prefs.edit().putBoolean(KEY_WIDGET_TRANSPARENT_ENABLED, value).apply()

    /**
     * Widget card background opacity when transparent mode is enabled:
     * 0.0f = crystal-clear full transparent glass, 0.62f = default iOS 26 frosted glass, 1.0f = opaque.
     */
    var widgetBgOpacity: Float
        get() = prefs.getFloat(KEY_WIDGET_BG_OPACITY, 0.62f).coerceIn(0f, 1f)
        set(value) = prefs.edit().putFloat(KEY_WIDGET_BG_OPACITY, value.coerceIn(0f, 1f)).apply()

    var mainBgDimAlpha: Float
        get() = prefs.getFloat(KEY_MAIN_BG_DIM_ALPHA, 0.25f).coerceIn(0f, 0.78f)
        set(value) = prefs.edit().putFloat(KEY_MAIN_BG_DIM_ALPHA, value.coerceIn(0f, 0.78f)).apply()

    var mainBgBlurRadius: Float
        get() = prefs.getFloat(KEY_MAIN_BG_BLUR_RADIUS, 0f).coerceIn(0f, 25f)
        set(value) = prefs.edit().putFloat(KEY_MAIN_BG_BLUR_RADIUS, value.coerceIn(0f, 25f)).apply()

    var autoMuteEnabled: Boolean
        get() = prefs.getBoolean(KEY_AUTO_MUTE_ENABLED, false)
        set(value) = prefs.edit().putBoolean(KEY_AUTO_MUTE_ENABLED, value).apply()

    var ongoingStatusNotificationEnabled: Boolean
        get() = prefs.getBoolean(KEY_ONGOING_STATUS_ENABLED, false)
        set(value) = prefs.edit().putBoolean(KEY_ONGOING_STATUS_ENABLED, value).apply()

    var courseColorThemeKey: String
        get() = prefs.getString(KEY_COURSE_COLOR_THEME, "classic").orEmpty().ifBlank { "classic" }
        set(value) = prefs.edit().putString(KEY_COURSE_COLOR_THEME, value).apply()

    var isMutedByApp: Boolean
        get() = prefs.getBoolean(KEY_IS_MUTED_BY_APP, false)
        set(value) = prefs.edit().putBoolean(KEY_IS_MUTED_BY_APP, value).apply()

    var prevRingerMode: Int
        get() = prefs.getInt(KEY_PREV_RINGER_MODE, -1)
        set(value) = prefs.edit().putInt(KEY_PREV_RINGER_MODE, value).apply()

    var prevRingVolume: Int
        get() = prefs.getInt(KEY_PREV_RING_VOLUME, -1)
        set(value) = prefs.edit().putInt(KEY_PREV_RING_VOLUME, value).apply()

    var prevNotificationVolume: Int
        get() = prefs.getInt(KEY_PREV_NOTIF_VOLUME, -1)
        set(value) = prefs.edit().putInt(KEY_PREV_NOTIF_VOLUME, value).apply()

    var utilityLowAlertEnabled: Boolean
        get() = prefs.getBoolean(KEY_UTILITY_LOW_ALERT_ENABLED, true)
        set(value) = prefs.edit().putBoolean(KEY_UTILITY_LOW_ALERT_ENABLED, value).apply()

    var utilityLowThreshold: Float
        get() = prefs.getFloat(KEY_UTILITY_LOW_THRESHOLD, 10f).coerceIn(1f, 100f)
        set(value) = prefs.edit().putFloat(KEY_UTILITY_LOW_THRESHOLD, value.coerceIn(1f, 100f)).apply()

    var utilityWaterLowThreshold: Float
        get() = prefs.getFloat(KEY_UTILITY_WATER_LOW_THRESHOLD, 3.0f).coerceIn(0.5f, 20f)
        set(value) = prefs.edit().putFloat(KEY_UTILITY_WATER_LOW_THRESHOLD, value.coerceIn(0.5f, 20f)).apply()

    var lastUtilityAlertMillis: Long
        get() = prefs.getLong(KEY_LAST_UTILITY_ALERT_MILLIS, 0L)
        set(value) = prefs.edit().putLong(KEY_LAST_UTILITY_ALERT_MILLIS, value).apply()

    var customDormLabel: String
        get() = prefs.getString(KEY_CUSTOM_DORM_LABEL, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_CUSTOM_DORM_LABEL, value.trim()).apply()

    var selectedDormRoomId: String
        get() = prefs.getString(KEY_SELECTED_DORM_ROOM_ID, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_SELECTED_DORM_ROOM_ID, value.trim()).apply()

    var examReminderEnabled: Boolean
        get() = prefs.getBoolean(KEY_EXAM_REMINDER_ENABLED, true)
        set(value) = prefs.edit().putBoolean(KEY_EXAM_REMINDER_ENABLED, value).apply()

    var classReminderEnabled: Boolean
        get() = prefs.getBoolean(KEY_CLASS_REMINDER_ENABLED, true)
        set(value) = prefs.edit().putBoolean(KEY_CLASS_REMINDER_ENABLED, value).apply()

    var classReminderLeadMinutes: Int
        get() = prefs.getInt(KEY_CLASS_REMINDER_LEAD_MINUTES, 15).coerceIn(5, 60)
        set(value) = prefs.edit().putInt(KEY_CLASS_REMINDER_LEAD_MINUTES, value.coerceIn(5, 60)).apply()

    var lastClassReminderKey: String
        get() = prefs.getString(KEY_LAST_CLASS_REMINDER_KEY, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_LAST_CLASS_REMINDER_KEY, value).apply()

    var floatingNotificationEnabled: Boolean
        get() = prefs.getBoolean(KEY_FLOATING_NOTIFICATION_ENABLED, false)
        set(value) = prefs.edit().putBoolean(KEY_FLOATING_NOTIFICATION_ENABLED, value).apply()

    var disclaimerAccepted: Boolean
        get() = prefs.getBoolean(KEY_DISCLAIMER_ACCEPTED, false)
        set(value) = prefs.edit().putBoolean(KEY_DISCLAIMER_ACCEPTED, value).apply()

    var ignoredUpdateVersionCode: Int
        get() = prefs.getInt(KEY_IGNORED_UPDATE_VERSION_CODE, 0)
        set(value) = prefs.edit().putInt(KEY_IGNORED_UPDATE_VERSION_CODE, value).apply()

    var gradeAlertEnabled: Boolean
        get() = prefs.getBoolean(KEY_GRADE_ALERT_ENABLED, true)
        set(value) = prefs.edit().putBoolean(KEY_GRADE_ALERT_ENABLED, value).apply()

    var gradeHideScores: Boolean
        get() = prefs.getBoolean(KEY_GRADE_HIDE_SCORES, false)
        set(value) = prefs.edit().putBoolean(KEY_GRADE_HIDE_SCORES, value).apply()

    /** "system" | "light" | "dark" */
    var themeMode: String
        get() = prefs.getString(KEY_THEME_MODE, "system").orEmpty().ifBlank { "system" }
        set(value) = prefs.edit().putString(KEY_THEME_MODE, value).apply()

    var authCacheVersion: Int
        get() = prefs.getInt(KEY_AUTH_CACHE_VERSION, 0)
        set(value) = prefs.edit().putInt(KEY_AUTH_CACHE_VERSION, value).apply()

    /** "" | "pending" | "paired" */
    var partnerPairStatus: String
        get() = prefs.getString(KEY_PARTNER_PAIR_STATUS, "").orEmpty()
        set(value) = prefs.edit().putString(KEY_PARTNER_PAIR_STATUS, value).apply()

    fun getOrCreateDeviceId(): String {
        val existing = prefs.getString(KEY_DEVICE_ID, "").orEmpty().trim()
        if (existing.length >= 16) return existing
        val generated = java.util.UUID.randomUUID().toString().replace("-", "")
        prefs.edit().putString(KEY_DEVICE_ID, generated).apply()
        return generated
    }

    fun clearSyncOverride() {
        prefs.edit()
            .remove(KEY_MANUAL_START_OVERRIDE)
            .remove(KEY_LAST_AUTO_SYNC_MILLIS)
            .apply()
    }

    companion object {
        private const val PREFS_NAME = "drift_schedule_app_prefs"
        private const val KEY_LIQUID_GLASS_ENABLED = "liquid_glass_enabled"
        private const val KEY_MANUAL_START_OVERRIDE = "manual_semester_start_override"
        private const val KEY_LAST_AUTO_SYNC_MILLIS = "last_auto_sync_millis"
        private const val KEY_REMOTE_JSON_URL = "remote_json_url"
        private const val KEY_SHARE_API_BASE_URL = "share_api_base_url"
        private const val KEY_AUTO_SHARE_MY_SCHEDULE = "auto_share_my_schedule"
        private const val KEY_PARTNER_SYNC_ID = "partner_sync_id"
        private const val KEY_PARTNER_UPDATED_AT = "partner_updated_at"
        private const val KEY_PARTNER_SHARE_STOPPED = "partner_share_stopped"
        private const val KEY_PARTNER_BIDIRECTIONAL_SHARE = "partner_bidirectional_share"
        private const val KEY_PARTNER_NICKNAME = "partner_nickname"
        private const val KEY_SCHEDULE_VIEW_MODE = "schedule_view_mode"
        private const val KEY_WIDGET_BG_DIM_ALPHA = "widget_bg_dim_alpha"
        private const val KEY_WIDGET_TRANSPARENT_ENABLED = "widget_transparent_enabled"
        private const val KEY_WIDGET_BG_OPACITY = "widget_bg_opacity"
        private const val KEY_MAIN_BG_DIM_ALPHA = "main_bg_dim_alpha"
        private const val KEY_MAIN_BG_BLUR_RADIUS = "main_bg_blur_radius"
        private const val KEY_UTILITY_WATER_LOW_THRESHOLD = "utility_water_low_threshold"
        private const val KEY_AUTO_MUTE_ENABLED = "auto_mute_enabled"
        private const val KEY_ONGOING_STATUS_ENABLED = "ongoing_status_enabled"
        private const val KEY_COURSE_COLOR_THEME = "course_color_theme"
        private const val KEY_IS_MUTED_BY_APP = "is_muted_by_app"
        private const val KEY_PREV_RINGER_MODE = "prev_ringer_mode"
        private const val KEY_PREV_RING_VOLUME = "prev_ring_volume"
        private const val KEY_PREV_NOTIF_VOLUME = "prev_notif_volume"
        private const val KEY_UTILITY_LOW_ALERT_ENABLED = "utility_low_alert_enabled"
        private const val KEY_UTILITY_LOW_THRESHOLD = "utility_low_threshold"
        private const val KEY_LAST_UTILITY_ALERT_MILLIS = "last_utility_alert_millis"
        private const val KEY_CUSTOM_DORM_LABEL = "custom_dorm_label"
        private const val KEY_SELECTED_DORM_ROOM_ID = "selected_dorm_room_id"
        private const val KEY_EXAM_REMINDER_ENABLED = "exam_reminder_enabled"
        private const val KEY_CLASS_REMINDER_ENABLED = "class_reminder_enabled"
        private const val KEY_CLASS_REMINDER_LEAD_MINUTES = "class_reminder_lead_minutes"
        private const val KEY_LAST_CLASS_REMINDER_KEY = "last_class_reminder_key"
        private const val KEY_FLOATING_NOTIFICATION_ENABLED = "floating_notification_enabled"
        private const val KEY_DISCLAIMER_ACCEPTED = "disclaimer_accepted"
        private const val KEY_IGNORED_UPDATE_VERSION_CODE = "ignored_update_version_code"
        private const val KEY_GRADE_ALERT_ENABLED = "grade_alert_enabled"
        private const val KEY_GRADE_HIDE_SCORES = "grade_hide_scores"
        private const val KEY_THEME_MODE = "theme_mode"
        private const val KEY_AUTH_CACHE_VERSION = "auth_cache_version"
        private const val KEY_DEVICE_ID = "drift_device_id"
        private const val KEY_PARTNER_PAIR_STATUS = "partner_pair_status"

        const val CURRENT_AUTH_CACHE_VERSION = 2
    }
}
