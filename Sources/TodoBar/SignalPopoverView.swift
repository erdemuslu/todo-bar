import AppKit
import SwiftUI
import TodoBarCore

struct SignalPopoverView: View {
    @ObservedObject var model: AppModel

    @State private var newTaskText = ""
    @State private var selectedCategory = ""
    @State private var isTypingCategory = false
    @State private var typedCategory = ""
    @State private var showCompleted = false
    @State private var showsSettings: Bool
    @State private var showResetConfirmation = false
    @FocusState private var taskFieldFocused: Bool
    @FocusState private var categoryFieldFocused: Bool
    @Namespace private var tabUnderline

    init(model: AppModel, startsInSettings: Bool = false) {
        self._model = ObservedObject(wrappedValue: model)
        self._showsSettings = State(initialValue: startsInSettings)
    }

    var body: some View {
        ZStack {
            SignalTheme.background
            if showsSettings {
                settingsView
            } else {
                mainView
            }
        }
        .frame(width: 360, height: 520)
        .preferredColorScheme(.dark)
        .onAppear {
            model.refresh()
            syncCategory()
            focusAddField()
        }
        .onChange(of: model.categoryFingerprint) { _, _ in
            syncCategory()
        }
        .onChange(of: model.state) { _, state in
            if state == .ready { focusAddField() }
        }
        .onChange(of: isTypingCategory) { _, typing in
            if typing {
                DispatchQueue.main.async { categoryFieldFocused = true }
            }
        }
        .onChange(of: showsSettings) { _, settings in
            if !settings { focusAddField() }
        }
        .alert(L10n.string("Reset folder selection?"), isPresented: $showResetConfirmation) {
            Button(L10n.string("Cancel"), role: .cancel) {}
            Button(L10n.string("Reset"), role: .destructive) {
                showsSettings = false
                model.resetWorkspaceSettings()
            }
        } message: {
            Text(L10n.string("The app forgets the remembered folder and the last file selection. Markdown files on disk are untouched."))
        }
    }

    // MARK: - Main

    private var mainView: some View {
        VStack(spacing: 0) {
            header
            if model.state == .ready, model.taskDocuments.count > 1 {
                tabsRow
            } else {
                Rectangle()
                    .fill(SignalTheme.line)
                    .frame(height: 1)
            }
            banners
            content
            if model.state == .ready {
                composer
            }
        }
    }

