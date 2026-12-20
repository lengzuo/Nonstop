import SwiftUI

/// The brand splash that covers the first screen one time after launch. It continues the launch screen gradient.
struct SplashView: View {
    let onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: Phase = .blank

    private enum Phase: Comparable {
        case blank, symbolDrawn, named, gone
    }

    private enum Metrics {
        static let symbolSize: CGFloat = 148
        static let wordmarkWidth: CGFloat = 152
        static let wordmarkRise: CGFloat = 6
        static let lockupSpacing: CGFloat = 20
        static let drawDuration: TimeInterval = 1.1
        static let nameDuration: TimeInterval = 0.4
        static let holdDuration: TimeInterval = 0.5
        static let leaveDuration: TimeInterval = 0.3
    }

    static var isEnabledForThisLaunch: Bool {
        !ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("--uitesting") }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [AppTheme.Palette.brandGradientTop, AppTheme.Palette.brandGradientBottom],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
            VStack(spacing: Metrics.lockupSpacing) {
                BrandMark.symbolCentreLine
                    .trim(from: 0, to: phase >= .symbolDrawn ? 1 : 0)
                    .stroke(
                        AppTheme.Palette.onAccent,
                        style: StrokeStyle(
                            lineWidth: Metrics.symbolSize * BrandMark.symbolStrokeRatio,
                            lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: Metrics.symbolSize, height: Metrics.symbolSize)
                BrandMark.wordmark
                    .fill(AppTheme.Palette.onAccent)
                    .frame(
                        width: Metrics.wordmarkWidth,
                        height: Metrics.wordmarkWidth / BrandMark.wordmarkAspectRatio
                    )
                    .opacity(phase >= .named ? 1 : 0)
                    .offset(y: phase >= .named ? 0 : Metrics.wordmarkRise)
            }
            .padding(.bottom, AppTheme.Space.s8)
        }
        .opacity(phase == .gone ? 0 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Nonstop"))  // verbatim: brand name
        .onAppear(perform: play)
    }

    private func play() {
        guard !reduceMotion else {
            phase = .named
            leave()
            return
        }
        withAnimation(.timingCurve(0.6, 0, 0.2, 1, duration: Metrics.drawDuration)) {
            phase = .symbolDrawn
        } completion: {
            withAnimation(.easeOut(duration: Metrics.nameDuration)) {
                phase = .named
            } completion: {
                leave()
            }
        }
    }

    private func leave() {
        withAnimation(.easeOut(duration: Metrics.leaveDuration).delay(Metrics.holdDuration)) {
            phase = .gone
        } completion: {
            onFinished()
        }
    }
}
