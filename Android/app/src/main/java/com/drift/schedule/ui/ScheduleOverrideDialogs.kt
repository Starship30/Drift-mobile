package com.drift.schedule.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.drift.schedule.data.CourseEvent
import com.drift.schedule.data.ScheduleOverride
import com.drift.schedule.data.ScheduleOverrideScope
import com.drift.schedule.data.ScheduleOverrideType
import com.drift.schedule.ui.theme.CoursePalette
import com.drift.schedule.ui.theme.LocalGlassPalette

private val WEEKDAY_LABELS = listOf("", "周一", "周二", "周三", "周四", "周五", "周六", "周日")

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CourseLongPressActionSheet(
    event: CourseEvent,
    currentWeek: Int,
    onDismiss: () -> Unit,
    onEditDetails: () -> Unit,
    onPickColor: (Int) -> Unit,
    onReschedule: () -> Unit,
    onSkipThisWeek: () -> Unit,
    onSkipFromWeek: () -> Unit,
    onHideAllWeeks: () -> Unit,
    onRestoreDefault: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val swatches = remember(palette.isDark) { CoursePalette.selectableSwatches(palette.isDark) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = palette.solidCard
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 20.dp)
                .padding(bottom = 24.dp)
        ) {
            Text(
                text = event.title,
                fontSize = 18.sp,
                fontWeight = FontWeight.Bold,
                color = palette.textPrimary
            )
            Spacer(modifier = Modifier.height(2.dp))
            Text(
                text = "第 $currentWeek 周 · ${WEEKDAY_LABELS.getOrElse(event.rule.weekday) { "" }} ${event.sectionLabel()} · ${event.room.ifBlank { "教室待定" }}",
                fontSize = 12.sp,
                color = palette.textSecondary
            )

            Spacer(modifier = Modifier.height(14.dp))
            Text(
                text = "更换课程颜色",
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                color = palette.textSecondary
            )
            Spacer(modifier = Modifier.height(8.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                swatches.forEachIndexed { idx, color ->
                    val selected = event.rule.colorIndexOverride == idx
                    Box(
                        modifier = Modifier
                            .size(32.dp)
                            .clip(CircleShape)
                            .background(color)
                            .then(
                                if (selected) {
                                    Modifier.border(2.5.dp, palette.textPrimary, CircleShape)
                                } else {
                                    Modifier
                                }
                            )
                            .clickable {
                                onPickColor(idx)
                                onDismiss()
                            }
                    )
                }
            }

            Spacer(modifier = Modifier.height(16.dp))
            HorizontalDivider(thickness = 0.5.dp, color = palette.separator)

            SheetActionItem(label = "编辑简称与教室", color = palette.textPrimary) {
                onDismiss()
                onEditDetails()
            }
            HorizontalDivider(thickness = 0.5.dp, color = palette.separator)

            SheetActionItem(label = "调课（修改星期与节次）", color = palette.textPrimary) {
                onDismiss()
                onReschedule()
            }
            HorizontalDivider(thickness = 0.5.dp, color = palette.separator)

            if (!event.rule.isCustom || event.rule.weeks.size > 1) {
                SheetActionItem(label = "仅第 $currentWeek 周停课", color = Color(0xFFFF9500)) {
                    onDismiss()
                    onSkipThisWeek()
                }
                HorizontalDivider(thickness = 0.5.dp, color = palette.separator)

                SheetActionItem(label = "从第 $currentWeek 周起不再显示（结课）", color = Color(0xFFFF6B00)) {
                    onDismiss()
                    onSkipFromWeek()
                }
                HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
            }

            SheetActionItem(
                label = if (event.rule.isCustom) "删除该自建日程" else "彻底隐藏整门课",
                color = palette.danger
            ) {
                onDismiss()
                onHideAllWeeks()
            }

            if (event.rule.isLocallyModified && !event.rule.isCustom) {
                HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
                SheetActionItem(label = "恢复教务默认安排", color = palette.accent) {
                    onDismiss()
                    onRestoreDefault()
                }
            }
        }
    }
}

