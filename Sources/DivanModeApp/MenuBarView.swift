import SwiftUI
import AppKit
import DivanModeCore

/// Menu bar popover: status at a glance, the on/off switch and a few actions.
struct MenuBarView: View {
    @ObservedObject var viewModel: AppViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if !viewModel.accessibilityGranted {
                accessRow
            }

            controllerCard

            if viewModel.lidModeAvailable {
                HStack {
                    Image(systemName: "laptopcomputer")
                        .frame(width: 18)
                        .foregroundStyle(.secondary)
                    Text("Не спать с закрытой крышкой")
                    Spacer()
                    Toggle("", isOn: Binding(get: { viewModel.lidModeOn }, set: { viewModel.setLidMode($0) }))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.small)
                }
                .padding(.horizontal, 8)
            }

            if viewModel.profiles.count > 1 {
                profilePicker
            }

            VStack(spacing: 2) {
                actionRow("Настройки…", symbol: "slider.horizontal.3") {
                    open("settings")
                }
                actionRow("Редактор профилей", symbol: "square.and.pencil") {
                    open("profile-editor")
                }
            }

            Divider()

            HStack {
                Text("DivanMode \(DivanModeVersion.current)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Выйти") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .keyboardShortcut("q")
            }
        }
        .padding(14)
        .onAppear { viewModel.recheckAccessibility() }
    }

    // MARK: - Parts

    private var header: some View {
        HStack(spacing: 10) {
            IconTile(symbol: "sofa.fill", color: Theme.brand, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("DivanMode").font(.headline)
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(statusColor)
            }
            Spacer()
            Toggle("", isOn: Binding(get: { viewModel.isEnabled }, set: { _ in viewModel.toggle() }))
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.small)
        }
    }

    private var controllerCard: some View {
        HStack(spacing: 10) {
            Image(systemName: viewModel.controllers.isEmpty ? "gamecontroller" : "gamecontroller.fill")
                .font(.title3)
                .foregroundStyle(viewModel.controllers.isEmpty ? Color.secondary : Theme.brand)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(viewModel.controllers.first.map { ControllerNames.controllerName($0.name) } ?? "Геймпад не подключён")
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                Text(viewModel.controllers.isEmpty ? "Зажмите PS на геймпаде" : "Профиль «\(viewModel.activeProfileName ?? "—")»")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
    }

    private var accessRow: some View {
        Button {
            viewModel.openAccessibilitySettings()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "hand.raised.fill").foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Нужен Универсальный доступ").font(.callout.weight(.medium))
                    Text("Нажмите, чтобы открыть настройки").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "arrow.up.forward").foregroundStyle(.secondary)
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.red.opacity(0.08))
            )
        }
        .buttonStyle(.plain)
    }

    private var profilePicker: some View {
        HStack {
            Text("Профиль").font(.callout)
            Spacer()
            Picker("", selection: Binding(
                get: { viewModel.activeProfileName ?? "" },
                set: { viewModel.selectProfile($0) }
            )) {
                ForEach(viewModel.profiles) { profile in
                    Text(profile.name).tag(profile.name)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private func actionRow(_ title: String, symbol: String, shortcut: String? = nil, action: @escaping () -> Void) -> some View {
        MenuActionRow(title: title, symbol: symbol, shortcut: shortcut, action: action)
    }

    /// A menu bar app is never frontmost on its own, so bring its windows forward explicitly.
    private func open(_ id: String) {
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: id)
    }

    private var statusText: String {
        if !viewModel.isEnabled { return "Выключен" }
        if !viewModel.accessibilityGranted { return "Нет доступа" }
        if let reason = viewModel.pauseReason { return "Пауза · \(reason)" }
        return viewModel.controllers.isEmpty ? "Ждёт геймпад" : "Работает"
    }

    private var statusColor: Color {
        if !viewModel.isEnabled || !viewModel.accessibilityGranted { return .red }
        if viewModel.pauseReason != nil { return .orange }
        return viewModel.controllers.isEmpty ? .secondary : .green
    }
}

/// Full-width row with hover highlight, like a native menu item.
private struct MenuActionRow: View {
    let title: String
    let symbol: String
    let shortcut: String?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .frame(width: 18)
                    .foregroundStyle(.secondary)
                Text(title)
                Spacer()
                if let shortcut {
                    Text(shortcut).font(.caption).foregroundStyle(.tertiary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hovering ? Color.primary.opacity(0.07) : .clear)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
