import SwiftUI
import AppKit
import SonyHeadphonesKit

struct ContentView: View {
    @EnvironmentObject private var controller: HeadphonesController

    var body: some View {
        ZStack {
            Group {
                switch controller.connectionState {
                case .disconnected, .failed, .searching:
                    DisconnectedView()
                case .connecting, .initializing:
                    ConnectingView()
                case .connected:
                    DashboardView()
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
        switch controller.connectionState {
        case .disconnected, .failed, .searching: return 0
        case .connecting, .initializing: return 1
        case .connected: return 2
        }
    }
}
