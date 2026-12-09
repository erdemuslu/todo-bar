import SwiftUI
import TodoBarCore

struct SignalTaskRow: View {
    let task: TaskItem
    let onSetCompleted: (Bool) -> Void
    let onSetCancelled: (Bool) -> Void
    let onDelete: () -> Void

    @State private var hovering = false
    @State private var expanded = false
    @State private var deleteHovering = false

    private var isCompleted: Bool {
        task.status.isCompleted
    }

    private var titleColor: Color {
        isCompleted ? SignalTheme.faint : SignalTheme.foreground
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            checkbox

            VStack(alignment: .leading, spacing: 3) {
                Text(task.title.isEmpty ? L10n.string("Untitled") : task.title)
                    .font(SignalTheme.body)
                    .foregroundStyle(titleColor)
                    .lineLimit(expanded ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)

                if hasMetadata {
                    metadata
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeOut(duration: 0.18)) {
                    expanded.toggle()
                }
            }
            .accessibilityHint(expanded
                ? L10n.string("Collapses the task text")
                : L10n.string("Shows the full task text"))

            Spacer(minLength: 0)

            if hovering {
                Button {
                    onDelete()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10))
                        .foregroundStyle(deleteHovering ? SignalTheme.danger : SignalTheme.faint)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { deleteHovering = $0 }
                .help(L10n.string("Delete"))
                .accessibilityLabel(L10n.string("Delete"))
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(hovering ? Color.white.opacity(0.035) : Color.clear)
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .contextMenu {
            switch task.status {
            case .todo:
                Button(L10n.string("Completed")) { onSetCompleted(true) }
                Button(L10n.string("Cancel task")) { onSetCancelled(true) }
            case .done:
                Button(L10n.string("Reopen")) { onSetCompleted(false) }
            case .cancelled:
                Button(L10n.string("Undo cancel")) { onSetCancelled(false) }
            case .inProgress, .unknown:
                EmptyView()
            }
            Button(L10n.string("Delete"), role: .destructive) { onDelete() }
        }
    }

    private var checkbox: some View {
        Button {
            switch task.status {
            case .todo:
                onSetCompleted(true)
            case .done:
                onSetCompleted(false)
            case .cancelled:
                onSetCancelled(false)
            case .inProgress, .unknown:
                break
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .stroke(borderColor, lineWidth: 1)
                    .frame(width: 13, height: 13)

                switch task.status {
                case .done:
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(SignalTheme.accent)
                        .frame(width: 13, height: 13)
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(SignalTheme.background)
                case .cancelled:
                    Image(systemName: "xmark")
                        .font(.system(size: 7, weight: .semibold))
                        .foregroundStyle(SignalTheme.faint)
                case .inProgress:
                    Circle()
                        .fill(SignalTheme.warm)
                        .frame(width: 5, height: 5)
                case .unknown:
                    Circle()
                        .fill(SignalTheme.faint)
                        .frame(width: 3, height: 3)
                case .todo:
                    EmptyView()
                }
            }
            .frame(width: 24, height: 20, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!task.isWritable)
        .help(checkboxHelp)
        .accessibilityLabel(checkboxLabel)
    }

    private var borderColor: Color {
        switch task.status {
        case .done: return SignalTheme.accent
        case .cancelled: return SignalTheme.faint.opacity(0.6)
        case .inProgress: return SignalTheme.warm.opacity(0.55)
        case .unknown: return SignalTheme.faint.opacity(0.4)
        case .todo: return Color.white.opacity(0.26)
        }
    }

    private var checkboxHelp: String {
        switch task.status {
        case .todo: return L10n.string("Mark as done")
        case .done: return L10n.string("Reopen")
        case .cancelled: return L10n.string("Undo cancel")
        case .inProgress: return L10n.string("In progress")
        case .unknown: return L10n.string("Unknown status; read-only")
        }
    }

    private var checkboxLabel: String {
        switch task.status {
        case .todo: return L10n.string("Mark as done: %@", task.title)
        case .done: return L10n.string("Reopen: %@", task.title)
        case .cancelled: return L10n.string("Undo cancel: %@", task.title)
        case .inProgress: return L10n.string("In progress: %@", task.title)
        case .unknown: return L10n.string("Unknown status: %@", task.title)
        }
    }

    private var hasMetadata: Bool {
        task.metadata.due != nil
            || !task.metadata.tags.isEmpty
            || task.metadata.priority != nil
    }

    private var metadata: some View {
        HStack(spacing: 8) {
            if let due = task.metadata.due {
                dueLabel(due)
            }

            if !task.metadata.tags.isEmpty {
                Text(task.metadata.tags.map { "#\($0)" }.joined(separator: " "))
                    .font(SignalTheme.mono)
                    .foregroundStyle(SignalTheme.faint)
                    .lineLimit(1)
            }

            if let priority = task.metadata.priority {
                Text(priorityMark(priority))
                    .font(SignalTheme.mono)
                    .foregroundStyle(SignalTheme.warm)
            }
        }
    }

    private func dueLabel(_ due: String) -> some View {
        let kind = TaskDate.kind(of: due, today: TaskDate.todayString())
        let color: Color
        switch kind {
        case .overdue: color = SignalTheme.danger
        case .today: color = SignalTheme.accent
        case .upcoming: color = SignalTheme.faint
        }
        return HStack(spacing: 4) {
            Circle()
                .fill(color.opacity(0.8))
                .frame(width: 3, height: 3)
            Text(String(due.suffix(5)))
                .font(SignalTheme.mono)
                .foregroundStyle(color)
        }
    }

    private func priorityMark(_ priority: TaskPriority) -> String {
        switch priority {
        case .highest, .high: return "↑"
        case .medium: return "↗"
        case .low, .lowest: return "↘"
        }
    }
}
