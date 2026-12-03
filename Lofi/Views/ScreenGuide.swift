import SwiftUI

enum GuideTarget: Hashable {
    case workTitle, workProgress, workSound, workStart
    case modeMeasure, modePomodoro, modeTimer
    case workTime, workPause, workFinish, collectionTab, workClosing
    case collectionHeading, collectionFirstWorld
    case detailTitle, detailSound, detailRanks, detailPreview, detailStory, detailUse
}

struct GuideStep: Identifiable {
    let target: GuideTarget
    let label: String
    let message: String
    var id: GuideTarget { target }
}

struct GuidePresentation {
    let id: String
    let steps: [GuideStep]
    var index = 0
    var isReplay = false
    var current: GuideStep { steps[index] }
    var storageKey: String { "v4/" + id }
    var showsModes: Bool {
        switch current.target {
        case .modeMeasure, .modePomodoro, .modeTimer: true
        default: false
        }
    }

    var showsWorkSession: Bool {
        switch current.target {
        case .workTime, .workPause, .workFinish, .collectionTab: true
        default: false
        }
    }
}

enum GuideReplayPage: String, CaseIterable, Identifiable {
    case work
    case collection

    var id: String { rawValue }
    var title: String {
        switch self {
        case .work: L10n.text("作業画面")
        case .collection: L10n.text("コレクション")
        }
    }
}

struct GuideAnchor {
    let bounds: Anchor<CGRect>
    let soundControl: NowPlayingHitArea?
}