/**
 * Unified 3-choice Course Delete / Skip Sheet (launched from Course Detail on both Week Grid & Day View):
 * - Single week skip (`singleWeek`)
 * - From this week onwards (`fromWeek`) — ideal for courses ending early next week
 * - Hide entire course (`allWeeks`) / Delete custom schedule
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CourseDeleteActionSheet(
    event: CourseEvent,
    targetWeek: Int,
    onDismiss: () -> Unit,
    onSkipThisWeek: () -> Unit,
    onSkipFromWeek: () -> Unit,
    onHideAllWeeks: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val isSingleCustom = event.rule.isCustom && event.rule.weeks.size <= 1

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = palette.solidCard
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 20.dp)
                .padding(bottom = 24.dp)
        ) {
            Text(
                text = if (event.rule.isCustom) "删除日程" else "删除 / 停课",
                fontSize = 18.sp,
                fontWeight = FontWeight.Bold,
                color = palette.textPrimary
            )
            Spacer(modifier = Modifier.height(3.dp))
            Text(
                text = "${event.title} · 第 $targetWeek 周 ${WEEKDAY_LABELS.getOrElse(event.rule.weekday) { "" }} ${event.sectionLabel()}",
                fontSize = 12.sp,
                color = palette.textSecondary
            )

            Spacer(modifier = Modifier.height(14.dp))
            HorizontalDivider(thickness = 0.5.dp, color = palette.separator)

            if (!isSingleCustom) {
                DeleteChoiceItem(
                    title = "仅删除第 $targetWeek 周（本周停课）",
                    subtitle = "仅隐藏本周该节次，其他周次不受影响",
                    titleColor = Color(0xFFFF9500)
                ) {
                    onDismiss()
                    onSkipThisWeek()
                }
                HorizontalDivider(thickness = 0.5.dp, color = palette.separator)

                DeleteChoiceItem(
                    title = "从第 $targetWeek 周起不再显示",
                    subtitle = "隐藏第 $targetWeek 周及之后所有周次，保留前面历史记录",
                    titleColor = Color(0xFFFF5E3A)
                ) {
                    onDismiss()
                    onSkipFromWeek()
                }
                HorizontalDivider(thickness = 0.5.dp, color = palette.separator)
            }

            DeleteChoiceItem(
                title = if (event.rule.isCustom) "删除整条自建日程" else "彻底隐藏整门课（全部周次）",
                subtitle = if (event.rule.isCustom) "移除该自定义日程的全部安排" else "整个学期不再显示，教务同步不会恢复",
                titleColor = palette.danger
            ) {
                onDismiss()
                onHideAllWeeks()
            }

            if (!event.rule.isCustom) {
                Spacer(modifier = Modifier.height(10.dp))
                Text(
                    text = "可在「设置 → 课表与数据 → 手动调整管理」随时还原。",
                    fontSize = 11.5.sp,
                    color = palette.textTertiary
                )
            }
        }
    }
}

@Composable
private fun DeleteChoiceItem(
    title: String,
    subtitle: String,
    titleColor: Color,
    onClick: () -> Unit
) {
    val palette = LocalGlassPalette.current
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = 13.dp)
    ) {
        Text(
            text = title,
            fontSize = 15.sp,
            fontWeight = FontWeight.SemiBold,
            color = titleColor
        )
        Spacer(modifier = Modifier.height(2.dp))
        Text(
            text = subtitle,
            fontSize = 12.sp,
            color = palette.textSecondary
        )
    }
}

@Composable
private fun SheetActionItem(
    label: String,
    color: Color,
    onClick: () -> Unit
) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = 14.dp)
    ) {
        Text(
            text = label,
            fontSize = 15.sp,
            fontWeight = FontWeight.Medium,
            color = color
        )
    }
}

@Composable
fun EditCourseOverrideDialog(
    event: CourseEvent,
    currentWeek: Int,
    focusReschedule: Boolean = false,
    onDismiss: () -> Unit,
    onSave: (ScheduleOverride) -> Unit
) {
    val palette = LocalGlassPalette.current
    var name by remember { mutableStateOf(event.title) }
    var location by remember { mutableStateOf(event.room) }
    var teacher by remember { mutableStateOf(event.teacher) }
    var dayOfWeek by remember { mutableIntStateOf(event.rule.weekday.coerceIn(1, 7)) }
    var startSection by remember { mutableIntStateOf(event.startSection.coerceIn(1, 12)) }
    var endSection by remember { mutableIntStateOf(event.endSection.coerceIn(startSection, 12)) }
    var singleWeekOnly by remember { mutableStateOf(focusReschedule) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text(
                text = if (focusReschedule) "调课设置" else "编辑课程信息",
                fontWeight = FontWeight.Bold,
                fontSize = 17.sp
            )
        },
        text = {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                // Scope selector
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(10.dp))
                        .background(if (palette.isDark) Color(0x1EFFFFFF) else Color(0x0F000000))
                        .padding(3.dp)
                ) {
                    listOf(true to "仅第 $currentWeek 周", false to "全部周次").forEach { (isSingle, label) ->
                        val active = singleWeekOnly == isSingle
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(8.dp))
                                .background(if (active) palette.solidCard else Color.Transparent)
                                .clickable { singleWeekOnly = isSingle }
                                .padding(vertical = 6.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = label,
                                fontSize = 12.sp,
                                fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                                color = if (active) palette.textPrimary else palette.textSecondary
                            )
                        }
                    }
                }

                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text("课程名称 / 简称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = location,
                    onValueChange = { location = it },
                    label = { Text("教室地点") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = teacher,
                    onValueChange = { teacher = it },
                    label = { Text("授课教师") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                Text("星期", fontSize = 12.sp, color = palette.textSecondary)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    (1..7).forEach { d ->
                        val selected = dayOfWeek == d
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(8.dp))
                                .background(if (selected) palette.accent else palette.accentSoft)
                                .clickable { dayOfWeek = d }
                                .padding(vertical = 6.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = WEEKDAY_LABELS[d].removePrefix("周"),
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = if (selected) Color.White else palette.accent
                            )
                        }
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    StepperField(
                        label = "开始节次",
                        value = startSection,
                        min = 1,
                        max = 12,
                        modifier = Modifier.weight(1f),
                        onChange = {
                            startSection = it
                            if (endSection < it) endSection = it
                        }
                    )
                    StepperField(
                        label = "结束节次",
                        value = endSection,
                        min = startSection,
                        max = 12,
                        modifier = Modifier.weight(1f),
                        onChange = { endSection = it }
                    )
                }
            }
        },
        confirmButton = {
            Button(
                onClick = {
                    val override = ScheduleOverride(
                        type = if (event.rule.isCustom) ScheduleOverrideType.CUSTOM.raw else ScheduleOverrideType.MODIFY.raw,
                        id = if (event.rule.isCustom && event.rule.overrideId != null) event.rule.overrideId else java.util.UUID.randomUUID().toString(),
                        courseKey = event.rule.stableCourseKey,
                        scope = if (singleWeekOnly) ScheduleOverrideScope.SINGLE_WEEK.raw else ScheduleOverrideScope.ALL_WEEKS.raw,
                        targetWeek = if (singleWeekOnly) currentWeek else null,
                        name = name.trim().ifBlank { event.title },
                        location = location.trim(),
                        teacher = teacher.trim(),
                        dayOfWeek = dayOfWeek,
                        startSection = startSection,
                        endSection = endSection,
                        weeks = if (event.rule.isCustom) event.rule.weeks else null,
                        colorIndex = event.rule.colorIndexOverride
                    )
                    onSave(override)
                    onDismiss()
                }
            ) {
                Text("保存")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("取消") }
        }
    )
}

@Composable
fun AddCustomEventDialog(
    initialWeekday: Int,
    initialStartSection: Int,
    currentWeek: Int,
    onDismiss: () -> Unit,
    onSave: (ScheduleOverride) -> Unit
) {
    val palette = LocalGlassPalette.current
    var name by remember { mutableStateOf("") }
    var location by remember { mutableStateOf("") }
    var teacher by remember { mutableStateOf("") }
    var dayOfWeek by remember { mutableIntStateOf(initialWeekday.coerceIn(1, 7)) }
    var startSection by remember { mutableIntStateOf(initialStartSection.coerceIn(1, 12)) }
    var endSection by remember { mutableIntStateOf((initialStartSection + 1).coerceIn(startSection, 12)) }
    var singleWeekOnly by remember { mutableStateOf(true) }
    var selectedColor by remember { mutableStateOf<Int?>(0) }
    val swatches = remember(palette.isDark) { CoursePalette.selectableSwatches(palette.isDark) }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text(text = "添加自建日程", fontWeight = FontWeight.Bold, fontSize = 17.sp)
        },
        text = {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text("日程 / 课程名称 *") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = location,
                    onValueChange = { location = it },
                    label = { Text("地点（选填）") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = teacher,
                    onValueChange = { teacher = it },
                    label = { Text("备注 / 教师（选填）") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(10.dp))
                        .background(if (palette.isDark) Color(0x1EFFFFFF) else Color(0x0F000000))
                        .padding(3.dp)
                ) {
                    listOf(true to "仅第 $currentWeek 周", false to "第 1–20 周").forEach { (isSingle, label) ->
                        val active = singleWeekOnly == isSingle
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(8.dp))
                                .background(if (active) palette.solidCard else Color.Transparent)
                                .clickable { singleWeekOnly = isSingle }
                                .padding(vertical = 6.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = label,
                                fontSize = 12.sp,
                                fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                                color = if (active) palette.textPrimary else palette.textSecondary
                            )
                        }
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    (1..7).forEach { d ->
                        val selected = dayOfWeek == d
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(8.dp))
                                .background(if (selected) palette.accent else palette.accentSoft)
                                .clickable { dayOfWeek = d }
                                .padding(vertical = 6.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = WEEKDAY_LABELS[d].removePrefix("周"),
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                color = if (selected) Color.White else palette.accent
                            )
                        }
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    StepperField(
                        label = "开始节次",
                        value = startSection,
                        min = 1,
                        max = 12,
                        modifier = Modifier.weight(1f),
                        onChange = {
                            startSection = it
                            if (endSection < it) endSection = it
                        }
                    )
                    StepperField(
                        label = "结束节次",
                        value = endSection,
                        min = startSection,
                        max = 12,
                        modifier = Modifier.weight(1f),
                        onChange = { endSection = it }
                    )
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    swatches.forEachIndexed { idx, color ->
                        val active = selectedColor == idx
                        Box(
                            modifier = Modifier
                                .size(26.dp)
                                .clip(CircleShape)
                                .background(color)
                                .then(
                                    if (active) Modifier.border(2.dp, palette.textPrimary, CircleShape) else Modifier
                                )
                                .clickable { selectedColor = idx }
                        )
                    }
                }
            }
        },
        confirmButton = {
            Button(
                enabled = name.trim().isNotEmpty(),
                onClick = {
                    val override = ScheduleOverride(
                        type = ScheduleOverrideType.CUSTOM.raw,
                        scope = if (singleWeekOnly) ScheduleOverrideScope.SINGLE_WEEK.raw else ScheduleOverrideScope.ALL_WEEKS.raw,
                        targetWeek = if (singleWeekOnly) currentWeek else null,
                        name = name.trim(),
                        location = location.trim(),
                        teacher = teacher.trim(),
                        dayOfWeek = dayOfWeek,
                        startSection = startSection,
                        endSection = endSection,
                        weeks = if (singleWeekOnly) listOf(currentWeek) else (1..20).toList(),
                        colorIndex = selectedColor
                    )
                    onSave(override)
                    onDismiss()
                }
            ) {
                Text("添加")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("取消") }
        }
    )
}

@Composable
fun DragRescheduleConfirmDialog(
    event: CourseEvent,
    currentWeek: Int,
    targetDay: Int,
    targetStartSection: Int,
    targetEndSection: Int,
    onDismiss: () -> Unit,
    onApplySingleWeek: () -> Unit,
    onApplyAllWeeks: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val dayLabel = WEEKDAY_LABELS.getOrElse(targetDay) { "周$targetDay" }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text(text = "确认调课", fontWeight = FontWeight.Bold, fontSize = 17.sp)
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    text = "将「${event.title}」移动至 $dayLabel 第${targetStartSection}–${targetEndSection}节？",
                    fontSize = 14.sp,
                    color = palette.textPrimary
                )
                Button(
                    onClick = {
                        onApplySingleWeek()
                        onDismiss()
                    },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text("仅第 $currentWeek 周临时调课")
                }
                OutlinedButton(
                    onClick = {
                        onApplyAllWeeks()
                        onDismiss()
                    },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text("修改全部周次")
                }
            }
        },
        confirmButton = {},
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("取消") }
        }
    )
}

@Composable
private fun StepperField(
    label: String,
    value: Int,
    min: Int,
    max: Int,
    modifier: Modifier = Modifier,
    onChange: (Int) -> Unit
) {
    val palette = LocalGlassPalette.current
    Column(modifier = modifier) {
        Text(label, fontSize = 11.sp, color = palette.textSecondary)
        Spacer(modifier = Modifier.height(4.dp))
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(10.dp))
                .border(BorderStroke(0.5.dp, palette.separator), RoundedCornerShape(10.dp))
                .padding(horizontal = 6.dp, vertical = 4.dp),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically
        ) {
            TextButton(
                onClick = { if (value > min) onChange(value - 1) },
                enabled = value > min
            ) { Text("−", fontSize = 16.sp) }
            Text("第$value 节", fontSize = 13.sp, fontWeight = FontWeight.SemiBold, color = palette.textPrimary)
            TextButton(
                onClick = { if (value < max) onChange(value + 1) },
                enabled = value < max
            ) { Text("+", fontSize = 16.sp) }
        }
    }
}
