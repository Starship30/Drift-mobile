# Drift ProGuard / R8 rules (Release 120fps optimization)
-keepattributes Signature,InnerClasses,EnclosingMethod,RuntimeVisibleAnnotations

# Keep Glance AppWidgets, Receivers, and ActionCallbacks
-keep class com.drift.schedule.widget.** { *; }
-keep class * extends androidx.glance.appwidget.GlanceAppWidget { *; }
-keep class * extends androidx.glance.appwidget.GlanceAppWidgetReceiver { *; }
-keep class * implements androidx.glance.appwidget.action.ActionCallback { *; }

# Keep WorkManager Workers & BroadcastReceivers
-keep class * extends androidx.work.ListenableWorker { public <init>(...); }
-keep class * extends android.content.BroadcastReceiver { *; }

# Keep AndroidX Security Crypto / Tink primitives
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.crypto.tink.**
-dontwarn org.bouncycastle.**
-dontwarn org.conscrypt.**
-dontwarn org.openjsse.**
