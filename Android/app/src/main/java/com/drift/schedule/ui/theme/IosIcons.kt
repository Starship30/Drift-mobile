package com.drift.schedule.ui.theme

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.path
import androidx.compose.ui.unit.dp

/**
 * Custom SF Symbols-inspired vector icon set for Drift.
 * Uniform 24dp viewport, 1.75f stroke weight, rounded caps & joins for a light, native iOS feel.
 */
object IosIcons {

    private val stroke = SolidColor(Color.Black)

    private fun sfIcon(
        name: String,
        block: ImageVector.Builder.() -> Unit
    ): ImageVector {
        return ImageVector.Builder(
            name = name,
            defaultWidth = 24.dp,
            defaultHeight = 24.dp,
            viewportWidth = 24f,
            viewportHeight = 24f
        ).apply(block).build()
    }

    /** SF `calendar` */
    val Calendar: ImageVector by lazy {
        sfIcon("IosCalendar") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                // Outer rounded rect (x: 3..21, y: 4.5..20.5, r=3)
                moveTo(6f, 4.5f)
                lineTo(18f, 4.5f)
                quadTo(21f, 4.5f, 21f, 7.5f)
                lineTo(21f, 17.5f)
                quadTo(21f, 20.5f, 18f, 20.5f)
                lineTo(6f, 20.5f)
                quadTo(3f, 20.5f, 3f, 17.5f)
                lineTo(3f, 7.5f)
                quadTo(3f, 4.5f, 6f, 4.5f)
                close()
                // Header divider
                moveTo(3f, 9.5f)
                lineTo(21f, 9.5f)
                // Top binding pins
                moveTo(8f, 2.5f)
                lineTo(8f, 6f)
                moveTo(16f, 2.5f)
                lineTo(16f, 6f)
            }
            // Subtle date dots
            path(fill = stroke) {
                moveTo(8.2f, 13.5f); arcToRelative(1.1f, 1.1f, 0f, true, true, 0.01f, 0f)
                moveTo(12.2f, 13.5f); arcToRelative(1.1f, 1.1f, 0f, true, true, 0.01f, 0f)
                moveTo(16.2f, 13.5f); arcToRelative(1.1f, 1.1f, 0f, true, true, 0.01f, 0f)
                moveTo(8.2f, 17f); arcToRelative(1.1f, 1.1f, 0f, true, true, 0.01f, 0f)
                moveTo(12.2f, 17f); arcToRelative(1.1f, 1.1f, 0f, true, true, 0.01f, 0f)
            }
        }
    }

    /** SF `bolt` (for 生活 / 水电) */
    val Bolt: ImageVector by lazy {
        sfIcon("IosBolt") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(13.2f, 2.8f)
                lineTo(5.8f, 13.2f)
                lineTo(11.6f, 13.2f)
                lineTo(10.8f, 21.2f)
                lineTo(18.2f, 10.8f)
                lineTo(12.4f, 10.8f)
                close()
            }
        }
    }

    /** SF `doc.text` (for 备注) */
    val DocText: ImageVector by lazy {
        sfIcon("IosDocText") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(7.5f, 3f)
                lineTo(14.2f, 3f)
                lineTo(19f, 7.8f)
                lineTo(19f, 18.5f)
                quadTo(19f, 21f, 16.5f, 21f)
                lineTo(7.5f, 21f)
                quadTo(5f, 21f, 5f, 18.5f)
                lineTo(5f, 5.5f)
                quadTo(5f, 3f, 7.5f, 3f)
                close()
                moveTo(14f, 3f)
                lineTo(14f, 8f)
                lineTo(19f, 8f)
                moveTo(8.5f, 12.2f)
                lineTo(15.5f, 12.2f)
                moveTo(8.5f, 16f)
                lineTo(13.5f, 16f)
            }
        }
    }

    /** SF `gearshape` (for 设置) */
    val Gear: ImageVector by lazy {
        sfIcon("IosGear") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                // Center circle
                moveTo(15f, 12f)
                arcToRelative(3f, 3f, 0f, true, true, -6f, 0f)
                arcToRelative(3f, 3f, 0f, true, true, 6f, 0f)
                // Clean 6-lobe SF gear outline
                moveTo(19.4f, 15f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, 0.33f, 1.82f)
                lineToRelative(0.06f, 0.06f)
                arcToRelative(2f, 2f, 0f, true, true, -2.83f, 2.83f)
                lineToRelative(-0.06f, -0.06f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, -1.82f, -0.33f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, -1f, 1.51f)
                verticalLineTo(21f)
                arcToRelative(2f, 2f, 0f, true, true, -4f, 0f)
                verticalLineToRelative(-0.09f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, -1f, -1.51f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, -1.82f, 0.33f)
                lineToRelative(-0.06f, 0.06f)
                arcToRelative(2f, 2f, 0f, true, true, -2.83f, -2.83f)
                lineToRelative(0.06f, -0.06f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, 0.33f, -1.82f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, -1.51f, -1f)
                horizontalLineTo(3f)
                arcToRelative(2f, 2f, 0f, true, true, 0f, -4f)
                horizontalLineToRelative(0.09f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, 1.51f, -1f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, -0.33f, -1.82f)
                lineToRelative(-0.06f, -0.06f)
                arcToRelative(2f, 2f, 0f, true, true, 2.83f, -2.83f)
                lineToRelative(0.06f, 0.06f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, 1.82f, 0.33f)
                horizontalLineToRelative(0.08f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, 1f, -1.51f)
                verticalLineTo(3f)
                arcToRelative(2f, 2f, 0f, true, true, 4f, 0f)
                verticalLineToRelative(0.09f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, 1f, 1.51f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, 1.82f, -0.33f)
                lineToRelative(0.06f, -0.06f)
                arcToRelative(2f, 2f, 0f, true, true, 2.83f, 2.83f)
                lineToRelative(-0.06f, 0.06f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, -0.33f, 1.82f)
                verticalLineToRelative(0.08f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, 1.51f, 1f)
                horizontalLineTo(21f)
                arcToRelative(2f, 2f, 0f, true, true, 0f, 4f)
                horizontalLineToRelative(-0.09f)
                arcToRelative(1.65f, 1.65f, 0f, false, false, -1.51f, 1f)
                close()
            }
        }
    }

    /** SF `square.grid.2x2` */
    val Grid: ImageVector by lazy {
        sfIcon("IosGrid") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                // Top-left
                moveTo(5.5f, 4f); lineTo(9f, 4f); quadTo(10.5f, 4f, 10.5f, 5.5f); lineTo(10.5f, 9f); quadTo(10.5f, 10.5f, 9f, 10.5f); lineTo(5.5f, 10.5f); quadTo(4f, 10.5f, 4f, 9f); lineTo(4f, 5.5f); quadTo(4f, 4f, 5.5f, 4f); close()
                // Top-right
                moveTo(15f, 4f); lineTo(18.5f, 4f); quadTo(20f, 4f, 20f, 5.5f); lineTo(20f, 9f); quadTo(20f, 10.5f, 18.5f, 10.5f); lineTo(15f, 10.5f); quadTo(13.5f, 10.5f, 13.5f, 9f); lineTo(13.5f, 5.5f); quadTo(13.5f, 4f, 15f, 4f); close()
                // Bottom-left
                moveTo(5.5f, 13.5f); lineTo(9f, 13.5f); quadTo(10.5f, 13.5f, 10.5f, 15f); lineTo(10.5f, 18.5f); quadTo(10.5f, 20f, 9f, 20f); lineTo(5.5f, 20f); quadTo(4f, 20f, 4f, 18.5f); lineTo(4f, 15f); quadTo(4f, 13.5f, 5.5f, 13.5f); close()
                // Bottom-right
                moveTo(15f, 13.5f); lineTo(18.5f, 13.5f); quadTo(20f, 13.5f, 20f, 15f); lineTo(20f, 18.5f); quadTo(20f, 20f, 18.5f, 20f); lineTo(15f, 20f); quadTo(13.5f, 20f, 13.5f, 18.5f); lineTo(13.5f, 15f); quadTo(13.5f, 13.5f, 15f, 13.5f); close()
            }
        }
    }

    /** SF `list.bullet.rectangle` (day view) */
    val ListAgenda: ImageVector by lazy {
        sfIcon("IosListAgenda") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(4f, 7f); lineTo(20f, 7f)
                moveTo(4f, 12f); lineTo(20f, 12f)
                moveTo(4f, 17f); lineTo(15f, 17f)
            }
        }
    }

    /** SF `arrow.clockwise` */
    val ArrowClockwise: ImageVector by lazy {
        sfIcon("IosArrowClockwise") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(19.5f, 12f)
                arcToRelative(7.5f, 7.5f, 0f, true, true, -2.2f, -5.3f)
                lineTo(19.5f, 8.8f)
                moveTo(19.5f, 4.5f)
                lineTo(19.5f, 8.8f)
                lineTo(15.2f, 8.8f)
            }
        }
    }

    /** SF `chevron.left` */
    val ChevronLeft: ImageVector by lazy {
        sfIcon("IosChevronLeft") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.85f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(15f, 5.5f)
                lineTo(8.5f, 12f)
                lineTo(15f, 18.5f)
            }
        }
    }

    /** SF `chevron.right` */
    val ChevronRight: ImageVector by lazy {
        sfIcon("IosChevronRight") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.85f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(9f, 5.5f)
                lineTo(15.5f, 12f)
                lineTo(9f, 18.5f)
            }
        }
    }

    /** SF `icloud.slash` */
    val CloudSlash: ImageVector by lazy {
        sfIcon("IosCloudSlash") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(7.5f, 17.5f)
                lineTo(17.5f, 17.5f)
                arcToRelative(3.8f, 3.8f, 0f, false, false, 0.5f, -7.56f)
                arcToRelative(5.2f, 5.2f, 0f, false, false, -9.8f, -1.3f)
                arcToRelative(3.6f, 3.6f, 0f, false, false, -0.7f, 7.16f)
                moveTo(4f, 4f)
                lineTo(20f, 20f)
            }
        }
    }

    /** SF `square.and.pencil` */
    val PencilLine: ImageVector by lazy {
        sfIcon("IosPencilLine") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(16.8f, 4.2f)
                lineTo(19.8f, 7.2f)
                lineTo(9.2f, 17.8f)
                lineTo(5.2f, 18.8f)
                lineTo(6.2f, 14.8f)
                close()
                moveTo(13.5f, 19.5f)
                lineTo(20f, 19.5f)
            }
        }
    }

    /** SF `person` */
    val Person: ImageVector by lazy {
        sfIcon("IosPerson") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(15.5f, 8f)
                arcToRelative(3.5f, 3.5f, 0f, true, true, -7f, 0f)
                arcToRelative(3.5f, 3.5f, 0f, true, true, 7f, 0f)
                moveTo(4.5f, 19.8f)
                curveTo(5.5f, 16.2f, 8.3f, 14.5f, 12f, 14.5f)
                curveTo(15.7f, 14.5f, 18.5f, 16.2f, 19.5f, 19.8f)
            }
        }
    }

    /** SF `person.2` */
    val People: ImageVector by lazy {
        sfIcon("IosPeople") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(12.2f, 8.5f)
                arcToRelative(3f, 3f, 0f, true, true, -6f, 0f)
                arcToRelative(3f, 3f, 0f, true, true, 6f, 0f)
                moveTo(3.5f, 19.2f)
                curveTo(4.3f, 16.3f, 6.5f, 14.8f, 9.2f, 14.8f)
                curveTo(11.9f, 14.8f, 14.1f, 16.3f, 14.9f, 19.2f)
                moveTo(15.8f, 6.5f)
                arcToRelative(2.4f, 2.4f, 0f, true, true, 0f, 4.8f)
                moveTo(16.6f, 14.8f)
                curveTo(18.6f, 15.1f, 20f, 16.4f, 20.6f, 18.8f)
            }
        }
    }

    /** SF `bell` */
    val Bell: ImageVector by lazy {
        sfIcon("IosBell") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(18f, 16f)
                lineTo(6f, 16f)
                curveTo(7.4f, 14.7f, 7.6f, 12.6f, 7.6f, 10.2f)
                arcToRelative(4.4f, 4.4f, 0f, true, true, 8.8f, 0f)
                curveTo(16.4f, 12.6f, 16.6f, 14.7f, 18f, 16f)
                close()
                moveTo(10f, 19f)
                arcToRelative(2.1f, 2.1f, 0f, false, false, 4f, 0f)
            }
        }
    }

    /** SF `circle.lefthalf.filled` */
    val CircleHalfFilled: ImageVector by lazy {
        sfIcon("IosCircleHalfFilled") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(20.2f, 12f)
                arcToRelative(8.2f, 8.2f, 0f, true, true, -16.4f, 0f)
                arcToRelative(8.2f, 8.2f, 0f, true, true, 16.4f, 0f)
                moveTo(12f, 3.8f)
                lineTo(12f, 20.2f)
            }
            path(fill = stroke) {
                moveTo(12f, 3.8f)
                arcToRelative(8.2f, 8.2f, 0f, false, false, 0f, 16.4f)
                close()
            }
        }
    }

    /** SF `info.circle` */
    val InfoCircle: ImageVector by lazy {
        sfIcon("IosInfoCircle") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(20.2f, 12f)
                arcToRelative(8.2f, 8.2f, 0f, true, true, -16.4f, 0f)
                arcToRelative(8.2f, 8.2f, 0f, true, true, 16.4f, 0f)
                moveTo(12f, 11.2f)
                lineTo(12f, 16f)
            }
            path(fill = stroke) {
                moveTo(12f, 8.2f)
                arcToRelative(1.05f, 1.05f, 0f, true, true, 0.01f, 0f)
            }
        }
    }

    /** SF `photo` */
    val Photo: ImageVector by lazy {
        sfIcon("IosPhoto") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(5.5f, 4.5f)
                lineTo(18.5f, 4.5f)
                quadTo(20.5f, 4.5f, 20.5f, 6.5f)
                lineTo(20.5f, 17.5f)
                quadTo(20.5f, 19.5f, 18.5f, 19.5f)
                lineTo(5.5f, 19.5f)
                quadTo(3.5f, 19.5f, 3.5f, 17.5f)
                lineTo(3.5f, 6.5f)
                quadTo(3.5f, 4.5f, 5.5f, 4.5f)
                close()
                moveTo(4.2f, 16.8f)
                lineTo(9.2f, 12.2f)
                lineTo(13f, 15.6f)
                lineTo(15.6f, 13.2f)
                lineTo(19.8f, 17f)
            }
            path(fill = stroke) {
                moveTo(15.5f, 9f)
                arcToRelative(1.3f, 1.3f, 0f, true, true, 0.01f, 0f)
            }
        }
    }

    /** SF `arrow.down.circle` */
    val ArrowDownCircle: ImageVector by lazy {
        sfIcon("IosArrowDownCircle") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(20.2f, 12f)
                arcToRelative(8.2f, 8.2f, 0f, true, true, -16.4f, 0f)
                arcToRelative(8.2f, 8.2f, 0f, true, true, 16.4f, 0f)
                moveTo(12f, 8f)
                lineTo(12f, 15.8f)
                moveTo(8.8f, 12.8f)
                lineTo(12f, 16f)
                lineTo(15.2f, 12.8f)
            }
        }
    }

    /** SF `doc.on.clipboard` */
    val Clipboard: ImageVector by lazy {
        sfIcon("IosClipboard") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(9f, 4.5f)
                lineTo(7f, 4.5f)
                quadTo(5.2f, 4.5f, 5.2f, 6.3f)
                lineTo(5.2f, 18.7f)
                quadTo(5.2f, 20.5f, 7f, 20.5f)
                lineTo(17f, 20.5f)
                quadTo(18.8f, 20.5f, 18.8f, 18.7f)
                lineTo(18.8f, 6.3f)
                quadTo(18.8f, 4.5f, 17f, 4.5f)
                lineTo(15f, 4.5f)
                moveTo(9.2f, 3.2f)
                lineTo(14.8f, 3.2f)
                quadTo(15.5f, 3.2f, 15.5f, 4f)
                lineTo(15.5f, 5.8f)
                quadTo(15.5f, 6.5f, 14.8f, 6.5f)
                lineTo(9.2f, 6.5f)
                quadTo(8.5f, 6.5f, 8.5f, 5.8f)
                lineTo(8.5f, 4f)
                quadTo(8.5f, 3.2f, 9.2f, 3.2f)
                close()
            }
        }
    }

    /** SF `folder` */
    val Folder: ImageVector by lazy {
        sfIcon("IosFolder") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(3.5f, 7.2f)
                quadTo(3.5f, 5.5f, 5.2f, 5.5f)
                lineTo(9.2f, 5.5f)
                lineTo(11f, 7.6f)
                lineTo(18.8f, 7.6f)
                quadTo(20.5f, 7.6f, 20.5f, 9.3f)
                lineTo(20.5f, 17.3f)
                quadTo(20.5f, 19f, 18.8f, 19f)
                lineTo(5.2f, 19f)
                quadTo(3.5f, 19f, 3.5f, 17.3f)
                close()
            }
        }
    }

    /** SF `link` */
    val Link: ImageVector by lazy {
        sfIcon("IosLink") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(10.2f, 13.8f)
                arcToRelative(4.2f, 4.2f, 0f, false, false, 6f, 0f)
                lineToRelative(2.4f, -2.4f)
                arcToRelative(4.2f, 4.2f, 0f, false, false, -6f, -6f)
                lineToRelative(-1.3f, 1.3f)
                moveTo(13.8f, 10.2f)
                arcToRelative(4.2f, 4.2f, 0f, false, false, -6f, 0f)
                lineToRelative(-2.4f, 2.4f)
                arcToRelative(4.2f, 4.2f, 0f, false, false, 6f, 6f)
                lineToRelative(1.3f, -1.3f)
            }
        }
    }

    /** SF `doc.on.doc` */
    val DocOnDoc: ImageVector by lazy {
        sfIcon("IosDocOnDoc") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(9.5f, 7.5f)
                lineTo(17.5f, 7.5f)
                quadTo(19f, 7.5f, 19f, 9f)
                lineTo(19f, 19f)
                quadTo(19f, 20.5f, 17.5f, 20.5f)
                lineTo(9.5f, 20.5f)
                quadTo(8f, 20.5f, 8f, 19f)
                lineTo(8f, 9f)
                quadTo(8f, 7.5f, 9.5f, 7.5f)
                close()
                moveTo(15.5f, 7.5f)
                lineTo(15.5f, 5f)
                quadTo(15.5f, 3.5f, 14f, 3.5f)
                lineTo(6.5f, 3.5f)
                quadTo(5f, 3.5f, 5f, 5f)
                lineTo(5f, 15f)
                quadTo(5f, 16.5f, 6.5f, 16.5f)
                lineTo(8f, 16.5f)
            }
        }
    }

    /** SF `paperplane` */
    val Paperplane: ImageVector by lazy {
        sfIcon("IosPaperplane") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(20.2f, 3.8f)
                lineTo(3.5f, 10.6f)
                lineTo(10.5f, 13.5f)
                lineTo(13.4f, 20.5f)
                close()
                moveTo(20.2f, 3.8f)
                lineTo(10.5f, 13.5f)
            }
        }
    }

    /** SF `drop` (water meter) */
    val WaterDrop: ImageVector by lazy {
        sfIcon("IosWaterDrop") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(12f, 3.2f)
                curveTo(12f, 3.2f, 6f, 10.2f, 6f, 14.5f)
                arcToRelative(6f, 6f, 0f, false, false, 12f, 0f)
                curveTo(18f, 10.2f, 12f, 3.2f, 12f, 3.2f)
                close()
            }
        }
    }

    /** SF `trash` */
    val Trash: ImageVector by lazy {
        sfIcon("IosTrash") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(4.5f, 6.8f); lineTo(19.5f, 6.8f)
                moveTo(9.2f, 6.8f); lineTo(9.2f, 4.8f); quadTo(9.2f, 3.8f, 10.2f, 3.8f); lineTo(13.8f, 3.8f); quadTo(14.8f, 3.8f, 14.8f, 4.8f); lineTo(14.8f, 6.8f)
                moveTo(6.5f, 6.8f); lineTo(7.4f, 18.8f); quadTo(7.5f, 20.2f, 9f, 20.2f); lineTo(15f, 20.2f); quadTo(16.5f, 20.2f, 16.6f, 18.8f); lineTo(17.5f, 6.8f)
                moveTo(10.2f, 10.6f); lineTo(10.4f, 16.4f)
                moveTo(13.8f, 10.6f); lineTo(13.6f, 16.4f)
            }
        }
    }

    /** SF `wifi` (campus network) */
    val Wifi: ImageVector by lazy {
        sfIcon("IosWifi") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(3.5f, 9.2f)
                arcToRelative(12.2f, 12.2f, 0f, false, true, 17f, 0f)
                moveTo(6.6f, 12.6f)
                arcToRelative(7.8f, 7.8f, 0f, false, true, 10.8f, 0f)
                moveTo(9.8f, 16f)
                arcToRelative(3.3f, 3.3f, 0f, false, true, 4.4f, 0f)
            }
            path(fill = stroke) {
                moveTo(12f, 18.8f)
                arcToRelative(1.1f, 1.1f, 0f, true, true, 0.01f, 0f)
            }
        }
    }

    /** SF `graduationcap` (学业 Tab) */
    val GraduationCap: ImageVector by lazy {
        sfIcon("IosGraduationCap") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(2.6f, 9.6f)
                lineTo(12f, 5.2f)
                lineTo(21.4f, 9.6f)
                lineTo(12f, 14f)
                close()
                moveTo(6.2f, 11.4f)
                lineTo(6.2f, 16.2f)
                curveTo(6.2f, 17.8f, 8.8f, 19.2f, 12f, 19.2f)
                curveTo(15.2f, 19.2f, 17.8f, 17.8f, 17.8f, 16.2f)
                lineTo(17.8f, 11.4f)
                moveTo(20.4f, 10.2f)
                lineTo(20.4f, 15.6f)
            }
        }
    }

    /** SF `eye` (成绩可见) */
    val Eye: ImageVector by lazy {
        sfIcon("IosEye") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(2.4f, 12f)
                curveTo(4.6f, 7.6f, 8.1f, 5.8f, 12f, 5.8f)
                curveTo(15.9f, 5.8f, 19.4f, 7.6f, 21.6f, 12f)
                curveTo(19.4f, 16.4f, 15.9f, 18.2f, 12f, 18.2f)
                curveTo(8.1f, 18.2f, 4.6f, 16.4f, 2.4f, 12f)
                close()
                moveTo(14.8f, 12f)
                arcToRelative(2.8f, 2.8f, 0f, true, true, -5.6f, 0f)
                arcToRelative(2.8f, 2.8f, 0f, true, true, 5.6f, 0f)
            }
        }
    }

    /** SF `eye.slash` (成绩防窥隐藏) */
    val EyeSlash: ImageVector by lazy {
        sfIcon("IosEyeSlash") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(3.2f, 3.2f)
                lineTo(20.8f, 20.8f)
                moveTo(9.8f, 6.1f)
                curveTo(10.5f, 5.9f, 11.2f, 5.8f, 12f, 5.8f)
                curveTo(15.9f, 5.8f, 19.4f, 7.6f, 21.6f, 12f)
                curveTo(20.7f, 13.8f, 19.5f, 15.2f, 18.1f, 16.3f)
                moveTo(14.6f, 17.8f)
                curveTo(13.8f, 18.1f, 12.9f, 18.2f, 12f, 18.2f)
                curveTo(8.1f, 18.2f, 4.6f, 16.4f, 2.4f, 12f)
                curveTo(3.5f, 9.8f, 5.0f, 8.2f, 6.8f, 7.2f)
            }
        }
    }

    /** SF `plus` */
    val Plus: ImageVector by lazy {
        sfIcon("IosPlus") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.85f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(12f, 4.5f)
                lineTo(12f, 19.5f)
                moveTo(4.5f, 12f)
                lineTo(19.5f, 12f)
            }
        }
    }

    /** SF `building.2` */
    val Building: ImageVector by lazy {
        sfIcon("IosBuilding") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.65f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(4.5f, 20.5f)
                lineTo(19.5f, 20.5f)
                moveTo(6f, 20.5f)
                lineTo(6f, 4.5f)
                lineTo(14f, 4.5f)
                lineTo(14f, 20.5f)
                moveTo(14f, 9.5f)
                lineTo(18.5f, 9.5f)
                lineTo(18.5f, 20.5f)
                moveTo(8.8f, 8f)
                lineTo(8.8f, 8.2f)
                moveTo(11.2f, 8f)
                lineTo(11.2f, 8.2f)
                moveTo(8.8f, 11.5f)
                lineTo(8.8f, 11.7f)
                moveTo(11.2f, 11.5f)
                lineTo(11.2f, 11.7f)
                moveTo(8.8f, 15f)
                lineTo(8.8f, 15.2f)
                moveTo(11.2f, 15f)
                lineTo(11.2f, 15.2f)
            }
        }
    }

    /** SF `snowflake` */
    val Snowflake: ImageVector by lazy {
        sfIcon("IosSnowflake") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.65f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(12f, 3f)
                lineTo(12f, 21f)
                moveTo(4.2f, 7.5f)
                lineTo(19.8f, 16.5f)
                moveTo(19.8f, 7.5f)
                lineTo(4.2f, 16.5f)
                moveTo(9.8f, 4.8f)
                lineTo(12f, 7f)
                lineTo(14.2f, 4.8f)
                moveTo(9.8f, 19.2f)
                lineTo(12f, 17f)
                lineTo(14.2f, 19.2f)
            }
        }
    }

    /** SF `sparkles` */
    val Sparkles: ImageVector by lazy {
        sfIcon("IosSparkles") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.65f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(11f, 3.5f)
                lineTo(12.6f, 8.4f)
                lineTo(17.5f, 10f)
                lineTo(12.6f, 11.6f)
                lineTo(11f, 16.5f)
                lineTo(9.4f, 11.6f)
                lineTo(4.5f, 10f)
                lineTo(9.4f, 8.4f)
                close()
                moveTo(17.5f, 14.5f)
                lineTo(18.3f, 16.7f)
                lineTo(20.5f, 17.5f)
                lineTo(18.3f, 18.3f)
                lineTo(17.5f, 20.5f)
                lineTo(16.7f, 18.3f)
                lineTo(14.5f, 17.5f)
                lineTo(16.7f, 16.7f)
                close()
            }
        }
    }

    /** SF `arrow.up.arrow.down` */
    val ArrowUpDown: ImageVector by lazy {
        sfIcon("IosArrowUpDown") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(8.5f, 19f)
                lineTo(8.5f, 5f)
                moveTo(5.5f, 8f)
                lineTo(8.5f, 5f)
                lineTo(11.5f, 8f)
                moveTo(15.5f, 5f)
                lineTo(15.5f, 19f)
                moveTo(12.5f, 16f)
                lineTo(15.5f, 19f)
                lineTo(18.5f, 16f)
            }
        }
    }

    /** SF `camera.fill` */
    val Camera: ImageVector by lazy {
        sfIcon("IosCamera") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.65f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(4f, 8.5f)
                lineTo(7.5f, 8.5f)
                lineTo(9f, 6.2f)
                lineTo(15f, 6.2f)
                lineTo(16.5f, 8.5f)
                lineTo(20f, 8.5f)
                lineTo(20f, 18.5f)
                lineTo(4f, 18.5f)
                close()
                moveTo(12f, 10.8f)
                arcTo(2.7f, 2.7f, 0f, true, true, 11.99f, 10.8f)
            }
        }
    }

    /** SF `rotate.left` */
    val RotateLeft: ImageVector by lazy {
        sfIcon("IosRotateLeft") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(7.5f, 6.5f)
                lineTo(4.5f, 9.5f)
                lineTo(7.5f, 12.5f)
                moveTo(5f, 9.5f)
                lineTo(14f, 9.5f)
                arcTo(5.5f, 5.5f, 0f, true, true, 9.5f, 18.5f)
            }
        }
    }

    /** SF `rotate.right` */
    val RotateRight: ImageVector by lazy {
        sfIcon("IosRotateRight") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.75f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(16.5f, 6.5f)
                lineTo(19.5f, 9.5f)
                lineTo(16.5f, 12.5f)
                moveTo(19f, 9.5f)
                lineTo(10f, 9.5f)
                arcTo(5.5f, 5.5f, 0f, true, false, 14.5f, 18.5f)
            }
        }
    }

    /** SF `cup.and.saucer.fill` */
    val CupAndSaucer: ImageVector by lazy {
        sfIcon("IosCupAndSaucer") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.7f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(5f, 8.5f)
                lineTo(16.5f, 8.5f)
                lineTo(15.8f, 14.8f)
                curveTo(15.6f, 16.5f, 14.2f, 17.5f, 12.5f, 17.5f)
                lineTo(9f, 17.5f)
                curveTo(7.3f, 17.5f, 5.9f, 16.5f, 5.7f, 14.8f)
                close()
                moveTo(16.4f, 10f)
                lineTo(18.2f, 10f)
                curveTo(19.4f, 10f, 20.2f, 10.8f, 20.2f, 12f)
                curveTo(20.2f, 13.2f, 19.4f, 14f, 18.2f, 14f)
                lineTo(16f, 14f)
                moveTo(4f, 20f)
                lineTo(18f, 20f)
                moveTo(9f, 5.5f)
                lineTo(9f, 4f)
                moveTo(12.5f, 5.5f)
                lineTo(12.5f, 4f)
            }
        }
    }

    /** SF `xmark` */
    val Close: ImageVector by lazy {
        sfIcon("IosClose") {
            path(
                stroke = stroke,
                strokeLineWidth = 1.9f,
                strokeLineCap = StrokeCap.Round,
                strokeLineJoin = StrokeJoin.Round
            ) {
                moveTo(6.5f, 6.5f)
                lineTo(17.5f, 17.5f)
                moveTo(17.5f, 6.5f)
                lineTo(6.5f, 17.5f)
            }
        }
    }
}