struct GuideAnchorPreferenceKey: PreferenceKey {
    static var defaultValue: [GuideTarget: GuideAnchor] = [:]
    static func reduce(value: inout [GuideTarget: GuideAnchor], nextValue: () -> [GuideTarget: GuideAnchor]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

extension View {
    func guideAnchor(_ target: GuideTarget, soundControl: NowPlayingHitArea? = nil) -> some View {
        anchorPreference(key: GuideAnchorPreferenceKey.self, value: .bounds) {
            [target: GuideAnchor(bounds: $0, soundControl: soundControl)]
        }
    }
}

enum GuideCatalog {
    static var work: [GuideStep] {
        [
            GuideStep(target: .workTitle, label: L10n.text("世界のタイトル"), message: L10n.text("いま作業しながら育てている世界です。")),
            GuideStep(target: .workProgress, label: L10n.text("成長ゲージ"), message: L10n.text("作業時間に応じて進み、ゲージが満ちると次のランクが解禁されます。")),
            GuideStep(target: .workSound, label: L10n.text("音の設定"), message: L10n.text("タップすると、この世界のBGMや環境音を調整できます。")),
            GuideStep(target: .workStart, label: L10n.text("作業をはじめる"), message: L10n.text("タップして、3つの作業モードを開いてみましょう。")),
            GuideStep(target: .modeMeasure, label: L10n.text("計測"), message: L10n.text("経過時間を計りながら作業します。終わるときに終了を押します。")),
            GuideStep(target: .modePomodoro, label: L10n.text("ポモドーロ"), message: L10n.text("作業と休憩を交互に行います。切り替わりは振動で知らせます。")),
            GuideStep(target: .modeTimer, label: L10n.text("タイマー"), message: L10n.text("作業時間を決めて始めます。時間になると自動で終了します。")),
            GuideStep(target: .workTime, label: L10n.text("作業時間"), message: L10n.text("ここに経過時間、またはタイマーの残り時間が表示されます。")),
            GuideStep(target: .workPause, label: L10n.text("一時停止・再開"), message: L10n.text("休憩するときは一時停止し、戻ったら再開できます。")),
            GuideStep(target: .workFinish, label: L10n.text("終了"), message: L10n.text("作業を終えると、今回の結果が記録されます。")),
            GuideStep(target: .collectionTab, label: L10n.text("コレクション"), message: L10n.text("育てた世界を見返すときは、ここを開きます。")),
            GuideStep(target: .workClosing, label: L10n.text("アプリをお楽しみください。"), message: "")
        ]
    }

    static var collection: [GuideStep] {
        [
            GuideStep(target: .collectionHeading, label: L10n.text("コレクション"), message: L10n.text("これまでに解禁した世界を一覧できます。")),
            GuideStep(target: .collectionFirstWorld, label: L10n.text("世界のカード"), message: L10n.text("カードをタップすると、世界の詳細を見られます。最初の世界を開いてみましょう。"))
        ]
    }

    static func detail(hasStory: Bool) -> [GuideStep] {
        var steps = [
            GuideStep(target: .detailTitle, label: L10n.text("世界のタイトル"), message: L10n.text("この世界の名前です。")),
            GuideStep(target: .detailSound, label: L10n.text("音響設定"), message: L10n.text("この世界のBGMや環境音を聴きながら、音量を調整できます。")),
            GuideStep(target: .detailRanks, label: L10n.text("ランク選択"), message: L10n.text("解禁済みのランクを選んで、世界の変化を見比べられます。")),
            GuideStep(target: .detailPreview, label: L10n.text("世界のプレビュー"), message: L10n.text("選んだランクのアニメーションを楽しめます。") + (hasStory ? "" : L10n.text("物語がある世界もあります。")))
        ]
        if hasStory { steps.append(GuideStep(target: .detailStory, label: L10n.text("物語"), message: L10n.text("解禁された物語を読めます。物語があるのは一部の世界です。"))) }
        steps.append(GuideStep(target: .detailUse, label: L10n.text("この世界で作業する"), message: L10n.text("作業画面で育てる世界を切り替えます。")))
        return steps
    }
}


extension View {
    func screenGuide(_ guide: GuidePresentation?, isShowingAnimation: Bool = false,
                     onAdvance: @escaping () -> Void, onSkip: @escaping () -> Void) -> some View {
        accessibilityHidden(guide != nil)
            .overlayPreferenceValue(GuideAnchorPreferenceKey.self) { anchors in
                GeometryReader { proxy in
                    if guide != nil, isShowingAnimation {
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture {}
                            .accessibilityHidden(true)
                    } else if let guide {
                        let anchor = anchors[guide.current.target]
                        let focus = anchor.map { proxy[$0.bounds] }
                        ScreenGuideOverlay(size: proxy.size, origin: proxy.frame(in: .global).origin,
                                           focus: focus, soundControl: anchor?.soundControl, flow: guide,
                                           onAdvance: onAdvance, onSkip: onSkip)
                            .transition(.opacity)
                    }
                }
            }
    }
}

private struct ScreenGuideOverlay: View {
    let size: CGSize
    let origin: CGPoint
    let focus: CGRect?
    let soundControl: NowPlayingHitArea?
    let flow: GuidePresentation
    let onAdvance: () -> Void
    let onSkip: () -> Void
    @AccessibilityFocusState private var headingFocused: Bool

    var body: some View {
        let bounds = CGRect(origin: .zero, size: size)
        let highlight = focus.flatMap { target -> Path? in
            if let soundControl { return soundControl.path(in: target) }
            let rect = target.insetBy(dx: -5, dy: -5).intersection(bounds)
            guard !rect.isNull, !rect.isEmpty else { return nil }
            return Path(roundedRect: rect, cornerRadius: 12)
        }
        let hole = highlight.map { $0.boundingRect.intersection(bounds) }
            .flatMap { $0.isNull || $0.isEmpty ? nil : $0 }
        ZStack(alignment: .topLeading) {
            GeometryReader { proxy in
                let canvasOrigin = proxy.frame(in: .global).origin
                let cutout = highlight?.offsetBy(dx: origin.x - canvasOrigin.x, dy: origin.y - canvasOrigin.y)
                Canvas { context, size in
                    var shade = Path(CGRect(origin: .zero, size: size))
                    if let cutout { shade.addPath(cutout) }
                    context.fill(shade, with: .color(Color(white: 0.32).opacity(0.62)),
                                 style: FillStyle(eoFill: true))
                    if let cutout {
                        context.stroke(cutout, with: .color(Palette.accent.opacity(0.9)), lineWidth: 1.5)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: onAdvance)
                .accessibilityHidden(true)
            }
            .ignoresSafeArea(.container, edges: .vertical)

            GuideBubbleLayout(target: hole) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Palette.accent)
                    .frame(width: 9, height: 9)
                    .rotationEffect(.degrees(45))
                    .accessibilityHidden(true)
                bubble
            }
        }
        .accessibilityAction(.escape, onSkip)
        .onChange(of: flow.current.target, initial: true) { _, _ in headingFocused = true }
        .environment(\.colorScheme, .dark)
    }

    private var bubble: some View {
        let isWorkClosing = flow.current.target == .workClosing
        return VStack(alignment: isWorkClosing ? .center : .leading, spacing: 7) {
            Text("\(flow.index + 1) / \(flow.steps.count)")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(Palette.accent)
            Text(flow.current.label)
                .font(.headline)
                .multilineTextAlignment(isWorkClosing ? .center : .leading)
            if !flow.current.message.isEmpty {
                Text(flow.current.message)
                    .font(.subheadline)
                    .foregroundStyle(Palette.text.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(flow.index == flow.steps.count - 1
                 ? L10n.text("画面をタップして閉じる") : L10n.text("画面をタップして進む"))
                .font(.caption)
                .foregroundStyle(Palette.muted)
                .padding(.top, 3)
        }
        .foregroundStyle(Palette.text)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: isWorkClosing ? .center : .leading)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 18))
        .contentShape(Rectangle())
        .onTapGesture(perform: onAdvance)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onAdvance)
        .accessibilityFocused($headingFocused)
        .overlay(alignment: .topTrailing) {
            if !isWorkClosing {
                Button(L10n.text("スキップ"), action: onSkip)
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 40)
                    .contentShape(Rectangle())
                    .buttonStyle(.plain)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.accent.opacity(0.40))
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.38), radius: 12, y: 4)
    }
}

