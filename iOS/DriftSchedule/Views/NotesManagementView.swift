import SwiftUI

private struct EditableNoteItem: Identifiable {
    let scope: NoteScope
    let key: String
    let title: String
    let subtitle: String
    let content: String

    var id: String { "\(scope.rawValue)|\(key)" }
}

struct NotesManagementView: View {
    @ObservedObject var viewModel: ScheduleViewModel
    @State private var editingItem: EditableNoteItem? = nil

    private var hasWallpaper: Bool { viewModel.appBackgroundImage != nil }

    private var sessionItems: [EditableNoteItem] {
        viewModel.notes.sessionNotes.map { (key, value) in
            let parts = key.split(separator: "|").map(String.init)
            let dateStr = parts.first ?? ""
            let startSec = parts.count > 1 ? parts[1] : ""
            let endSec = parts.count > 2 ? parts[2] : ""
            let courseTitle = parts.count > 3 ? parts.dropFirst(3).joined(separator: "|") : key
            let sectionText = startSec == endSec ? "第\(startSec)节" : "第\(startSec)–\(endSec)节"
            return EditableNoteItem(
                scope: .session,
                key: key,
                title: courseTitle.isEmpty ? key : courseTitle,
                subtitle: dateStr.isEmpty ? sectionText : "\(dateStr) · \(sectionText)",
                content: value
            )
        }
        .sorted { $0.key > $1.key }
    }

    private var courseItems: [EditableNoteItem] {
        viewModel.notes.courseNotes.map { (key, value) in
            EditableNoteItem(
                scope: .course,
                key: key,
                title: key,
                subtitle: "整门课程通用备注",
                content: value
            )
        }
        .sorted { $0.title < $1.title }
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.yellow.gradient)
                            .frame(width: 60, height: 60)
                        Image(systemName: "note.text")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    Text("课程备注")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.primary)
                    Text("课程备注独立保存于本机，教务同步不会覆盖。在课表页轻点任意课程卡片即可新增单次或整门课备注。")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            .listRowBackground(rowBg)

            if sessionItems.isEmpty && courseItems.isEmpty {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "pencil.and.outline")
                            .font(.system(size: 30))
                            .foregroundStyle(.secondary)
                        Text("暂无课程备注")
                            .font(.headline)
                        Text("轻点课表中的任意课程卡片即可添加单次作业提醒或整门课通用备注")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                }
                .listRowBackground(rowBg)
            } else {
                if !sessionItems.isEmpty {
                    Section("单次课程备注（\(sessionItems.count)）") {
                        ForEach(sessionItems) { item in
                            noteRow(item)
                        }
                    }
                    .listRowBackground(rowBg)
                }

                if !courseItems.isEmpty {
                    Section("整门课程备注（\(courseItems.count)）") {
                        ForEach(courseItems) { item in
                            noteRow(item)
                        }
                    }
                    .listRowBackground(rowBg)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(hasWallpaper ? .hidden : .visible)
        .navigationTitle("课程备注")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingItem) { item in
            NoteEditSheet(item: item, viewModel: viewModel)
        }
    }

    private func noteRow(_ item: EditableNoteItem) -> some View {
        Button {
            editingItem = item
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(item.content)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) {
                viewModel.saveNoteByKey(scope: item.scope, key: item.key, text: "")
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private var rowBg: some View {
        if hasWallpaper {
            Color.clear.adaptiveGlass(in: Rectangle(), enabled: viewModel.liquidGlassEnabled)
        } else {
            Color(uiColor: .secondarySystemGroupedBackground)
        }
    }
}

private struct NoteEditSheet: View {
    let item: EditableNoteItem
    @ObservedObject var viewModel: ScheduleViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft: String

    init(item: EditableNoteItem, viewModel: ScheduleViewModel) {
        self.item = item
        self.viewModel = viewModel
        _draft = State(initialValue: item.content)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text(item.title), footer: Text(item.subtitle)) {
                    TextEditor(text: $draft)
                        .frame(minHeight: 140)
                }

                Section {
                    Button("删除此备注", role: .destructive) {
                        viewModel.saveNoteByKey(scope: item.scope, key: item.key, text: "")
                        dismiss()
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
            .navigationTitle("编辑备注")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        viewModel.saveNoteByKey(scope: item.scope, key: item.key, text: draft)
                        dismiss()
                    }
                }
            }
        }
    }
}
