import SwiftUI
import SonyHeadphonesKit

struct ConnectingView: View {
    @EnvironmentObject private var controller: HeadphonesController

    var body: some View {
        VStack(spacing: 18) {
            HeadphoneImage()
                .frame(height: 130)
                .opacity(0.6)
            Text(controller.deviceName ?? "WH-1000XM6")
                .font(.title2.weight(.semibold))
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(controller.connectionState == .initializing ? "Reading settings\u{2026}" : "Connecting\u{2026}")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
