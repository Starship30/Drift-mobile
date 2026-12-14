package com.drift.schedule.data

import android.content.Context
import org.json.JSONObject
import java.io.File
import java.time.format.DateTimeFormatter

enum class NoteScope {
    SESSION, // Bound to a specific date + section + title
    COURSE   // Bound to the whole course title across all dates
}

data class ResolvedCourseNote(
    val text: String,
    val scope: NoteScope
)

data class CourseNotesSnapshot(
    val sessionNotes: Map<String, String> = emptyMap(),
    val courseNotes: Map<String, String> = emptyMap()
) {
    fun resolveFor(event: CourseEvent): ResolvedCourseNote? {
        val sessionKey = CourseNoteRepository.sessionKey(event)
        sessionNotes[sessionKey]?.takeIf { it.isNotBlank() }?.let {
            return ResolvedCourseNote(text = it, scope = NoteScope.SESSION)
        }
        courseNotes[event.title]?.takeIf { it.isNotBlank() }?.let {
            return ResolvedCourseNote(text = it, scope = NoteScope.COURSE)
        }
        return null
    }

    fun sessionNoteFor(event: CourseEvent): String {
        return sessionNotes[CourseNoteRepository.sessionKey(event)].orEmpty()
    }

    fun courseNoteFor(event: CourseEvent): String {
        return courseNotes[event.title].orEmpty()
    }
}

/**
 * Independent storage for user course notes (`filesDir/course_notes.json`).
 * Completely isolated from `hsnu_schedule_cache.json` so school sync never overwrites notes.
 */
class CourseNoteRepository(private val context: Context) {

    private val notesFile: File
        get() = File(context.filesDir, NOTES_FILE_NAME)

    fun loadAll(): CourseNotesSnapshot {
        val file = notesFile
        if (!file.exists()) return CourseNotesSnapshot()
        return runCatching {
            val root = JSONObject(file.readText(Charsets.UTF_8))
            val sessionObj = root.optJSONObject("sessionNotes")
            val courseObj = root.optJSONObject("courseNotes")
            val sessions = linkedMapOf<String, String>()
            val courses = linkedMapOf<String, String>()
            if (sessionObj != null) {
                val keys = sessionObj.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    val v = sessionObj.optString(k, "").trim()
                    if (v.isNotEmpty()) sessions[k] = v
                }
            }
            if (courseObj != null) {
                val keys = courseObj.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    val v = courseObj.optString(k, "").trim()
                    if (v.isNotEmpty()) courses[k] = v
                }
            }
            CourseNotesSnapshot(sessionNotes = sessions, courseNotes = courses)
        }.getOrDefault(CourseNotesSnapshot())
    }

    fun saveNote(event: CourseEvent, scope: NoteScope, noteText: String): CourseNotesSnapshot {
        val current = loadAll()
        val sessions = current.sessionNotes.toMutableMap()
        val courses = current.courseNotes.toMutableMap()
        val trimmed = noteText.trim()

        when (scope) {
            NoteScope.SESSION -> {
                val key = sessionKey(event)
                if (trimmed.isEmpty()) sessions.remove(key) else sessions[key] = trimmed
            }
            NoteScope.COURSE -> {
                val key = event.title
                if (trimmed.isEmpty()) courses.remove(key) else courses[key] = trimmed
            }
        }

        val updated = CourseNotesSnapshot(sessionNotes = sessions, courseNotes = courses)
        persist(updated)
        return updated
    }

    fun deleteNote(event: CourseEvent, scope: NoteScope): CourseNotesSnapshot {
        return saveNote(event, scope, "")
    }

    fun saveNoteByKey(scope: NoteScope, key: String, noteText: String): CourseNotesSnapshot {
        val current = loadAll()
        val sessions = current.sessionNotes.toMutableMap()
        val courses = current.courseNotes.toMutableMap()
        val trimmed = noteText.trim()
        when (scope) {
            NoteScope.SESSION -> if (trimmed.isEmpty()) sessions.remove(key) else sessions[key] = trimmed
            NoteScope.COURSE -> if (trimmed.isEmpty()) courses.remove(key) else courses[key] = trimmed
        }
        val updated = CourseNotesSnapshot(sessionNotes = sessions, courseNotes = courses)
        persist(updated)
        return updated
    }

    private fun persist(snapshot: CourseNotesSnapshot) {
        val root = JSONObject().apply {
            put("sessionNotes", JSONObject(snapshot.sessionNotes))
            put("courseNotes", JSONObject(snapshot.courseNotes))
        }
        val tmp = File(context.filesDir, "$NOTES_FILE_NAME.tmp")
        tmp.writeText(root.toString(), Charsets.UTF_8)
        if (!tmp.renameTo(notesFile)) {
            notesFile.writeText(root.toString(), Charsets.UTF_8)
            tmp.delete()
        }
    }

    companion object {
        private const val NOTES_FILE_NAME = "course_notes.json"

        fun sessionKey(event: CourseEvent): String {
            val dateStr = event.start.toLocalDate().format(DateTimeFormatter.ISO_LOCAL_DATE)
            return "$dateStr|${event.startSection}|${event.endSection}|${event.title}"
        }
    }
}
