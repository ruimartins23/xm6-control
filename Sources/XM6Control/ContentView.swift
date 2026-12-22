import SwiftUI
import SonyHeadphonesKit

struct ContentView: View {
    @EnvironmentObject private var controller: HeadphonesController

    @State private var section = DashboardSection.sound

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 4) {
                HeaderView()
                Divider().padding(.horizontal, 8).padding(.vertical, 12)
                sidebarButton(.sound)
                sidebarButton(.devices)
                sidebarButton(.behavior)
                Spacer(minLength: 12)
                sidebarButton(.settings)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
            .navigationSplitViewColumnWidth(214)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
                .navigationTitle(section == .settings || controller.connectionState == .connected
                                 ? section.rawValue : "XM6 Control")
        }
        .navigationSplitViewStyle(.balanced)
        .focusedSceneValue(\.dashboardSelection, $section)
    }

    private func sidebarButton(_ item: DashboardSection) -> some View {
        let selected = section == item
        return Button {
            section = item
        } label: {
            HStack(spacing: 12) {
                Image(systemName: item.icon).font(.title3).frame(width: 24)
                Text(item.rawValue).font(.system(size: 14, weight: .medium))
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
            .foregroundStyle(selected ? Color.white : .primary)
            .background(selected ? Color.accentColor : .clear, in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var detail: some View {
        ZStack {
            Group {
                switch (section, controller.connectionState) {
                case (.settings, _), (_, .connected):
                    DashboardView(section: section)
                case (_, .disconnected), (_, .failed), (_, .searching):
                    GeometryReader { geometry in
                        ScrollView {
                            DisconnectedView()
                                .frame(maxWidth: 460, minHeight: geometry.size.height)
                                .frame(maxWidth: .infinity)
                        }
                    }
                case (_, .connecting), (_, .initializing):
                    ConnectingView()
                }
            }
            // Keyed by phase so SwiftUI treats a connection change as a real
            // insertion and removal, which is what lets the transition run instead of
            // the dashboard snapping into place.
            .id(scenePhase)
            .transition(.opacity.combined(with: .offset(y: 10)))
            .animation(Motion.sceneChange, value: scenePhase)
        }
    }

    /// Collapses the connection states into the three things the UI actually shows,
    /// so moving between, say, connecting and initializing doesn't re-run the
    /// transition on a view that hasn't changed.
    private var scenePhase: Int {
        if section == .settings { return 2 }
        switch controller.connectionState {
        case .disconnected, .failed, .searching: return 0
        case .connecting, .initializing: return 1
        case .connected: return 2
        }
    }
}

extension FocusedValues {
    @Entry var dashboardSelection: Binding<DashboardSection>?
}

struct DashboardSettingsCommands: Commands {
    @FocusedBinding(\.dashboardSelection) private var selection
    @Environment(\.openSettings) private var openSettings

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                if selection != nil {
                    selection = .settings
                } else {
                    openSettings()
                }
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }
}
