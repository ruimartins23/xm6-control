import SwiftUI
import SonyHeadphonesKit

struct DisconnectedView: View {
    @EnvironmentObject private var controller: HeadphonesController

    var body: some View {
        // Scrolls, so a long error message is never cut off in a short window.
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 18) {
                    HeadphoneImage()
                        .frame(height: 130)
                        .saturation(0)
                        .opacity(0.5)

                    VStack(spacing: 6) {
                        Text("Not Connected")
                            .font(.title2.weight(.semibold))
                        Text(controller.lastError ?? "Connect to control your headphones from this Mac.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button {
                        controller.autoConnect()
                    } label: {
                        Text(controller.lastError == nil ? "Connect" : "Try Again")
                            .frame(minWidth: 120)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)

                    if !controller.pairedDevices.isEmpty {
                        // For renamed headphones, which the search by name can't find.
                        Menu("Choose Another Device") {
                            ForEach(controller.pairedDevices) { device in
                                Button(device.name) {
                                    controller.connect(toAddress: device.id, name: device.name)
                                }
                            }
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: 340)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
        .task {
            controller.refreshPairedDevices()
        }
    }
}
