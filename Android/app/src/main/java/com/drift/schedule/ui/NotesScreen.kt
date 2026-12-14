package com.drift.schedule.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.drift.schedule.data.NoteScope
import com.drift.schedule.ui.theme.IosIcons
import com.drift.schedule.ui.theme.IosPillTextField
import com.drift.schedule.ui.theme.LocalGlassPalette

private data class EditableNoteItem(
    val scope: NoteScope,
    val key: String,
    val title: String,
    val subtitle: String,
    val content: String
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NotesScreen(
    state: ScheduleUiState,
    viewModel: ScheduleViewModel,
    bottomContentPadding: Dp
) {
    val palette = LocalGlassPalette.current
    var editingItem by remember { mutableStateOf<EditableNoteItem?>(null) }

    val sessionItems = remember(state.notes.sessionNotes) {
        state.notes.sessionNotes.entries.map { (key, value) ->
            val parts = key.split("|")
            val dateStr = parts.getOrNull(0).orEmpty()
            val startSec = parts.getOrNull(1).orEmpty()
            val endSec = parts.getOrNull(2).orEmpty()
            val courseTitle = parts.drop(3).joinToString("|").ifBlank { key }
            val sectionText = if (startSec == endSec) "第${startSec}节" else "第${startSec}–${endSec}节"
            EditableNoteItem(
                scope = NoteScope.SESSION,
                key = key,
                title = courseTitle,
                subtitle = "$dateStr · $sectionText",
                content = value
            )
        }.sortedByDescending { it.key }
    }

    val courseItems = remember(state.notes.courseNotes) {
        state.notes.courseNotes.entries.map { (key, value) ->
            EditableNoteItem(
                scope = NoteScope.COURSE,
                key = key,
                title = key,
                subtitle = "整门课程通用备注",
                content = value
            )
        }.sortedBy { it.title }
    }

    LazyColumn(
        modifier = Modifier
            .fillMaxSize()
            .background(palette.background)
            .statusBarsPadding(),
        contentPadding = PaddingValues(
            start = 16.dp,
            end = 16.dp,
            top = 22.dp,
            bottom = bottomContentPadding + 20.dp
        ),
        verticalArrangement = Arrangement.spacedBy(18.dp)
    ) {
        item {
            Column(modifier = Modifier.padding(horizontal = 4.dp)) {
                Text(
                    text = "备注",
                    color = palette.textPrimary,
                    fontSize = 30.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.6).sp
                )
                Spacer(modifier = Modifier.height(2.dp))
                Text(
                    text = "课程备注独立保存于本机，教务同步不会覆盖。",
                    color = palette.textSecondary,
                    fontSize = 13.sp
                )
            }
        }

        if (sessionItems.isEmpty() && courseItems.isEmpty()) {
            item {
                val shape = RoundedCornerShape(16.dp)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(shape)
                        .background(palette.solidCard)
                        .border(BorderStroke(0.5.dp, palette.solidCardBorder), shape)
                        .padding(vertical = 44.dp, horizontal = 24.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(
                        imageVector = IosIcons.PencilLine,
                        contentDescription = null,
                        tint = palette.textTertiary,
                        modifier = Modifier.size(34.dp)
                    )
                    Spacer(modifier = Modifier.height(10.dp))
                    Text(
                        text = "暂无课程备注",
                        color = palette.textPrimary,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                    Spacer(modifier = Modifier.height(4.dp))
                    Text(
                        text = "在「课表」页轻点任意课程卡片即可添加单次或整门课备注。",
                        color = palette.textSecondary,
                        fontSize = 13.sp
                    )
                }
            }
        } else {
            if (sessionItems.isNotEmpty()) {
                item {
                    NotesGroupCard(
                        sectionTitle = "单次课程备注（${sessionItems.size}）",
                        items = sessionItems,
                        onEdit = { editingItem = it },
                        onDelete = { viewModel.saveNoteByKey(it.scope, it.key, "") }
                    )
                }
            }

            if (courseItems.isNotEmpty()) {
                item {
                    NotesGroupCard(
                        sectionTitle = "整门课程备注（${courseItems.size}）",
                        items = courseItems,
                        onEdit = { editingItem = it },
                        onDelete = { viewModel.saveNoteByKey(it.scope, it.key, "") }
                    )
                }
            }
        }
    }

    val currentEdit = editingItem
    if (currentEdit != null) {
        val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        var text by remember(currentEdit) { mutableStateOf(currentEdit.content) }
        ModalBottomSheet(
            onDismissRequest = { editingItem = null },
            sheetState = sheetState,
            containerColor = palette.solidCard
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .navigationBarsPadding()
                    .padding(horizontal = 20.dp, vertical = 8.dp)
            ) {
                Text(
                    text = currentEdit.title,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = palette.textPrimary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Spacer(modifier = Modifier.height(2.dp))
                Text(
                    text = currentEdit.subtitle,
                    fontSize = 12.sp,
                    color = palette.textSecondary
                )
                Spacer(modifier = Modifier.height(12.dp))
                IosPillTextField(
                    value = text,
                    onValueChange = { text = it },
                    placeholder = "编辑备注内容",
                    singleLine = false,
                    minLines = 3,
                    maxLines = 6
                )
                Spacer(modifier = Modifier.height(14.dp))
                Row(modifier = Modifier.fillMaxWidth()) {
                    TextButton(
                        onClick = {
                            viewModel.saveNoteByKey(currentEdit.scope, currentEdit.key, "")
                            editingItem = null
                        }
                    ) {
                        Text("删除备注", color = palette.danger)
                    }
                    Spacer(modifier = Modifier.weight(1f))
                    Button(
                        onClick = {
                            viewModel.saveNoteByKey(currentEdit.scope, currentEdit.key, text)
                            editingItem = null
                        }
                    ) {
                        Text("保存")
                    }
                }
                Spacer(modifier = Modifier.height(8.dp))
            }
        }
    }
}

@Composable
private fun NotesGroupCard(
    sectionTitle: String,
    items: List<EditableNoteItem>,
    onEdit: (EditableNoteItem) -> Unit,
    onDelete: (EditableNoteItem) -> Unit
) {
    val palette = LocalGlassPalette.current
    val shape = RoundedCornerShape(16.dp)
    Column(modifier = Modifier.fillMaxWidth()) {
        Text(
            text = sectionTitle,
            color = palette.textSecondary,
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium,
            modifier = Modifier.padding(start = 12.dp, bottom = 6.dp)
        )
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(shape)
                .background(palette.solidCard)
                .border(BorderStroke(0.5.dp, palette.solidCardBorder), shape)
        ) {
            items.forEachIndexed { index, item ->
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onEdit(item) }
                        .padding(start = 16.dp, end = 6.dp, top = 12.dp, bottom = 12.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = item.title,
                            color = palette.textPrimary,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        Spacer(modifier = Modifier.height(2.dp))
                        Text(
                            text = item.subtitle,
                            color = palette.textTertiary,
                            fontSize = 11.sp,
                            maxLines = 1
                        )
                        Spacer(modifier = Modifier.height(4.dp))
                        Text(
                            text = item.content,
                            color = palette.textSecondary,
                            fontSize = 13.sp,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    Spacer(modifier = Modifier.width(6.dp))
                    IconButton(onClick = { onDelete(item) }) {
                        Icon(
                            imageVector = IosIcons.Trash,
                            contentDescription = "删除备注",
                            tint = palette.textTertiary,
                            modifier = Modifier.size(19.dp)
                        )
                    }
                }
                if (index < items.lastIndex) {
                    HorizontalDivider(
                        thickness = 0.5.dp,
                        color = palette.separator,
                        modifier = Modifier.padding(horizontal = 16.dp)
                    )
                }
            }
        }
    }
}
