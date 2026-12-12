import SwiftUI

struct OnboardingView: View {
    var isReplay = false
    var saveFailed = false
    let onFinish: (FocusWorld) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var headingFocused: Bool
    @State private var page = 1
    @State private var mood: Mood?
    @State private var randomMood = false
    @State private var answer: FocusWorld?
    @State private var firstWorld: FocusWorld?

    private enum Mood: CaseIterable, Identifiable {
        case night, nostalgic, quiet

        var id: Self { self }

        var label: String {
            switch self {
            case .night: L10n.text("暗がりに灯りがともる場所")
            case .nostalgic: L10n.text("どこか懐かしい、和の風景")
            case .quiet: L10n.text("静かに観察できる場所")
            }
        }

        var worlds: [FocusWorld] {
            switch self {
            case .night: [.rooftop, .emberWorkshop, .rainyTrain, .baysideRecordShop]
            case .nostalgic: [.shrine, .festival, .higurashi]
            case .quiet: [.aquarium, .shellHarbor, .mathematics]
            }
        }
    }

    private var intro: (title: String, detail: String) {
        switch page {
        case 1: (L10n.text("作業するほどlo-fiな景色が育っていく"),
                 L10n.text("作業時間を重ねると、新しい景色が少しずつ見えてきます。"))
        case 2: (L10n.text("自分のペースで作業する"),
                 L10n.text("経過時間を計る「計測」、休憩を挟む「ポモドーロ」、残り時間を数える「タイマー」から選べます。"))
        default: (L10n.text("景色と音を楽しむ"),
                  L10n.text("BGMや環境音は好みに合わせて調整できます。育った景色はコレクションで見返せます。"))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("\(page)/6")
                .font(.caption.monospacedDigit())
                .foregroundStyle(Palette.muted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)

            if page <= 3 {
                introPage
            } else if page <= 5 {
                questionPage
            } else {
                completionPage
            }

        }
        .frame(maxWidth: 480)
        .padding(.horizontal, 28)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background.ignoresSafeArea())
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { gesture in
            let distance = gesture.translation
            guard abs(distance.width) >= 44, abs(distance.width) > abs(distance.height) * 1.5 else { return }
            if distance.width < 0 { advance() }
            else { goBack() }
        })
        .foregroundStyle(Palette.text)
        .preferredColorScheme(.dark)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await OnboardingSoundPreview.play()
        }
        .onChange(of: page, initial: true) { _, _ in headingFocused = true }
    }

    private var introPage: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    OnboardingIllustration(page: page)
                        .frame(height: max(132, geometry.size.height * 0.55))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 14) {
                        heading(intro.title)
                        Text(intro.detail)
                            .foregroundStyle(Palette.text.opacity(0.78))
                            .lineSpacing(5)
                        if page == 1 {
                            Text(L10n.text("タップまたは左にスワイプ"))
                                .font(.footnote)
                                .foregroundStyle(Palette.muted)
                                .padding(.top, 8)
                        }
                    }
                    .padding(.bottom, 24)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: geometry.size.height, alignment: .top)
                .contentShape(Rectangle())
                .onTapGesture(perform: advance)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .id(page)
    }

    private var questionPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if page == 4 {
                    heading(L10n.text("どんな景色のそばで作業したい？"))
                    ForEach(Mood.allCases) { choice in
                        option(choice.label, selected: mood == choice) { chooseMood(choice) }
                    }
                    option(L10n.text("おまかせ"), selected: randomMood) { chooseMood(nil) }
                } else {
                    heading(L10n.text("どの風景が気になる？"))
                    ForEach(mood?.worlds ?? []) { world in
                        option(description(for: world), selected: answer == world) {
                            chooseWorld(world)
                        }
                    }
                    option(L10n.text("おまかせ"), selected: firstWorld != nil && answer == nil) {
                        chooseWorld(nil)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 24)
        }
        .id(page)
        .scrollBounceBehavior(.basedOnSize)

    }

    private var completionPage: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 24) {
                    ZStack {
                        Circle()
                            .fill(RadialGradient(colors: [Palette.accent.opacity(0.20), .clear],
                                                 center: .center, startRadius: 4, endRadius: 65))
                            .frame(width: 132, height: 132)
                        Circle().strokeBorder(Palette.accent.opacity(0.22), lineWidth: 1)
                            .frame(width: 82, height: 82)
                        Image(systemName: "sparkle")
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(Palette.accent)
                    }
                    .accessibilityHidden(true)
                    VStack(spacing: 14) {
                        Text(L10n.text("あなたの好みの世界が選択されました"))
                            .font(.system(.largeTitle, design: .serif).weight(.medium))
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($headingFocused)
                        if saveFailed {
                            Text(L10n.text("景色を保存できませんでした。もう一度お試しください。"))
                                .font(.footnote)
                                .foregroundStyle(Palette.accent)
                        }
                    }
                    .multilineTextAlignment(.center)
                    Text(L10n.text(isReplay ? "タップして設定に戻る" : "タップしてはじめる"))
                        .font(.footnote)
                        .foregroundStyle(Palette.muted)
                        .padding(.top, 10)
                }
                .padding(.vertical, 24)
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometry.size.height)
                .contentShape(Rectangle())
                .onTapGesture(perform: advance)
                .accessibilityAction(named: Text(L10n.text(isReplay ? "設定に戻る" : "はじめる")), advance)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    @ViewBuilder
    private func heading(_ title: String) -> some View {
        let label = Text(title)
            .font(.largeTitle.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused($headingFocused)
        if page <= 3 {
            label.accessibilityAction(named: Text(L10n.text("次へ")), advance)
        } else {
            label
        }
    }

    private func option(_ title: String, selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Text(title).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Palette.accent : Palette.muted)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(minHeight: 52)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16).strokeBorder(selected ? Palette.accent : Palette.line)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func move(to next: Int) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { page = next }
    }

    private func chooseMood(_ choice: Mood?) {
        if choice == nil || mood != choice || randomMood {
            mood = choice
            randomMood = choice == nil
            answer = nil
            firstWorld = nil
        }
        advance()
    }

    private func advance() {
        switch page {
        case 1...3:
            move(to: page + 1)
        case 4 where randomMood:
            if firstWorld == nil { firstWorld = FocusWorld.allCases.randomElement() }
            move(to: 6)
        case 4 where mood != nil:
            move(to: 5)
        case 5 where firstWorld != nil:
            move(to: 6)
        case 6:
            if let firstWorld { onFinish(firstWorld) }
        default:
            break
        }
    }

    private func chooseWorld(_ world: FocusWorld?) {
        answer = world
        firstWorld = world ?? mood?.worlds.randomElement()
        advance()
    }

    private func goBack() {
        guard page > 1 else { return }
        move(to: page == 6 && randomMood ? 4 : page - 1)
    }

    private func description(for world: FocusWorld) -> String {
        switch world {
        case .rooftop: L10n.text("遠くにいくつもの灯りが見える夜")
        case .emberWorkshop: L10n.text("手元の小さな火を眺める時間")
        case .shrine: L10n.text("木々に囲まれた静かな小道")
        case .festival: L10n.text("提灯がともり、人が集まり始める夕暮れ")
        case .aquarium: L10n.text("青い光が揺れる、薄暗い室内")
        case .shellHarbor: L10n.text("明るい場所にある、小さな水辺")
        case .rainyTrain: L10n.text("雨の音が聞こえる、夜の車窓")
        case .mathematics: L10n.text("黒板に数式を書く、小さな研究室")
        case .higurashi: L10n.text("ひぐらしが鳴く、夏の夕暮れ")
        case .baysideRecordShop: L10n.text("夕暮れの海沿いに灯る、小さなレコード店")
        }
    }
}

