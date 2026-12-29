package com.drift.schedule

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.drift.schedule.ui.DriftScheduleScreen
import com.drift.schedule.ui.NavTabRequest
import com.drift.schedule.ui.ScheduleViewModel
import com.drift.schedule.ui.theme.DriftScheduleTheme
import java.io.File

class MainActivity : ComponentActivity() {

    private var navRequest by mutableStateOf<NavTabRequest?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        installCrashTrap(applicationContext)
        super.onCreate(savedInstanceState)
        requestHighestRefreshRate()
        enableEdgeToEdge()
        consumeNavIntent(intent)
        setContent {
            val vm: ScheduleViewModel = viewModel()
            val uiState by vm.uiState.collectAsStateWithLifecycle()
            val darkTheme = when (uiState.themeMode) {
                "dark" -> true
                "light" -> false
                else -> isSystemInDarkTheme()
            }
            DriftScheduleTheme(
                darkTheme = darkTheme,
                liquidGlassEnabled = uiState.liquidGlassEnabled
            ) {
                DriftScheduleScreen(
                    viewModel = vm,
                    navRequest = navRequest
                )
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        consumeNavIntent(intent)
    }

    private fun consumeNavIntent(intent: Intent?) {
        val targetTab = intent?.getStringExtra(EXTRA_TARGET_TAB)?.takeIf { it.isNotBlank() } ?: return
        val academicSubTab = intent.getIntExtra(EXTRA_ACADEMIC_SUB_TAB, 0).coerceIn(0, 1)
        navRequest = NavTabRequest(
            tab = targetTab,
            academicSubTab = academicSubTab,
            nonce = System.nanoTime()
        )
    }

    companion object {
        const val ACTION_OPEN_TAB = "com.drift.schedule.action.OPEN_TAB"
        const val EXTRA_TARGET_TAB = "extra_target_tab"
        const val EXTRA_ACADEMIC_SUB_TAB = "extra_academic_sub_tab"
        const val TAB_SCHEDULE = "schedule"
        const val TAB_LIFE = "life"
        const val TAB_ACADEMIC = "academic"
        const val TAB_SETTINGS = "settings"
        private const val CRASH_LOG_FILE = "last_crash_log.txt"
        private const val CRASH_PREFS = "drift_crash_diag_prefs"
        private const val KEY_LAST_EXIT_TS = "last_seen_exit_ts"
        @Volatile
        private var crashTrapInstalled = false

        fun installCrashTrap(appContext: Context) {
            if (crashTrapInstalled) return
            crashTrapInstalled = true
            val prev = Thread.getDefaultUncaughtExceptionHandler()
            Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
                runCatching {
                    val header = buildString {
                        appendLine("App: Drift v${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
                        appendLine("Device: ${Build.MANUFACTURER} ${Build.MODEL} / Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
                        appendLine("Thread: ${thread.name}")
                        appendLine("Error: ${throwable.javaClass.name}: ${throwable.message}")
                        appendLine()
                        append(throwable.stackTraceToString().take(4000))
                    }
                    File(appContext.filesDir, CRASH_LOG_FILE).writeText(header, Charsets.UTF_8)
                }
                prev?.uncaughtException(thread, throwable)
            }
        }

        fun consumeLastCrashLog(appContext: Context): String? {
            val javaCrash = runCatching {
                val f = File(appContext.filesDir, CRASH_LOG_FILE)
                if (!f.exists()) null else {
                    val text = f.readText(Charsets.UTF_8).trim()
                    f.delete()
                    text.takeIf { it.isNotEmpty() }
                }
            }.getOrNull()
            if (javaCrash != null) return javaCrash

            // Android 11+ (API 30+): also surface native RenderThread/HWUI crashes & ANRs
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                return runCatching {
                    val am = appContext.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
                        ?: return null
                    val prefs = appContext.getSharedPreferences(CRASH_PREFS, Context.MODE_PRIVATE)
                    val lastSeenTs = prefs.getLong(KEY_LAST_EXIT_TS, 0L)
                    val exits = am.getHistoricalProcessExitReasons(appContext.packageName, 0, 5)
                    val crashExit = exits.firstOrNull { info ->
                        info.timestamp > lastSeenTs && info.reason in setOf(
                            ApplicationExitInfo.REASON_CRASH,
                            ApplicationExitInfo.REASON_CRASH_NATIVE,
                            ApplicationExitInfo.REASON_ANR,
                            ApplicationExitInfo.REASON_SIGNALED
                        )
                    } ?: return null
                    prefs.edit().putLong(KEY_LAST_EXIT_TS, crashExit.timestamp).apply()
                    val reasonName = when (crashExit.reason) {
                        ApplicationExitInfo.REASON_CRASH -> "REASON_CRASH (Java)"
                        ApplicationExitInfo.REASON_CRASH_NATIVE -> "REASON_CRASH_NATIVE (HWUI/Native)"
                        ApplicationExitInfo.REASON_ANR -> "REASON_ANR (UI Freeze)"
                        ApplicationExitInfo.REASON_SIGNALED -> "REASON_SIGNALED"
                        else -> "REASON_${crashExit.reason}"
                    }
                    val traceSnippet = runCatching {
                        crashExit.traceInputStream?.bufferedReader(Charsets.UTF_8)?.use { reader ->
                            val buf = CharArray(2500)
                            val n = reader.read(buf)
                            if (n > 0) String(buf, 0, n) else null
                        }
                    }.getOrNull()
                    buildString {
                        appendLine("App: Drift v${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
                        appendLine("Device: ${Build.MANUFACTURER} ${Build.MODEL} / Android ${Build.VERSION.RELEASE} (API ${Build.VERSION.SDK_INT})")
                        appendLine("ExitReason: $reasonName (status=${crashExit.status})")
                        if (!crashExit.description.isNullOrBlank()) {
                            appendLine("Description: ${crashExit.description}")
                        }
                        if (!traceSnippet.isNullOrBlank()) {
                            appendLine()
                            append(traceSnippet)
                        }
                    }.trim()
                }.getOrNull()
            }
            return null
        }

        fun createOpenTabIntent(
            context: Context,
            tab: String,
            academicSubTab: Int = 0
        ): Intent {
            return Intent(context, MainActivity::class.java).apply {
                action = ACTION_OPEN_TAB
                data = Uri.parse("drift://tab/$tab/$academicSubTab")
                putExtra(EXTRA_TARGET_TAB, tab)
                putExtra(EXTRA_ACADEMIC_SUB_TAB, academicSubTab)
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
        }
    }

    private fun requestHighestRefreshRate() {
        runCatching {
            val activeDisplay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display
            } else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            } ?: return
            val currentMode = activeDisplay.mode
            val bestMode = activeDisplay.supportedModes
                .filter { it.physicalWidth == currentMode.physicalWidth && it.physicalHeight == currentMode.physicalHeight }
                .maxByOrNull { it.refreshRate }
            if (bestMode != null && bestMode.refreshRate > currentMode.refreshRate) {
                window.attributes = window.attributes.apply {
                    preferredDisplayModeId = bestMode.modeId
                }
            }
        }
    }
}
