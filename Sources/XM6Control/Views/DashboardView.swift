import SwiftUI
import SonyHeadphonesKit

struct DashboardView: View {
    /// What a narrow window shows below the header. The controls you reach for daily fit
    /// without scrolling, and the set-once ones are a click away instead of below them.
    enum Page: String, CaseIterable, Identifiable {
        case sound, headphones
        var id: Self { self }
        var title: String { self == .sound ? "Sound" : "Headphones" }
    }

    @AppStorage("dashboardPage") private var page = Page.sound

    /// Above this width everything fits side by side, so there is nothing to page.
    private static let twoColumnWidth: CGFloat = 720
    /// Content stops growing past this, so a maximised window centres the layout
    /// instead of stretching controls apart.
    private static let maxContentWidth: CGFloat = 1000

    var body: some View {
        GeometryReader { geometry in
            let isWide = geometry.size.width >= Self.twoColumnWidth

            VStack(spacing: 12) {
                HeaderView(showsSummary: isWide)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: Self.maxContentWidth)

                VolumeSlider()
                    .padding(.horizontal, 20)
                    .frame(maxWidth: Self.maxContentWidth)

                if !isWide {
                    Picker("Section", selection: $page) {
                        ForEach(Page.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .padding(.horizontal, 16)
                }

                ScrollView {
                    Group {
                        if isWide {
                            HStack(alignment: .top, spacing: 14) {
                                soundColumn
                                headphonesColumn
                            }
                        } else if page == .sound {
                            soundColumn.transition(.opacity)
                        } else {
                            headphonesColumn.transition(.opacity)
                        }
                    }
                    .frame(maxWidth: Self.maxContentWidth)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    // Room for the card shadows, which the scroll view would clip.
                    .padding(.top, 4)
                    .padding(.bottom, 18)
                    .animation(Motion.transition, value: page)
                }
            }
            .padding(.top, 10)
        }
    }

    private var soundColumn: some View {
        VStack(spacing: 14) {
            NoiseControlCard()
            SoundCard()
        }
    }

    private var headphonesColumn: some View {
        VStack(spacing: 14) {
            ConnectionCard()
            BehaviorCard()
        }
    }
}
