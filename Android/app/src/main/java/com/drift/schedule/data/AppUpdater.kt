package com.drift.schedule.data

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import com.drift.schedule.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.concurrent.TimeUnit

data class UpdateManifest(
    val versionName: String,
    val versionCode: Int,
    val minSupportedVersionCode: Int,
    val changelog: String,
    val apkUrl: String,
    val sha256: String
) {
    val isForced: Boolean
        get() = BuildConfig.VERSION_CODE < minSupportedVersionCode
}

object AppUpdater {

    const val MANIFEST_URL = "https://starbase401.top/updates/android.json"
    const val WEBSITE_URL = "https://starbase401.top"
    private const val UPDATES_SUBDIR = "updates"

    private val checkClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(5, TimeUnit.SECONDS)
            .readTimeout(5, TimeUnit.SECONDS)
            .writeTimeout(5, TimeUnit.SECONDS)
            .build()
    }

    private val downloadClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(60, TimeUnit.SECONDS)
            .writeTimeout(15, TimeUnit.SECONDS)
            .build()
    }

    fun updatesDir(context: Context): File = File(context.applicationContext.cacheDir, UPDATES_SUBDIR)

    /** Removes any leftover APK / temp files in cacheDir/updates/ on app startup. */
    fun cleanupOldUpdates(context: Context) {
        runCatching {
            val dir = updatesDir(context)
            if (dir.exists() && dir.isDirectory) {
                dir.listFiles()?.forEach { it.delete() }
            }
        }
    }

    /**
     * Checks `MANIFEST_URL` for a newer version.
     * Returns `Result.success(manifest)` when `versionCode > BuildConfig.VERSION_CODE`,
     * `Result.success(null)` when already up to date, or `Result.failure` on error.
     */
    suspend fun checkForUpdate(): Result<UpdateManifest?> = withContext(Dispatchers.IO) {
        runCatching {
            val req = Request.Builder()
                .url(MANIFEST_URL)
                .header("Accept", "application/json")
                .header("Cache-Control", "no-cache")
                .get()
                .build()
            checkClient.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) {
                    throw IllegalStateException("检查更新失败（HTTP ${resp.code}）")
                }
                val body = resp.body?.string().orEmpty()
                val json = JSONObject(body)
                val versionName = json.optString("versionName", "").trim()
                val versionCode = json.optInt("versionCode", 0)
                val minSupported = json.optInt("minSupportedVersionCode", 0)
                val changelog = json.optString("changelog", "").trim()
                val apkUrl = json.optString("apkUrl", "").trim()
                val sha256 = json.optString("sha256", "").trim().lowercase()

                if (versionCode <= 0 || apkUrl.isBlank()) {
                    throw IllegalStateException("更新清单格式无效")
                }
                if (versionCode > BuildConfig.VERSION_CODE) {
                    UpdateManifest(
                        versionName = versionName.ifBlank { versionCode.toString() },
                        versionCode = versionCode,
                        minSupportedVersionCode = minSupported,
                        changelog = changelog,
                        apkUrl = apkUrl,
                        sha256 = sha256
                    )
                } else {
                    null
                }
            }
        }
    }

    /**
     * Downloads the APK to `cacheDir/updates/` as `.tmp`, computes SHA-256 on the fly,
     * verifies against `manifest.sha256`, and atomically renames to `.apk`.
     */
    suspend fun downloadAndVerify(
        context: Context,
        manifest: UpdateManifest,
        onProgress: (Int) -> Unit
    ): Result<File> = withContext(Dispatchers.IO) {
        val dir = updatesDir(context).apply { if (!exists()) mkdirs() }
        val tmpFile = File(dir, "drift_update_${manifest.versionCode}.tmp")
        val finalFile = File(dir, "drift_update_${manifest.versionCode}.apk")
        tmpFile.delete()
        finalFile.delete()

        runCatching {
            val req = Request.Builder().url(manifest.apkUrl).get().build()
            downloadClient.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) {
                    throw IllegalStateException("下载安装包失败（HTTP ${resp.code}）")
                }
                val body = resp.body ?: throw IllegalStateException("安装包响应为空")
                val totalBytes = body.contentLength()
                val digest = MessageDigest.getInstance("SHA-256")
                val buf = ByteArray(16 * 1024)
                var downloaded = 0L
                var lastReportedPct = -1

                body.byteStream().use { input ->
                    FileOutputStream(tmpFile).use { output ->
                        while (true) {
                            val read = input.read(buf)
                            if (read <= 0) break
                            output.write(buf, 0, read)
                            digest.update(buf, 0, read)
                            downloaded += read
                            if (totalBytes > 0L) {
                                val pct = ((downloaded * 100L) / totalBytes).toInt().coerceIn(0, 100)
                                if (pct != lastReportedPct) {
                                    lastReportedPct = pct
                                    onProgress(pct)
                                }
                            }
                        }
                        output.flush()
                    }
                }

                val actualSha = digest.digest().joinToString("") { "%02x".format(it) }
                if (manifest.sha256.isNotBlank() && !actualSha.equals(manifest.sha256, ignoreCase = true)) {
                    tmpFile.delete()
                    throw IllegalStateException("安装包完整性校验失败（SHA-256 不匹配）")
                }

                if (!tmpFile.renameTo(finalFile)) {
                    tmpFile.copyTo(finalFile, overwrite = true)
                    tmpFile.delete()
                }
                onProgress(100)
                finalFile
            }
        }.onFailure {
            tmpFile.delete()
            finalFile.delete()
        }
    }

    fun canRequestPackageInstalls(context: Context): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            context.applicationContext.packageManager.canRequestPackageInstalls()
    }

    fun openInstallPermissionSettings(context: Context) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}")
            ).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            runCatching { context.startActivity(intent) }
        }
    }

    fun installApk(context: Context, apkFile: File): Boolean {
        return runCatching {
            val uri = FileProvider.getUriForFile(
                context.applicationContext,
                "${context.packageName}.fileprovider",
                apkFile
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            true
        }.getOrDefault(false)
    }

    fun openOfficialWebsite(context: Context) {
        runCatching {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(WEBSITE_URL)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
        }
    }
}
