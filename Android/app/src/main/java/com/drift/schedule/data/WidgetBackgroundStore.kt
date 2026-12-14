package com.drift.schedule.data

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import java.io.File
import java.io.FileOutputStream

/**
 * Persists a proportionally downscaled (max 1280px), software-decoded custom background image
 * for all desktop widgets inside App private storage (`filesDir/widget_custom_bg.jpg`).
 * Uses ImageDecoder with ALLOCATOR_SOFTWARE on API 28+ to support JPG/PNG/WebP/HEIC safely.
 */
object WidgetBackgroundStore {

    private const val FILE_NAME = "widget_custom_bg.jpg"
    private const val MAIN_FILE_NAME = "main_schedule_bg.jpg"
    private const val MAX_EDGE_PX = 1280

    fun backgroundFile(context: Context): File = File(context.applicationContext.filesDir, FILE_NAME)
    fun mainBackgroundFile(context: Context): File = File(context.applicationContext.filesDir, MAIN_FILE_NAME)

    fun hasCustomBackground(context: Context): Boolean = backgroundFile(context).exists()
    fun hasMainBackground(context: Context): Boolean = mainBackgroundFile(context).exists()

    fun loadCustomBackground(context: Context): Bitmap? {
        val file = backgroundFile(context)
        if (!file.exists()) return null
        return runCatching { BitmapFactory.decodeFile(file.absolutePath) }.getOrNull()
    }

    fun loadMainBackground(context: Context): Bitmap? {
        val file = mainBackgroundFile(context)
        if (!file.exists()) return null
        return runCatching { BitmapFactory.decodeFile(file.absolutePath) }.getOrNull()
    }

    fun saveMainBitmap(context: Context, bitmap: Bitmap): Result<Unit> = runCatching {
        val appContext = context.applicationContext
        try {
            val targetFile = mainBackgroundFile(appContext)
            val tmpFile = File(appContext.filesDir, "$MAIN_FILE_NAME.tmp")
            FileOutputStream(tmpFile).use { out ->
                val ok = bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out)
                if (!ok) throw IllegalStateException("JPEG 压缩写入失败")
            }
            if (!tmpFile.renameTo(targetFile)) {
                tmpFile.copyTo(targetFile, overwrite = true)
                tmpFile.delete()
            }
        } finally {
            bitmap.recycle()
        }
    }

    fun clearMainBackground(context: Context) {
        mainBackgroundFile(context).delete()
    }

    fun saveBitmap(context: Context, bitmap: Bitmap): Result<Unit> = runCatching {
        val appContext = context.applicationContext
        try {
            val targetFile = backgroundFile(appContext)
            val tmpFile = File(appContext.filesDir, "$FILE_NAME.tmp")
            FileOutputStream(tmpFile).use { out ->
                val ok = bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out)
                if (!ok) throw IllegalStateException("JPEG 压缩写入失败")
            }
            if (!tmpFile.renameTo(targetFile)) {
                tmpFile.copyTo(targetFile, overwrite = true)
                tmpFile.delete()
            }
        } finally {
            bitmap.recycle()
        }
    }

    fun saveFromUri(context: Context, uri: Uri): Result<Unit> = runCatching {
        val appContext = context.applicationContext
        val finalBitmap: Bitmap = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val source = ImageDecoder.createSource(appContext.contentResolver, uri)
            ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                // Force software bitmap so Canvas drawing & JPEG compression never throw HARDWARE errors
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val rawW = info.size.width
                val rawH = info.size.height
                val maxDim = maxOf(rawW, rawH)
                if (maxDim > MAX_EDGE_PX) {
                    val scale = MAX_EDGE_PX.toFloat() / maxDim.toFloat()
                    val targetW = (rawW * scale).toInt().coerceAtLeast(1)
                    val targetH = (rawH * scale).toInt().coerceAtLeast(1)
                    decoder.setTargetSize(targetW, targetH)
                }
            }
        } else {
            decodeLegacyBitmap(appContext, uri)
        }

        try {
            val targetFile = backgroundFile(appContext)
            val tmpFile = File(appContext.filesDir, "$FILE_NAME.tmp")
            FileOutputStream(tmpFile).use { out ->
                val ok = finalBitmap.compress(Bitmap.CompressFormat.JPEG, 88, out)
                if (!ok) throw IllegalStateException("JPEG 压缩写入失败")
            }
            if (!tmpFile.renameTo(targetFile)) {
                tmpFile.copyTo(targetFile, overwrite = true)
                tmpFile.delete()
            }
        } finally {
            finalBitmap.recycle()
        }
    }

    private fun decodeLegacyBitmap(context: Context, uri: Uri): Bitmap {
        val resolver = context.contentResolver
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
            ?: throw IllegalStateException("无法打开所选图片流")

        val rawW = bounds.outWidth
        val rawH = bounds.outHeight
        require(rawW > 0 && rawH > 0) { "无效的图片尺寸" }

        var sampleSize = 1
        while (maxOf(rawW / sampleSize, rawH / sampleSize) > MAX_EDGE_PX * 2) {
            sampleSize *= 2
        }

        val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sampleSize }
        val decoded = resolver.openInputStream(uri)?.use {
            BitmapFactory.decodeStream(it, null, decodeOpts)
        } ?: throw IllegalStateException("图片解码失败")

        val maxDim = maxOf(decoded.width, decoded.height)
        return if (maxDim > MAX_EDGE_PX) {
            val scale = MAX_EDGE_PX.toFloat() / maxDim.toFloat()
            val targetW = (decoded.width * scale).toInt().coerceAtLeast(1)
            val targetH = (decoded.height * scale).toInt().coerceAtLeast(1)
            Bitmap.createScaledBitmap(decoded, targetW, targetH, true).also {
                if (it !== decoded) decoded.recycle()
            }
        } else {
            decoded
        }
    }

    fun clearCustomBackground(context: Context) {
        backgroundFile(context).delete()
    }
}