private struct GuideBubbleLayout: Layout {
    let target: CGRect?
    private let margin: CGFloat = 12
    private let gap: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = min(320, max(1, bounds.width - 2 * margin))
        let card = subviews[1]
        let cardProposal = ProposedViewSize(width: width, height: nil)
        let height = card.sizeThatFits(cardProposal).height
        let area = bounds.insetBy(dx: margin, dy: margin)
        let target = target?.offsetBy(dx: bounds.minX, dy: bounds.minY)
        let focus = target ?? CGRect(origin: CGPoint(x: area.midX, y: area.midY), size: .zero)
        let x = clamp(focus.midX - width / 2, area.minX, area.maxX - width)
        let y = clamp(focus.midY - height / 2, area.minY, area.maxY - height)
        let candidates = [
            CGRect(x: x, y: focus.maxY + gap, width: width, height: height),
            CGRect(x: x, y: focus.minY - gap - height, width: width, height: height),
            CGRect(x: focus.minX - gap - width, y: y, width: width, height: height),
            CGRect(x: focus.maxX + gap, y: y, width: width, height: height)
        ]
        let adjacent = target == nil ? nil : candidates.first { area.contains($0) }
        let fallback = CGRect(x: x, y: y, width: width, height: height)
        let frame = target == nil ? fallback : adjacent ?? candidates.map {
            CGRect(x: clamp($0.minX, area.minX, area.maxX - width),
                   y: clamp($0.minY, area.minY, area.maxY - height), width: width, height: height)
        }.min {
            overlap($0, focus) < overlap($1, focus)
        } ?? fallback

        if adjacent != nil {
            let arrowX = clamp(focus.midX, frame.minX + 15, frame.maxX - 15)
            let arrowY = clamp(focus.midY, frame.minY + 15, frame.maxY - 15)
            let point: CGPoint
            if frame.minY >= focus.maxY { point = CGPoint(x: arrowX, y: frame.minY) }
            else if frame.maxY <= focus.minY { point = CGPoint(x: arrowX, y: frame.maxY) }
            else if frame.minX >= focus.maxX { point = CGPoint(x: frame.minX, y: arrowY) }
            else { point = CGPoint(x: frame.maxX, y: arrowY) }
            subviews[0].place(at: point, anchor: .center, proposal: .unspecified)
        } else {
            subviews[0].place(at: CGPoint(x: frame.midX, y: frame.midY), anchor: .center, proposal: .unspecified)
        }
        card.place(at: frame.origin, anchor: .topLeading, proposal: cardProposal)
    }

    private func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        max(lower, min(value, upper))
    }

    private func overlap(_ first: CGRect, _ second: CGRect) -> CGFloat {
        let intersection = first.intersection(second)
        return intersection.isNull ? 0 : intersection.width * intersection.height
    }
}
