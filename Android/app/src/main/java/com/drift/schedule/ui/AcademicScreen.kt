package com.drift.schedule.ui

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.drift.schedule.data.ExamItem
import com.drift.schedule.data.GradeLesson
import com.drift.schedule.ui.theme.IosCircleIconButton
import com.drift.schedule.ui.theme.LiquidGlassDialogCard
import com.drift.schedule.ui.theme.LiquidGlassPillButton
import com.drift.schedule.ui.theme.LiquidGlassSegmentedControl
import com.drift.schedule.ui.theme.IosIcons
import com.drift.schedule.ui.theme.LocalGlassPalette
import com.drift.schedule.ui.theme.LocalLiquidGlassEnabled
import com.drift.schedule.ui.theme.iosCardSurface
import com.drift.schedule.ui.theme.iosGlassPebbleSurface
import java.time.LocalDate
import java.time.LocalDateTime
import java.util.UUID

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AcademicScreen(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel,
    bottomContentPadding: Dp,
    requestedSubTab: Int = 0,
    subTabNonce: Long = 0L,
    onConsumeSubTabNonce: () -> Unit = {}
) {
    val palette = LocalGlassPalette.current
    var subTab by remember { mutableIntStateOf(requestedSubTab.coerceIn(0, 1)) } // 0 = 考试, 1 = 成绩
    LaunchedEffect(subTabNonce) {
        if (subTabNonce != 0L) {
            subTab = requestedSubTab.coerceIn(0, 1)
            onConsumeSubTabNonce()
        }
    }
    var showAddExamDialog by remember { mutableStateOf(false) }
    var editingExam by remember { mutableStateOf<ExamItem?>(null) }
    var selectedSemesterId by remember { mutableStateOf<String?>(null) } // null = 全部学期
    var showEndedExams by remember { mutableStateOf(false) }

    val now = remember(state.exams.updatedAtMillis) { LocalDateTime.now() }
    val today = remember { LocalDate.now() }
    val upcomingExams = remember(state.exams, now) { state.exams.upcoming(now) }
    val endedExams = remember(state.exams, now) { state.exams.ended(now) }

    val grades = state.grades
    val activeSemester = remember(grades, selectedSemesterId) {
        if (selectedSemesterId == null) null else grades.semesters.firstOrNull { it.id == selectedSemesterId }
    }
    val displayedLessons = remember(grades, activeSemester) {
        activeSemester?.lessons ?: grades.allLessons()
    }
    val summaryGp = remember(grades, activeSemester) {
        activeSemester?.displayGp() ?: grades.displayTotalGp()
    }
    val summaryCredits = remember(grades, activeSemester) {
        activeSemester?.displayCredits() ?: grades.displayTotalCredits()
    }

    PullToRefreshBox(
        isRefreshing = state.isSyncingAcademic,
        onRefresh = { viewModel.refreshAcademic(silent = false) },
        modifier = Modifier
            .fillMaxSize()
            .background(palette.background)
    ) {
        // Fully virtualized LazyColumn so even 80+ grade rows scroll at locked 120fps
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding(),
            contentPadding = PaddingValues(
                start = 16.dp,
                end = 16.dp,
                top = 0.dp,
                bottom = bottomContentPadding + 16.dp
            )
        ) {
            // Unified iOS Centered Top Bar: Left + | Center 学业 | Right Refresh
            item(key = "academic_header", contentType = "header") {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(52.dp),
                    contentAlignment = Alignment.Center
                ) {
                    IosCircleIconButton(
                        icon = IosIcons.Plus,
                        contentDescription = "手动添加考试",
                        onClick = { showAddExamDialog = true },
                        modifier = Modifier.align(Alignment.CenterStart)
                    )
                    Text(
                        text = "学业",
                        color = palette.textPrimary,
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold
                    )
                    if (state.isSyncingAcademic) {
                        Box(
                            modifier = Modifier
                                .align(Alignment.CenterEnd)
                                .size(48.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(18.dp),
                                strokeWidth = 2.dp,
                                color = palette.accent
                            )
                        }
                    } else {
                        IosCircleIconButton(
                            icon = IosIcons.ArrowClockwise,
                            contentDescription = "同步考试与成绩",
                            onClick = { viewModel.refreshAcademic(silent = false) },
                            modifier = Modifier.align(Alignment.CenterEnd)
                        )
                    }
                }
                Spacer(modifier = Modifier.height(6.dp))
            }

            // Full-width iOS 26 Liquid Glass Segmented Control (tap + drag scrubbing with refractive lens)
            item(key = "academic_segment", contentType = "segment") {
                LiquidGlassSegmentedControl(
                    options = listOf("考试倒计时", "成绩总览"),
                    selectedIndex = subTab,
                    onSelect = { subTab = it },
                    height = 42.dp,
                    cornerRadius = 99.dp,
                    fontSize = 14.dp,
                    useAccentForSelected = true
                )
                Spacer(modifier = Modifier.height(14.dp))
            }

            if (subTab == 0) {
                // EXAMS SUB-VIEW (Individual Pure-White Zero-Shadow Cards matching iOS)
                if (upcomingExams.isEmpty() && endedExams.isEmpty()) {
                    item(key = "exam_empty", contentType = "empty") {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(16.dp))
                                .background(palette.solidCard)
                                .padding(horizontal = 20.dp, vertical = 32.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(
                                    text = "暂无考试安排",
                                    color = palette.textPrimary,
                                    fontSize = 16.sp,
                                    fontWeight = FontWeight.SemiBold
                                )
                                Spacer(modifier = Modifier.height(6.dp))
                                Text(
                                    text = "下拉可从教务系统同步，也可点左上角 + 手动记录四六级或测验。",
                                    color = palette.textSecondary,
                                    fontSize = 13.sp
                                )
                            }
                        }
                    }
                } else {
                    itemsIndexed(
                        items = upcomingExams,
                        key = { _, item -> "up_${item.id}" },
                        contentType = { _, _ -> "examCard" }
                    ) { _, exam ->
                        IosExamCountdownCard(
                            exam = exam,
                            today = today,
                            isEnded = false,
                            onClick = { editingExam = exam }
                        )
                        Spacer(modifier = Modifier.height(10.dp))
                    }

                    if (endedExams.isNotEmpty()) {
                        item(key = "exam_ended_toggle", contentType = "sectionToggle") {
                            Spacer(modifier = Modifier.height(10.dp))
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(10.dp))
                                    .clickable { showEndedExams = !showEndedExams }
                                    .padding(horizontal = 4.dp, vertical = 6.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = "已结束考试（${endedExams.size}）",
                                    color = palette.textTertiary,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Medium,
                                    modifier = Modifier.weight(1f)
                                )
                                Text(
                                    text = if (showEndedExams) "收起" else "展开",
                                    color = palette.accent,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Medium
                                )
                            }
                        }

                        if (showEndedExams) {
                            itemsIndexed(
                                items = endedExams,
                                key = { _, item -> "end_${item.id}" },
                                contentType = { _, _ -> "examRow" }
                            ) { idx, exam ->
                                val shape = groupedRowShape(idx, endedExams.size, 18.dp)
                                Column(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(shape)
                                        .background(palette.solidCard.copy(alpha = 0.72f))
                                ) {
                                    ExamListRow(
                                        exam = exam,
                                        today = today,
                                        isEnded = true,
                                        onClick = { editingExam = exam }
                                    )
                                    if (idx < endedExams.lastIndex) {
                                        HorizontalDivider(
                                            thickness = 0.5.dp,
                                            color = palette.separator,
                                            modifier = Modifier.padding(start = 16.dp)
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                // GRADES SUB-VIEW (Virtualized 120fps LazyColumn)
                if (grades.semesters.isEmpty()) {
                    item(key = "grade_empty", contentType = "empty") {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .iosCardSurface(liquidGlassEnabled = state.liquidGlassEnabled, cornerRadius = 20.dp)
                                .padding(horizontal = 20.dp, vertical = 32.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(
                                    text = "暂无成绩记录",
                                    color = palette.textPrimary,
                                    fontSize = 16.sp,
                                    fontWeight = FontWeight.SemiBold
                                )
                                Spacer(modifier = Modifier.height(6.dp))
                                Text(
                                    text = "下拉即可从教务系统同步各学期成绩与绩点。",
                                    color = palette.textSecondary,
                                    fontSize = 13.sp
                                )
                            }
                        }
                    }
                } else {
                    // Semester Filter Pills
                    item(key = "grade_filters", contentType = "filters") {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            SemesterFilterChip(
                                label = "全部学期",
                                selected = selectedSemesterId == null,
                                onClick = { selectedSemesterId = null }
                            )
                            grades.semesters.forEach { sem ->
                                SemesterFilterChip(
                                    label = sem.code.ifBlank { "学期 ${sem.id}" },
                                    selected = selectedSemesterId == sem.id,
                                    onClick = { selectedSemesterId = sem.id }
                                )
                            }
                        }
                        Spacer(modifier = Modifier.height(12.dp))
                    }

                    // Minimalist GPA Overview Card with One-Tap Privacy Eye Toggle
                    item(key = "grade_summary", contentType = "summary") {
                        val cardShape = RoundedCornerShape(20.dp)
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(cardShape)
                                .background(palette.solidCard)
                                .border(BorderStroke(0.5.dp, palette.solidCardBorder), cardShape)
                                .padding(horizontal = 18.dp, vertical = 15.dp)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = activeSemester?.code ?: "全部学期概览",
                                    color = palette.textSecondary,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Medium,
                                    modifier = Modifier.weight(1f)
                                )
                                IconButton(
                                    onClick = { viewModel.toggleGradeHideScores() },
                                    modifier = Modifier.size(28.dp)
                                ) {
                                    Icon(
                                        imageVector = if (state.gradeHideScores) IosIcons.EyeSlash else IosIcons.Eye,
                                        contentDescription = if (state.gradeHideScores) "显示成绩" else "隐藏成绩",
                                        tint = palette.textSecondary,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                            }
                            Spacer(modifier = Modifier.height(8.dp))
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                GradeStatColumn(
                                    label = "平均绩点",
                                    value = if (state.gradeHideScores) "•••" else summaryGp,
                                    accent = true
                                )
                                GradeStatColumn(
                                    label = "已修学分",
                                    value = if (state.gradeHideScores) "••" else summaryCredits,
                                    accent = false
                                )
                                GradeStatColumn(
                                    label = "科目数",
                                    value = displayedLessons.size.toString(),
                                    accent = false
                                )
                            }
                        }
                        Spacer(modifier = Modifier.height(12.dp))
                    }

                    // Virtualized Grades Inset Grouped List (only visible rows composed!)
                    itemsIndexed(
                        items = displayedLessons,
                        key = { idx, lesson -> "${lesson.diffKey}_$idx" },
                        contentType = { _, _ -> "gradeRow" }
                    ) { idx, lesson ->
                        val shape = groupedRowShape(idx, displayedLessons.size, 18.dp)
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(shape)
                                .background(palette.solidCard)
                        ) {
                            GradeLessonRow(
                                lesson = lesson,
                                hideScores = state.gradeHideScores
                            )
                            if (idx < displayedLessons.lastIndex) {
                                HorizontalDivider(
                                    thickness = 0.5.dp,
                                    color = palette.separator,
                                    modifier = Modifier.padding(start = 16.dp)
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    if (showAddExamDialog) {
        ManualExamDialog(
            onDismiss = { showAddExamDialog = false },
            onSave = { name, typeName, date, start, end, place, seat, remark ->
                viewModel.saveManualExam(
                    ExamItem(
                        id = "manual_${UUID.randomUUID()}",
                        courseName = name,
                        examTypeName = typeName.ifBlank { "自定义考试" },
                        date = date,
                        timeStart = start,
                        timeEnd = end,
                        placeName = place,
                        seatNo = seat,
                        remark = remark,
                        finished = false,
                        source = ExamItem.SOURCE_MANUAL
                    )
                )
                showAddExamDialog = false
            }
        )
    }

    val targetExam = editingExam
    if (targetExam != null) {
        ExamMetaDialog(
            exam = targetExam,
            onDismiss = { editingExam = null },
            onSaveMeta = { seat, remark ->
                viewModel.updateExamLocalMeta(targetExam.id, seat, remark)
                editingExam = null
            },
            onDelete = if (targetExam.source == ExamItem.SOURCE_MANUAL) {
                {
                    viewModel.deleteManualExam(targetExam.id)
                    editingExam = null
                }
            } else {
                null
            }
        )
    }
}

private fun groupedRowShape(index: Int, total: Int, radius: Dp): RoundedCornerShape {
    return when {
        total <= 1 -> RoundedCornerShape(radius)
        index == 0 -> RoundedCornerShape(topStart = radius, topEnd = radius)
        index == total - 1 -> RoundedCornerShape(bottomStart = radius, bottomEnd = radius)
        else -> RoundedCornerShape(0.dp)
    }
}

@Composable
private fun IosExamCountdownCard(
    exam: ExamItem,
    today: LocalDate,
    isEnded: Boolean,
    onClick: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val days = exam.daysRemainingFrom(today)
    val cleanLocation = remember(exam.placeName, exam.seatNo) {
        deduplicateExamLocation(exam.placeName, exam.seatNo)
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(palette.solidCard)
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = exam.courseName,
                    color = if (isEnded) palette.textSecondary else palette.textPrimary,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
                Spacer(modifier = Modifier.width(8.dp))
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(99.dp))
                        .background(palette.accentSoft)
                        .padding(horizontal = 8.dp, vertical = 2.dp)
                ) {
                    Text(
                        text = exam.examTypeName.ifBlank { "期末考试" },
                        color = palette.accent,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1
                    )
                }
            }
            Spacer(modifier = Modifier.height(6.dp))
            Text(
                text = "${exam.date}  ${exam.timeRangeLabel()}",
                color = palette.textSecondary,
                fontSize = 13.sp,
                maxLines = 1
            )
            if (cleanLocation.isNotBlank()) {
                Spacer(modifier = Modifier.height(3.dp))
                Text(
                    text = cleanLocation,
                    color = palette.textTertiary,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
        Spacer(modifier = Modifier.width(12.dp))
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            val numberText = when {
                isEnded || days == null || days < 0L -> "已结束"
                days == 0L -> "今天"
                days == 1L -> "明天"
                else -> days.toString()
            }
            Text(
                text = numberText,
                color = if (isEnded) palette.textTertiary else palette.accent,
                fontSize = if (days != null && days >= 2L && !isEnded) 26.sp else 16.sp,
                fontWeight = FontWeight.Bold,
                style = TextStyle(fontFeatureSettings = "tnum")
            )
            if (days != null && days >= 2L && !isEnded) {
                Text(
                    text = "天后",
                    color = palette.textSecondary,
                    fontSize = 11.sp
                )
            }
        }
    }
}

/** Collapses duplicate campus/district/building prefixes returned by JWXT exam API
 *  (e.g. "南（三）区 南三区教学实验楼 南（三）区教学楼405" -> "南（三）区教学楼405"). */
private fun deduplicateExamLocation(placeName: String, seatNo: String): String {
    fun stripParens(s: String): String =
        s.replace("（", "").replace("）", "").replace("(", "").replace(")", "")

    fun districtPrefix(norm: String): String? {
        val idx = norm.indexOf('区')
        return if (idx in 1..5) norm.substring(0, idx + 1) else null
    }

    val tokens = placeName.trim().split(Regex("\\s+")).filter { it.isNotBlank() }
    val normTokens = tokens.map(::stripParens)
    val step1 = mutableListOf<String>()
    for (i in tokens.indices) {
        val tok = tokens[i]
        val nt = normTokens[i]
        val dominated = normTokens.indices.any { j ->
            j != i && normTokens[j].length > nt.length && normTokens[j].contains(nt)
        }
        if (!dominated && step1.none { stripParens(it).equals(nt, ignoreCase = true) }) {
            step1.add(tok)
        }
    }

    val step1Norm = step1.map(::stripParens)
    val step2 = mutableListOf<String>()
    for (i in step1.indices) {
        val tok = step1[i]
        val nt = step1Norm[i]
        val hasDigit = nt.any { it.isDigit() }
        val pref = if (!hasDigit) districtPrefix(nt) else null
        if (pref != null && step1Norm.indices.any { j -> j > i && step1Norm[j].startsWith(pref) && step1Norm[j].any { it.isDigit() } }) {
            continue
        }
        step2.add(tok)
    }

    val base = (if (step2.isNotEmpty()) step2 else step1).joinToString(" ").ifBlank { placeName.trim() }
    return if (seatNo.isNotBlank()) "$base · 座位 $seatNo" else base
}

@Composable
private fun ExamHeroCard(
    nearest: ExamItem,
    today: LocalDate,
    onClick: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val daysLeft = nearest.daysRemainingFrom(today)
    val countdownBadge = when {
        daysLeft == null -> "待考"
        daysLeft <= 0L -> "今天开考"
        daysLeft == 1L -> "明天开考"
        else -> "还有 $daysLeft 天"
    }
    val heroShape = RoundedCornerShape(22.dp)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(heroShape)
            .background(palette.solidCard)
            .border(BorderStroke(1.dp, palette.accent.copy(alpha = 0.28f)), heroShape)
            .clickable { onClick() }
            .padding(horizontal = 18.dp, vertical = 16.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "最近一场待考",
                color = palette.accent,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f)
            )
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(99.dp))
                    .background(palette.accent.copy(alpha = 0.14f))
                    .padding(horizontal = 10.dp, vertical = 4.dp)
            ) {
                Text(
                    text = countdownBadge,
                    color = palette.accent,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Bold
                )
            }
        }
        Spacer(modifier = Modifier.height(8.dp))
        Text(
            text = nearest.courseName,
            color = palette.textPrimary,
            fontSize = 20.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(modifier = Modifier.height(8.dp))
        Text(
            text = "${nearest.date}  ${nearest.timeRangeLabel()} · ${nearest.examTypeName}",
            color = palette.textSecondary,
            fontSize = 13.sp
        )
        if (nearest.placeName.isNotBlank() || nearest.seatNo.isNotBlank()) {
            Spacer(modifier = Modifier.height(4.dp))
            val loc = buildString {
                if (nearest.placeName.isNotBlank()) append(nearest.placeName)
                if (nearest.seatNo.isNotBlank()) {
                    if (isNotEmpty()) append(" · ")
                    append("座位 ${nearest.seatNo}")
                }
            }
            Text(
                text = loc,
                color = palette.textPrimary,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
        }
        if (nearest.remark.isNotBlank()) {
            Spacer(modifier = Modifier.height(4.dp))
            Text(
                text = "备注：${nearest.remark}",
                color = palette.textTertiary,
                fontSize = 12.sp,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
private fun ExamListRow(
    exam: ExamItem,
    today: LocalDate,
    isEnded: Boolean,
    onClick: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val daysLeft = exam.daysRemainingFrom(today)
    val badgeText = when {
        isEnded -> "已结束"
        daysLeft == null -> "待考"
        daysLeft <= 0L -> "今天"
        daysLeft == 1L -> "明天"
        else -> "${daysLeft}天"
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onClick() }
            .padding(horizontal = 16.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = exam.courseName,
                    color = if (isEnded) palette.textSecondary else palette.textPrimary,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
                if (exam.source == ExamItem.SOURCE_MANUAL) {
                    Spacer(modifier = Modifier.width(6.dp))
                    Text(
                        text = "手动",
                        color = palette.accent,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .background(palette.accent.copy(alpha = 0.12f))
                            .padding(horizontal = 5.dp, vertical = 1.dp)
                    )
                }
            }
            Spacer(modifier = Modifier.height(3.dp))
            Text(
                text = "${exam.date} ${exam.timeRangeLabel()}",
                color = palette.textSecondary,
                fontSize = 12.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            val loc = buildString {
                if (exam.placeName.isNotBlank()) append(exam.placeName)
                if (exam.seatNo.isNotBlank()) {
                    if (isNotEmpty()) append(" · ")
                    append("座${exam.seatNo}")
                }
            }
            if (loc.isNotBlank()) {
                Spacer(modifier = Modifier.height(2.dp))
                Text(
                    text = loc,
                    color = palette.textTertiary,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
        Spacer(modifier = Modifier.width(10.dp))
        Text(
            text = badgeText,
            color = if (isEnded) palette.textTertiary else palette.accent,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold
        )
    }
}

@Composable
private fun SemesterFilterChip(
    label: String,
    selected: Boolean,
    onClick: () -> Unit
) {
    val palette = LocalGlassPalette.current
    val liquidGlass = LocalLiquidGlassEnabled.current
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val pillShape = RoundedCornerShape(99.dp)
    Box(
        modifier = Modifier
            .iosGlassPebbleSurface(
                liquidGlassEnabled = liquidGlass,
                shape = pillShape,
                isPressed = isPressed,
                accentFill = if (selected) palette.accent else null
            )
            .clickable(
                interactionSource = interactionSource,
                indication = null,
                onClick = onClick
            )
            .padding(horizontal = 13.dp, vertical = 7.dp)
    ) {
        Text(
            text = label,
            color = if (selected) Color.White else palette.textPrimary,
            fontSize = 12.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
        )
    }
}

@Composable
private fun GradeStatColumn(
    label: String,
    value: String,
    accent: Boolean
) {
    val palette = LocalGlassPalette.current
    Column(horizontalAlignment = Alignment.Start) {
        Text(
            text = value,
            color = if (accent) palette.accent else palette.textPrimary,
            fontSize = 24.sp,
            fontWeight = FontWeight.Bold,
            letterSpacing = (-0.5).sp
        )
        Spacer(modifier = Modifier.height(2.dp))
        Text(
            text = label,
            color = palette.textSecondary,
            fontSize = 12.sp
        )
    }
}

@Composable
private fun GradeLessonRow(
    lesson: GradeLesson,
    hideScores: Boolean
) {
    val palette = LocalGlassPalette.current
    val scoreColor = when {
        hideScores -> palette.textSecondary
        !lesson.passed -> palette.danger
        else -> palette.textPrimary
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = lesson.courseName,
                color = palette.textPrimary,
                fontSize = 15.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Spacer(modifier = Modifier.height(3.dp))
            val metaParts = buildList {
                add("${lesson.creditText} 学分")
                if (lesson.courseType.isNotBlank()) add(lesson.courseType)
                if (lesson.hasRetake) add("含补考")
            }
            Text(
                text = metaParts.joinToString(" · "),
                color = palette.textSecondary,
                fontSize = 12.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Spacer(modifier = Modifier.width(12.dp))
        Column(horizontalAlignment = Alignment.End) {
            Text(
                text = if (hideScores) "••" else lesson.scoreText.ifBlank { "--" },
                color = scoreColor,
                fontSize = 16.sp,
                fontWeight = FontWeight.Bold
            )
            Spacer(modifier = Modifier.height(2.dp))
            Text(
                text = if (hideScores) "绩点 ••" else "绩点 ${lesson.gpText}",
                color = if (!hideScores && !lesson.passed) palette.danger else palette.textTertiary,
                fontSize = 11.sp
            )
        }
    }
}

@Composable
private fun ManualExamDialog(
    onDismiss: () -> Unit,
    onSave: (name: String, type: String, date: String, start: String, end: String, place: String, seat: String, remark: String) -> Unit
) {
    val palette = LocalGlassPalette.current
    var name by remember { mutableStateOf("") }
    var typeName by remember { mutableStateOf("四六级 / 测验") }
    var date by remember { mutableStateOf(LocalDate.now().plusDays(7).toString()) }
    var start by remember { mutableStateOf("09:00") }
    var end by remember { mutableStateOf("11:00") }
    var place by remember { mutableStateOf("") }
    var seat by remember { mutableStateOf("") }
    var remark by remember { mutableStateOf("") }

    val validDate = runCatching { LocalDate.parse(date.trim()) }.isSuccess
    val canSave = name.trim().isNotEmpty() && validDate

    LiquidGlassDialogCard(onDismissRequest = onDismiss) {
        Column(modifier = Modifier.fillMaxWidth()) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(40.dp)
            ) {
                Text(
                    text = "手动添加考试",
                    color = palette.textPrimary,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.align(Alignment.Center)
                )
                IosCircleIconButton(
                    icon = IosIcons.Close,
                    contentDescription = "关闭",
                    onClick = onDismiss,
                    tint = palette.textSecondary,
                    circleSize = 34.dp,
                    modifier = Modifier.align(Alignment.CenterEnd)
                )
            }
            Spacer(modifier = Modifier.height(10.dp))
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = 380.dp)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    singleLine = true,
                    label = { Text("科目名称*") },
                    placeholder = { Text("例如 英语四级 / 阶段测验") },
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = date,
                    onValueChange = { date = it },
                    singleLine = true,
                    label = { Text("考试日期* (YYYY-MM-DD)") },
                    isError = date.isNotBlank() && !validDate,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = start,
                        onValueChange = { start = it },
                        singleLine = true,
                        label = { Text("开始") },
                        modifier = Modifier.weight(1f)
                    )
                    OutlinedTextField(
                        value = end,
                        onValueChange = { end = it },
                        singleLine = true,
                        label = { Text("结束") },
                        modifier = Modifier.weight(1f)
                    )
                }
                OutlinedTextField(
                    value = place,
                    onValueChange = { place = it },
                    singleLine = true,
                    label = { Text("考场教室") },
                    modifier = Modifier.fillMaxWidth()
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = seat,
                        onValueChange = { seat = it },
                        singleLine = true,
                        label = { Text("座位号") },
                        modifier = Modifier.weight(1f)
                    )
                    OutlinedTextField(
                        value = typeName,
                        onValueChange = { typeName = it },
                        singleLine = true,
                        label = { Text("类型") },
                        modifier = Modifier.weight(1f)
                    )
                }
                OutlinedTextField(
                    value = remark,
                    onValueChange = { remark = it },
                    singleLine = true,
                    label = { Text("备注（如准考证/物品）") },
                    modifier = Modifier.fillMaxWidth()
                )
            }
            Spacer(modifier = Modifier.height(14.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                LiquidGlassPillButton(
                    text = "取消",
                    onClick = onDismiss,
                    primary = false,
                    tint = palette.textSecondary,
                    height = 44.dp,
                    modifier = Modifier.weight(1f)
                )
                LiquidGlassPillButton(
                    text = "保存",
                    onClick = { onSave(name.trim(), typeName.trim(), date.trim(), start.trim(), end.trim(), place.trim(), seat.trim(), remark.trim()) },
                    primary = true,
                    enabled = canSave,
                    height = 44.dp,
                    modifier = Modifier.weight(1f)
                )
            }
        }
    }
}

@Composable
private fun ExamMetaDialog(
    exam: ExamItem,
    onDismiss: () -> Unit,
    onSaveMeta: (seatNo: String, remark: String) -> Unit,
    onDelete: (() -> Unit)?
) {
    val palette = LocalGlassPalette.current
    var seat by remember(exam.id) { mutableStateOf(exam.seatNo) }
    var remark by remember(exam.id) { mutableStateOf(exam.remark) }

    LiquidGlassDialogCard(onDismissRequest = onDismiss) {
        Column(modifier = Modifier.fillMaxWidth()) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(42.dp)
            ) {
                Text(
                    text = exam.courseName,
                    color = palette.textPrimary,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier
                        .align(Alignment.CenterStart)
                        .padding(end = 44.dp)
                )
                IosCircleIconButton(
                    icon = IosIcons.Close,
                    contentDescription = "关闭",
                    onClick = onDismiss,
                    tint = palette.textSecondary,
                    circleSize = 34.dp,
                    modifier = Modifier.align(Alignment.CenterEnd)
                )
            }
            Spacer(modifier = Modifier.height(6.dp))
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(
                    text = "${exam.date} ${exam.timeRangeLabel()}\n${exam.placeName.ifBlank { "考场待定" }}",
                    fontSize = 13.sp,
                    color = palette.textSecondary
                )
                OutlinedTextField(
                    value = seat,
                    onValueChange = { seat = it },
                    singleLine = true,
                    label = { Text("座位号（本地保存，同步不覆盖）") },
                    placeholder = { Text("例如 18") },
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = remark,
                    onValueChange = { remark = it },
                    singleLine = false,
                    maxLines = 3,
                    label = { Text("考前备注") },
                    placeholder = { Text("例如 带2B铅笔、计算器") },
                    modifier = Modifier.fillMaxWidth()
                )
            }
            Spacer(modifier = Modifier.height(14.dp))
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                if (onDelete != null) {
                    LiquidGlassPillButton(
                        text = "删除",
                        onClick = onDelete,
                        primary = false,
                        tint = palette.danger,
                        height = 44.dp,
                        modifier = Modifier.weight(1f)
                    )
                } else {
                    LiquidGlassPillButton(
                        text = "取消",
                        onClick = onDismiss,
                        primary = false,
                        tint = palette.textSecondary,
                        height = 44.dp,
                        modifier = Modifier.weight(1f)
                    )
                }
                LiquidGlassPillButton(
                    text = "保存",
                    onClick = { onSaveMeta(seat, remark) },
                    primary = true,
                    height = 44.dp,
                    modifier = Modifier.weight(1f)
                )
            }
        }
    }
}
