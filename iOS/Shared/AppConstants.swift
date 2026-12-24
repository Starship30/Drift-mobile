import Foundation

public enum AppConstants {
    public static let appGroupID = "group.com.drift.schedule"
    public static let urlScheme = "driftschedule"
    public static let feedbackEmail = "rex.zhuang401@gmail.com"
    public static let defaultShareApiBaseUrl = "https://starbase401.top/api/drift"

    public enum StorageFile {
        public static let scheduleCache = "hsnu_schedule_cache.json"
        public static let scheduleOverrides = "schedule_overrides.json"
        public static let customPeriods = "custom_periods.json"
        public static let partnerScheduleCache = "partner_schedule_cache.json"
        public static let courseNotes = "course_notes.json"
        public static let exams = "exams.json"
        public static let grades = "grades.json"
        public static let utility = "utility_cache.json"
        public static let appBackground = "app_schedule_bg.jpg"
        public static let widgetBackground = "widget_custom_bg.jpg"
        public static let userAvatar = "user_avatar.jpg"
        public static let widgetHeartbeat = "widget_heartbeat.json"
    }

    public enum PrefKey {
        public static let liquidGlassEnabled = "liquid_glass_enabled"
        public static let appBgDimAlpha = "app_bg_dim_alpha"
        public static let appBgBlurRadius = "app_bg_blur_radius"
        public static let widgetBgDimAlpha = "widget_bg_dim_alpha"
        public static let widgetTransparentEnabled = "widget_transparent_enabled"
        public static let widgetBgOpacity = "widget_bg_opacity"
        public static let bgBlurRadius = "bg_blur_radius"
        public static let courseColorTheme = "course_color_theme"
        public static let themeMode = "theme_mode"
        public static let manualSemesterStartOverride = "manual_semester_start_override"
        public static let classReminderEnabled = "class_reminder_enabled"
        public static let classReminderMinutes = "class_reminder_minutes"
        public static let examReminderEnabled = "exam_reminder_enabled"
        public static let utilityLowAlertEnabled = "utility_low_alert_enabled"
        public static let utilityLowThreshold = "utility_low_threshold"
        public static let utilityWaterLowThreshold = "utility_water_low_threshold"
        public static let selectedDormRoomId = "selected_dorm_room_id"
        public static let customDormLabel = "custom_dorm_label"
        public static let shareApiBaseUrl = "share_api_base_url"
        public static let shareDeviceId = "share_device_id"
        public static let partnerSyncId = "partner_sync_id"
        public static let partnerUpdatedAt = "partner_updated_at"
        public static let partnerShareStopped = "partner_share_stopped"
        public static let autoShareMySchedule = "auto_share_my_schedule"
        public static let deviceId = "drift_device_id"
        public static let partnerPairStatus = "partner_pair_status"
    }
}