private struct OnboardingIllustration: View {
    let page: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appearedAt = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 3.0 : timeline.date.timeIntervalSinceReferenceDate
            Group {
                switch page {
                case 1: landscape(time: reduceMotion ? 6 : max(0, timeline.date.timeIntervalSince(appearedAt)))
                case 2: modes(time: time)
                default: collection(time: time)
                }
            }
            .frame(maxWidth: 360)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func landscape(time: Double) -> some View {
        let elapsed = time.truncatingRemainder(dividingBy: 8)
        let reveal = min(1, max(0, (elapsed - 0.8) / 4.4), (8 - elapsed) / 0.9)
        return VStack(spacing: 14) {
            nightScene(reveal: reveal, tint: .indigo)
                .aspectRatio(1.85, contentMode: .fit)
            HStack(spacing: 6) {
                ForEach(0..<5) { index in
                    Capsule()
                        .fill(Palette.accent.opacity(index == 0 ? 1 : 0.18 + 0.82 * min(1, max(0, reveal * 5 - Double(index)))))
                        .frame(height: 3)
                }
            }
            .padding(.horizontal, 24)
        }
    }

    private func modes(time: Double) -> some View {
        let modes = FocusMode.allCases
        let current = Int(time / 2.5) % modes.count
        let progress = time.truncatingRemainder(dividingBy: 2.5) / 2.5
        return VStack(spacing: 18) {
            ZStack {
                Circle().strokeBorder(Palette.accent.opacity(0.16), lineWidth: 2)
                Circle()
                    .trim(from: 0, to: 0.15 + progress * 0.7)
                    .stroke(Palette.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(1)
                Image(systemName: modes[current].icon)
                    .font(.system(size: 32, weight: .light))
                    .foregroundStyle(Palette.accent)
            }
            .frame(maxWidth: 100, maxHeight: 100)
            HStack(alignment: .top, spacing: 4) {
                ForEach(Array(modes.enumerated()), id: \.offset) { index, mode in
                    VStack(spacing: 7) {
                        Image(systemName: mode.icon).font(.subheadline)
                        Text(mode.title).font(.caption2).multilineTextAlignment(.center)
                    }
                    .foregroundStyle(index == current ? Palette.accent : Palette.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.top, mode == .pomodoro ? 17 : 0)
                }
            }
        }
        .padding(.horizontal, 12)
    }

    private func collection(time: Double) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 7) {
                nightScene(reveal: 1, tint: .indigo)
                collectionScene(.shrine, time: time)
                collectionScene(.shore, time: time)
            }
            .aspectRatio(2.55, contentMode: .fit)
            HStack(spacing: 4) {
                ForEach(0..<21) { index in
                    let envelope = 1 - abs(Double(index) - 10) / 12
                    let wave = 0.5 + 0.5 * sin(time.truncatingRemainder(dividingBy: 20 * .pi) * 3 + Double(index) * 0.68)
                    Capsule()
                        .fill(Palette.accent.opacity(0.34 + envelope * 0.55))
                        .frame(width: 3, height: 4 + 22 * envelope * wave)
                }
            }
            .frame(height: 26)
        }
    }

    private enum CollectionMotif {
        case shrine, shore
    }

    private func collectionScene(_ motif: CollectionMotif, time: Double) -> some View {
        Canvas { context, size in
            func block(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ color: Color) {
                let rect = CGRect(x: x * size.width, y: y * size.height,
                                  width: width * size.width, height: height * size.height)
                context.fill(Path(rect), with: .color(color))
            }

            let cycle = time.truncatingRemainder(dividingBy: 2 * .pi)
            switch motif {
            case .shrine:
                let vermilion = Color(red: 0.74, green: 0.32, blue: 0.28)
                let forest = Color(red: 0.09, green: 0.23, blue: 0.22)
                block(0, 0, 1, 1, Color(red: 0.12, green: 0.18, blue: 0.20))
                block(0.06, 0.28, 0.26, 0.54, forest)
                block(0.72, 0.16, 0.23, 0.66, forest)
                block(0, 0.75, 1, 0.25, Color(red: 0.05, green: 0.13, blue: 0.15))
                block(0.20, 0.31, 0.60, 0.075, vermilion)
                block(0.25, 0.43, 0.50, 0.055, vermilion)
                block(0.30, 0.37, 0.057, 0.37, vermilion)
                block(0.64, 0.37, 0.057, 0.37, vermilion)
                block(0.38, 0.80, 0.24, 0.045, Palette.muted.opacity(0.52))
                block(0.32, 0.88, 0.36, 0.045, Palette.muted.opacity(0.38))
                block(0.14 + 0.025 * sin(cycle), 0.61, 0.032, 0.036, Palette.accent)
                block(0.81 + 0.025 * cos(cycle), 0.57, 0.026, 0.029, Palette.accent.opacity(0.72))
            case .shore:
                let water = Color(red: 0.12, green: 0.34, blue: 0.47)
                let foam = Color(red: 0.53, green: 0.81, blue: 0.82)
                block(0, 0, 1, 1, Color(red: 0.18, green: 0.28, blue: 0.40))
                block(0.66, 0.15, 0.13, 0.13, Palette.accent)
                block(0, 0.49, 1, 0.51, water)
                block(0, 0.60, 0.44, 0.13, Color(red: 0.43, green: 0.57, blue: 0.47))
                block(0, 0.68, 0.57, 0.08, Palette.accent.opacity(0.76))
                block(0.44 + 0.07 * sin(cycle), 0.79, 0.36, 0.021, foam)
                block(0.16 + 0.06 * cos(cycle), 0.90, 0.33, 0.021, foam.opacity(0.54))
                block(0.68 + 0.04 * cos(cycle), 0.67, 0.18, 0.022, foam.opacity(0.68))
            }
        }
        .clipShape(.rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line) }
    }

    private func nightScene(reveal: Double, tint: Color) -> some View {
        Canvas { context, size in
            func block(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ color: Color) {
                let rect = CGRect(x: x * size.width, y: y * size.height,
                                  width: width * size.width, height: height * size.height)
                context.fill(Path(rect), with: .color(color))
            }

            let skyline: [(x: Double, top: Double, width: Double)] = [
                (0.06, 0.63, 0.11), (0.18, 0.55, 0.14), (0.34, 0.69, 0.09),
                (0.46, 0.45, 0.15), (0.62, 0.58, 0.11), (0.76, 0.50, 0.12), (0.89, 0.67, 0.08)
            ]
            block(0, 0, 1, 1, Color(red: 0.08, green: 0.09, blue: 0.16))
            block(0, 0.40, 1, 0.39, tint.opacity(0.26 * reveal))
            block(0.70, 0.17, 0.07, 0.12, Palette.accent.opacity(0.75 * reveal))
            block(0.21, 0.27, 0.012, 0.022, Palette.accent.opacity(0.60 * reveal))
            block(0.43, 0.16, 0.010, 0.017, Palette.text.opacity(0.72 * reveal))
            for (index, building) in skyline.enumerated() {
                let delay = Double(abs(index - 3)) * 0.19
                let growth = min(1, max(0, (reveal - delay) / 0.40))
                let top = 0.84 - (0.84 - building.top) * growth
                block(building.x, top, building.width, 0.84 - top,
                      tint.opacity(0.54 * growth))
                for floor in 0..<3 {
                    let y = top + 0.043 + Double(floor) * 0.061
                    if y + 0.026 < 0.84 {
                        let window = Palette.accent.opacity(growth * (floor.isMultiple(of: 2) ? 0.94 : 0.58))
                        block(building.x + building.width * 0.22, y, 0.022, 0.026, window)
                        block(building.x + building.width * 0.60, y, 0.022, 0.026, window)
                    }
                }
            }
            block(0.515, 0.785, 0.036, 0.036, Palette.accent)
            block(0, 0.84, 1, 0.16, Color(red: 0.04, green: 0.05, blue: 0.09))
            block(0.12, 0.92, 0.27, 0.018, tint.opacity(0.48 * reveal))
            block(0.49, 0.89, 0.32, 0.016, Palette.accent.opacity(0.20 * reveal))
        }
        .clipShape(.rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line) }
    }
}