    private var header: some View {
        HStack(spacing: 4) {
            HStack(spacing: 5) {
                Circle()
                    .fill(SignalTheme.accent)
                    .frame(width: 5, height: 5)
                    .shadow(color: SignalTheme.accent.opacity(0.7), radius: 4)

                Text(model.workspaceName.uppercased())
                    .font(SignalTheme.mono)
                    .tracking(1.4)
                    .foregroundStyle(SignalTheme.faint)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .help(model.lastKnownPath)

            Spacer(minLength: 4)

            SignalIconButton(
                systemName: "folder",
                help: L10n.string("Reveal in Finder")
            ) {
                model.revealInFinder()
            }

            SignalIconButton(
                systemName: "arrow.clockwise",
                help: L10n.string("Refresh (⌘R)"),
                shortcut: "r"
            ) {
                model.refresh()
            }

            SignalIconButton(
                systemName: "gearshape",
                help: L10n.string("Settings (⌘,)"),
                shortcut: ","
            ) {
                openSettings()
            }

            moreMenu
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
    }

    private var moreMenu: some View {
        Menu {
            Button(L10n.string("Settings…")) { openSettings() }
            Divider()
            Button(L10n.string("Change Folder…")) { model.chooseWorkspace() }
                .keyboardShortcut("o", modifiers: .command)
            Button(L10n.string("Create New Structure…")) { model.createWorkspace() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Divider()
            Button(L10n.string("Quit")) { NSApp.terminate(nil) }
                .keyboardShortcut("q", modifiers: .command)
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13))
                .foregroundStyle(SignalTheme.faint)
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L10n.string("More"))
        .accessibilityLabel(L10n.string("More"))
    }

    private var activeListTitle: String {
        model.selectedDocument?.title ?? ""
    }

    // MARK: - List tabs

    private var tabsRow: some View {
        ZStack(alignment: .bottom) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 18) {
                        ForEach(Array(model.taskDocuments.enumerated()), id: \.element.id) { index, document in
                            tabButton(document, index: index)
                                .id(document.id)
                        }
                    }
                    .padding(.horizontal, 10)
                }
                .scrollIndicators(.never)
                .onAppear {
                    guard let id = model.selectedDocumentID else { return }
                    proxy.scrollTo(id, anchor: .center)
                }
                .onChange(of: model.selectedDocumentID) { _, id in
                    guard let id else { return }
                    withAnimation(.easeOut(duration: 0.24)) {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }

            Rectangle()
                .fill(SignalTheme.line)
                .frame(height: 1)
        }
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    private func tabButton(_ document: WorkspaceDocument, index: Int) -> some View {
        let active = document.id == model.selectedDocumentID

        return Button {
            model.selectDocument(document)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(document.title.uppercased())
                        .font(SignalTheme.mono)
                        .tracking(1.2)
                        .lineLimit(1)
                    Text(String(format: "%02ld", document.openTaskCount))
                        .font(SignalTheme.monoSmall)
                        .offset(y: -2)
                }
                .foregroundStyle(active ? SignalTheme.foreground : SignalTheme.faint)

                if active {
                    Rectangle()
                        .fill(SignalTheme.accent)
                        .frame(height: 1)
                        .matchedGeometryEffect(id: "tabUnderline", in: tabUnderline)
                } else {
                    Color.clear
                        .frame(height: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(SignalShortcut(shortcut: index < 9 ? KeyEquivalent(Character("\(index + 1)")) : nil))
        .animation(.easeOut(duration: 0.24), value: model.selectedDocumentID)
        .accessibilityLabel(document.title)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    // MARK: - Banners

    @ViewBuilder
    private var banners: some View {
        if let error = model.errorMessage {
            banner(error, color: SignalTheme.danger) { model.errorMessage = nil }
        }
        if let notice = model.noticeMessage {
            banner(notice, color: SignalTheme.accent) { model.noticeMessage = nil }
        }
    }

    private func banner(_ text: String, color: Color, dismiss: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10))
                .foregroundStyle(color)
            Text(text)
                .font(SignalTheme.callout)
                .foregroundStyle(SignalTheme.dim)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 9))
                    .foregroundStyle(SignalTheme.faint)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.string("Dismiss warning"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.white.opacity(0.035))
        .overlay(alignment: .top) {
            Rectangle().fill(SignalTheme.line).frame(height: 1)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(SignalTheme.line).frame(height: 1)
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .ready:
            taskList
        case .needsWorkspace:
            onboarding(isFirstRun: true)
        case .needsScaffold:
            scaffoldOnboarding
        case .unavailable:
            onboarding(isFirstRun: false)
        }
    }

    @ViewBuilder
    private var taskList: some View {
        if visibleOpenTasks.isEmpty && visibleCompletedTasks.isEmpty {
            emptyState
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(orderedSections) { section in
                        let openTasks = section.tasks.filter {
                            !$0.status.isCompleted && isVisible($0)
                        }
                        if !openTasks.isEmpty {
                            sectionHeader(section.title, count: openTasks.count)
                            ForEach(openTasks) { task in
                                row(task)
                            }
                        }
                    }

                    completedSection
                }
                .padding(.horizontal, 8)
                .padding(.top, 4)
                .padding(.bottom, 10)
            }
            .scrollIndicators(.never)
            .animation(.easeOut(duration: 0.2), value: listFingerprint)
        }
    }

    private func row(_ task: TaskItem) -> some View {
        SignalTaskRow(
            task: task,
            onSetCompleted: { completed in
                withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) {
                    model.setCompleted(task, completed: completed)
                }
            },
            onSetCancelled: { cancelled in
                withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) {
                    model.setCancelled(task, cancelled: cancelled)
                }
            },
            onDelete: {
                withAnimation(.easeOut(duration: 0.2)) {
                    model.delete(task)
                }
            }
        )
        .padding(.leading, subtaskIndent(task))
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func sectionHeader(_ title: String, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(categoryLabel(title))
                .font(SignalTheme.monoSmall)
                .tracking(1.8)
                .foregroundStyle(SignalTheme.faint)
                .lineLimit(1)
            Rectangle()
                .fill(SignalTheme.line)
                .frame(height: 1)
            Text(String(format: "%02ld", count))
                .font(SignalTheme.monoSmall)
                .foregroundStyle(SignalTheme.faint)
        }
        .padding(.horizontal, 4)
        .padding(.top, 14)
        .padding(.bottom, 2)
    }

    @ViewBuilder
    private var completedSection: some View {
        let completed = visibleCompletedTasks
        if !completed.isEmpty {
            Button {
                withAnimation(.easeOut(duration: 0.2)) {
                    showCompleted.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 7, weight: .semibold))
                        .rotationEffect(.degrees(showCompleted ? 90 : 0))
                    Text(L10n.string("Completed").uppercased())
                        .font(SignalTheme.monoSmall)
                        .tracking(1.8)
                    Text(String(format: "%02ld", completed.count))
                        .font(SignalTheme.monoSmall)
                        .foregroundStyle(SignalTheme.accent)
                    Rectangle()
                        .fill(SignalTheme.line)
                        .frame(height: 1)
                }
                .foregroundStyle(SignalTheme.faint)
                .padding(.horizontal, 4)
                .padding(.top, 16)
                .padding(.bottom, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showCompleted {
                ForEach(completed) { task in
                    row(task)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Text(L10n.string("No tasks yet").uppercased())
                .font(SignalTheme.monoLarge)
                .tracking(1.8)
                .foregroundStyle(SignalTheme.faint)
            Text(L10n.string("Type below and press ⏎ to add."))
                .font(SignalTheme.callout)
                .foregroundStyle(SignalTheme.faint)
        }
        .padding(.bottom, 20)
    }

    private var orderedSections: [TaskSection] {
        let sections = (model.document?.sections ?? []).filter { $0.categoryLineIndex != nil }
        guard let focusIndex = sections.firstIndex(where: { isFocusCategory($0.title) }) else {
            return sections
        }
        var ordered = sections
        let focus = ordered.remove(at: focusIndex)
        ordered.insert(focus, at: 0)
        return ordered
    }

    private func isFocusCategory(_ title: String) -> Bool {
        title.localizedCaseInsensitiveContains("Focus")
    }

    private func categoryLabel(_ title: String) -> String {
        var text = title.trimmingCharacters(in: .whitespaces)
        while let first = text.first, !first.isLetter, !first.isNumber {
            text.removeFirst()
            text = text.trimmingCharacters(in: .whitespaces)
        }
        return text.uppercased(with: Locale.current)
    }

    private func isVisible(_ task: TaskItem) -> Bool {
        !task.isBlank && task.categoryLineIndex != nil
    }

    private func subtaskIndent(_ task: TaskItem) -> CGFloat {
        let width = task.indent.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
        return CGFloat(min(width / 4, 3)) * 12
    }

    private var visibleOpenTasks: [TaskItem] {
        (model.document?.openTasks ?? []).filter(isVisible)
    }

    private var visibleCompletedTasks: [TaskItem] {
        (model.document?.completedTasks ?? []).filter(isVisible)
    }

    private var listFingerprint: String {
        let open = visibleOpenTasks.map(\.id).joined(separator: "|")
        let done = visibleCompletedTasks.map(\.id).joined(separator: "|")
        return "\(open)#\(done)"
    }

    // MARK: - Composer

    private var composer: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(SignalTheme.line)
                .frame(height: 1)

            HStack(spacing: 7) {
                Text(">")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(SignalTheme.accent)

                TextField("", text: $newTaskText)
                    .textFieldStyle(.plain)
                    .font(SignalTheme.body)
                    .foregroundStyle(SignalTheme.foreground)
                    .tint(SignalTheme.accent)
                    .focused($taskFieldFocused)
                    .onSubmit(addTask)
                    .overlay(alignment: .leading) {
                        if newTaskText.isEmpty {
                            Text(L10n.string("Add a task…"))
                                .font(SignalTheme.body)
                                .foregroundStyle(SignalTheme.faint)
                                .allowsHitTesting(false)
                        }
                    }

                if isTypingCategory {
                    TextField("", text: $typedCategory)
                        .textFieldStyle(.plain)
                        .font(SignalTheme.monoSmall)
                        .foregroundStyle(SignalTheme.foreground)
                        .tint(SignalTheme.accent)
                        .frame(width: 86)
                        .focused($categoryFieldFocused)
                        .onSubmit(addTask)
                        .overlay(alignment: .leading) {
                            if typedCategory.isEmpty {
                                Text(L10n.string("Category name"))
                                    .font(SignalTheme.monoSmall)
                                    .foregroundStyle(SignalTheme.faint)
                                    .allowsHitTesting(false)
                            }
                        }
                        .onExitCommand {
                            isTypingCategory = false
                            typedCategory = ""
                            focusAddField()
                        }
                } else {
                    categoryMenu
                }

                Button {
                    addTask()
                } label: {
                    Text("↵")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(canAddTask ? SignalTheme.background : SignalTheme.faint)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(canAddTask ? SignalTheme.accent : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(canAddTask ? Color.clear : SignalTheme.line, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(!canAddTask)
                .help(L10n.string("Add"))
                .accessibilityLabel(L10n.string("Add"))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(0.018))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(
                        taskFieldFocused ? SignalTheme.accent.opacity(0.35) : SignalTheme.line,
                        lineWidth: 1
                    )
            )
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
        }
    }

    private var canAddTask: Bool {
        guard !newTaskText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        if isTypingCategory {
            return !typedCategory.trimmingCharacters(in: .whitespaces).isEmpty
        }
        return !selectedCategory.isEmpty
    }

    private var categoryMenu: some View {
        Menu {
            ForEach(categoryOptions, id: \.self) { option in
                Toggle(
                    option,
                    isOn: Binding(
                        get: { selectedCategory == option },
                        set: { _ in selectedCategory = option }
                    )
                )
            }
            if !categoryOptions.isEmpty {
                Divider()
            }
            Button(L10n.string("New Category…")) {
                isTypingCategory = true
                typedCategory = ""
            }
        } label: {
            Text(categoryTriggerLabel)
                .font(SignalTheme.monoSmall)
                .tracking(0.8)
                .foregroundStyle(SignalTheme.faint)
                .lineLimit(1)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(selectedCategory.isEmpty ? L10n.string("Select category") : L10n.string("Category: %@", selectedCategory))
        .accessibilityLabel(L10n.string("Select category"))
    }

    private var categoryTriggerLabel: String {
        "#" + (selectedCategory.isEmpty
            ? L10n.string("Select category").uppercased(with: Locale.current)
            : categoryLabel(selectedCategory))
    }

    private var categoryOptions: [String] {
        model.document?.categoryTitles ?? []
    }

    private func syncCategory() {
        let options = categoryOptions
        guard !options.isEmpty else {
            selectedCategory = ""
            return
        }
        guard !options.contains(selectedCategory) else { return }
        selectedCategory = options.first(where: isFocusCategory) ?? options[0]
    }

    private func focusAddField() {
        guard model.state == .ready, !showsSettings else { return }
        DispatchQueue.main.async {
            taskFieldFocused = true
        }
    }

    private func addTask() {
        let text = newTaskText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            focusAddField()
            return
        }

        let wasTypingCategory = isTypingCategory
        if !wasTypingCategory, selectedCategory.isEmpty {
            isTypingCategory = true
            typedCategory = ""
            return
        }

        var category: String? = selectedCategory.isEmpty ? nil : selectedCategory
        var typed = ""
        if wasTypingCategory {
            typed = typedCategory.trimmingCharacters(in: .whitespaces)
            guard !typed.isEmpty else {
                categoryFieldFocused = true
                return
            }
            category = typed
        }

        let added = withAnimation(.spring(response: 0.32, dampingFraction: 0.9)) {
            model.addTask(text, category: category)
        }

        if added {
            newTaskText = ""
            if wasTypingCategory {
                selectedCategory = typed
                isTypingCategory = false
                typedCategory = ""
            }
        }
        focusAddField()
    }

    // MARK: - Onboarding

    private func onboarding(isFirstRun: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Spacer(minLength: 0)

            Text(isFirstRun
                ? L10n.string("Workspace").uppercased(with: Locale.current)
                : L10n.string("Unavailable").uppercased(with: Locale.current))
                .font(SignalTheme.monoSmall)
                .tracking(2.0)
                .foregroundStyle(SignalTheme.faint)

            Text(isFirstRun
                ? L10n.string("Select a task folder")
                : L10n.string("Folder cannot be opened"))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(SignalTheme.foreground)

            if isFirstRun {
                Text(L10n.string("todo-bar reads task files in a folder and writes only the line you change. Existing structure stays as-is."))
                    .font(SignalTheme.callout)
                    .foregroundStyle(SignalTheme.dim)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(model.stateDetail ?? L10n.string("The folder may have been moved or deleted."))
                    .font(SignalTheme.callout)
                    .foregroundStyle(SignalTheme.dim)
                    .fixedSize(horizontal: false, vertical: true)

                if !model.lastKnownPath.isEmpty {
                    Text(model.lastKnownPath)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(SignalTheme.faint)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
            }

            HStack(spacing: 8) {
                Button(isFirstRun ? L10n.string("Choose Folder…") : L10n.string("Reconnect…")) {
                    model.chooseWorkspace()
                }
                .buttonStyle(SignalButtonStyle(primary: true))

                Button(L10n.string("Create New Structure")) {
                    model.createWorkspace()
                }
                .buttonStyle(SignalButtonStyle())
            }

            if !isFirstRun {
                Button(L10n.string("Try Again")) {
                    model.retry()
                }
                .buttonStyle(.plain)
                .font(SignalTheme.mono)
                .foregroundStyle(SignalTheme.faint)
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var scaffoldOnboarding: some View {
        VStack(alignment: .leading, spacing: 12) {
            Spacer(minLength: 0)

            Text(L10n.string("Workspace").uppercased(with: Locale.current))
                .font(SignalTheme.monoSmall)
                .tracking(2.0)
                .foregroundStyle(SignalTheme.faint)

            Text(L10n.string("This folder has no task files"))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(SignalTheme.foreground)

            Text(L10n.string("The three starter files can be created here. Existing files are never modified."))
                .font(SignalTheme.callout)
                .foregroundStyle(SignalTheme.dim)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                        .font(.system(size: 10))
                    Text(scaffoldFolderName)
                        .font(.system(size: 11, design: .monospaced))
                }
                .foregroundStyle(SignalTheme.faint)

                ForEach(WorkspaceScaffolder.fileNames, id: \.self) { name in
                    HStack(spacing: 6) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 10))
                        Text(name)
                            .font(.system(size: 11, design: .monospaced))
                    }
                    .foregroundStyle(SignalTheme.faint)
                    .padding(.leading, 16)
                }
            }

            HStack(spacing: 8) {
                Button(L10n.string("Create Structure")) {
                    model.scaffoldWorkspace()
                }
                .buttonStyle(SignalButtonStyle(primary: true))

                Button(L10n.string("Change Folder…")) {
                    model.chooseWorkspace()
                }
                .buttonStyle(SignalButtonStyle())
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var scaffoldFolderName: String {
        let name = (model.lastKnownPath as NSString).lastPathComponent
        return name.isEmpty ? L10n.string("Folder") : name + "/"
    }

    // MARK: - Settings

    private var settingsView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    showsSettings = false
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(SignalTheme.faint)
                        .frame(width: 24, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(L10n.string("Back to tasks"))
                .accessibilityLabel(L10n.string("Back to tasks"))

                Text(L10n.string("Settings").uppercased())
                    .font(SignalTheme.mono)
                    .tracking(1.8)
                    .foregroundStyle(SignalTheme.foreground)

                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            Rectangle()
                .fill(SignalTheme.line)
                .frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    settingsSection(L10n.string("Task Folder")) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "folder.fill")
                                    .font(.system(size: 15))
                                    .foregroundStyle(SignalTheme.faint)
                                    .frame(width: 20, alignment: .leading)
                                    .padding(.top, 1)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(settingsFolderName)
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(SignalTheme.foreground)
                                        .lineLimit(1)
                                    Text(settingsFolderPath)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(SignalTheme.faint)
                                        .lineLimit(2)
                                        .truncationMode(.middle)
                                        .textSelection(.enabled)
                                }
                                Spacer(minLength: 0)
                            }

                            HStack(spacing: 8) {
                                SignalSettingsButton(
                                    title: L10n.string("Change…"),
                                    accent: true
                                ) {
                                    changeFolderFromSettings()
                                }
                                SignalSettingsButton(
                                    title: L10n.string("New Structure…"),
                                    accent: false
                                ) {
                                    createWorkspaceFromSettings()
                                }
                            }
                        }
                    }

                    Rectangle()
                        .fill(SignalTheme.line)
                        .frame(height: 1)

                    settingsSection(L10n.string("Reset")) {
                        VStack(alignment: .leading, spacing: 6) {
                            SignalSettingsButton(
                                title: L10n.string("Reset Folder Selection…"),
                                accent: false,
                                danger: true
                            ) {
                                showResetConfirmation = true
                            }
                            .disabled(model.lastKnownPath.isEmpty)
                            .opacity(model.lastKnownPath.isEmpty ? 0.4 : 1)

                            Text(L10n.string("Reset only clears the app's remembered folder and file selection. Markdown files on disk are never modified."))
                                .font(.system(size: 11))
                                .foregroundStyle(SignalTheme.faint)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Spacer(minLength: 0)
                }
                .padding(14)
            }

            Rectangle()
                .fill(SignalTheme.line)
                .frame(height: 1)

            HStack {
                Text("todo-bar")
                    .font(SignalTheme.monoSmall)
                    .foregroundStyle(SignalTheme.faint)
                Spacer()
                if !appVersion.isEmpty {
                    Text("v\(appVersion)")
                        .font(SignalTheme.monoSmall)
                        .foregroundStyle(SignalTheme.faint)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }

    private func settingsSection<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased(with: Locale.current))
                .font(SignalTheme.monoSmall)
                .tracking(1.8)
                .foregroundStyle(SignalTheme.faint)
            content()
        }
    }

    private var settingsFolderName: String {
        let name = (model.lastKnownPath as NSString).lastPathComponent
        return name.isEmpty ? L10n.string("No folder selected") : name
    }

    private var settingsFolderPath: String {
        model.lastKnownPath.isEmpty
            ? L10n.string("Select a folder with your task files.")
            : model.lastKnownPath
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    private func changeFolderFromSettings() {
        showsSettings = false
        model.chooseWorkspace()
    }

    private func createWorkspaceFromSettings() {
        showsSettings = false
        model.createWorkspace()
    }

    private func openSettings() {
        taskFieldFocused = false
        showsSettings = true
    }
}
