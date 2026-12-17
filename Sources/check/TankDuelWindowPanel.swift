import AppKit
import CheckCore
import SwiftUI

// MARK: - 아잉 탱크 1:1 창 화면 (12-18 · #d_n2D4WxXkAbNo)
//
// 대기창: 공용 `DuelLobbyFrame` — 왼쪽 그림 띠(내 전적 · 루비) · 받은/보낸 신청, 오른쪽 기다리는 방 · 신청할 사람(축구 1:1 과 같은 부품).
// 판: [나 카드 + 기권/다시 | 판 상자 476×400 | 상대 카드 + 조작 안내/로비로]. 판 그림은 혼자 판 탱크와 같은 붓(`TankDuelBoardPainter`).
// 화면에 늘 있는 것은 점수 · 남은 시간 · 내 탄만(상시 규칙 r_eoxzJ) — 규칙 한 줄 · 키 설명은 규칙 시트로.

struct TankDuelWindowPanel: View {
    let me: @MainActor () -> ChessPlayerFace
    var frameRateMonitor: MiniGameFrameRateMonitor?
    var duel: TankDuelStore?
    /// 스냅샷 전용: 규칙 시트를 띄운 채로 그린다.
    var previewRules = false

    @Environment(\.bumpSoccerClipsListInsteadOfScroll) private var clipsListInsteadOfScroll
    @State private var stakeTarget: TankDuelUserRow?
    @State private var rulesVisible = false
    @State private var creatingRoom = false

    private var showsLobby: Bool { duel?.match == nil }

    var body: some View {
        Group {
            if showsLobby { lobby } else { board }
        }
        .duelWindowStage(showsLobby ? .lobby : .board(TankDuelWindowLayout.contentSize), isActive: !clipsListInsteadOfScroll)
        .checkTooltipLayer()
        .environment(\.colorScheme, .dark)
        .onChange(of: duel?.match?.id) { _, _ in
            stakeTarget = nil
            creatingRoom = false
            rulesVisible = false
        }
    }

    // MARK: 대기창

    private var duelShown: TankDuelStore? {
        guard TankDuelSlot.isOpen(), let duel else { return nil }
        return duel
    }

    private var lobby: some View {
        let clips = clipsListInsteadOfScroll
        let open = duelShown
        return DuelLobbyFrame(
            title: TankDuelNoticeText.gameName,
            onRules: { rulesVisible = true },
            notice: lobbyNotice(open),
            sheet: lobbySheet(open),
            onDismissSheet: dismissLobbySheet,
            scrolls: !clips,
            drawsWindowDots: clips,
            noticeStays: clips
        ) {
            VStack(alignment: .leading, spacing: 0) {
                DuelLobbyHeroBand(art: .tank,
                                  record: open.flatMap { TankDuelPanelText.bandRecord(me: $0.lobby?.me, rank: $0.ranking?.me?.rank) },
                                  trailing: open.map { DuelLobbyBandTrailing.ruby(TankDuelPanelText.rubyBalance($0)) })
                if let open { TankDuelRequests(store: open) }
            }
        } right: {
            if let open {
                TankDuelLobbyOthers(store: open, loadsRooms: !clips,
                                    onChallenge: { person in challenge(person, store: open) },
                                    onCreateRoom: { creatingRoom = true })
            } else {
                // 서버 문이 닫혀 있으면(스위치 꺼짐 · 옛 서버) 한 줄만.
                Text(TankDuelText.updateRequired)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 40)
            }
        }
        .task(id: open == nil) {
            guard let open else { return }
            await open.loadRanking()
        }
    }

    private func challenge(_ person: TankDuelUserRow, store: TankDuelStore) {
        if TankDuelStakeSheet.isNeeded(store) {
            stakeTarget = person
        } else {
            Task { await store.challenge(userID: person.id) }
        }
    }

    private func lobbyNotice(_ store: TankDuelStore?) -> DuelLobbyNotice? {
        guard let store else { return nil }
        if let text = store.notice {
            return DuelLobbyNotice(text: text, kind: TankDuelPanelText.isGameBlockedNotice(text) ? .warning : .info)
        }
        return DuelRoomsSection.notice()
    }

    private func lobbySheet(_ store: TankDuelStore?) -> AnyView? {
        let scrolls = !clipsListInsteadOfScroll
        if rulesVisible || previewRules {
            return AnyView(TankDuelRulesSheet(scrolls: scrolls, onClose: { rulesVisible = false }))
        }
        if let store, let target = stakeTarget {
            return AnyView(TankDuelStakeSheet(store: store, target: target, scrolls: scrolls, onClose: { stakeTarget = nil }))
        }
        if store != nil, creatingRoom, let rooms = DuelRoomsHub.store {
            return AnyView(DuelCreateRoomSheet(store: rooms, game: .tankDuel, scrolls: scrolls, onClose: { creatingRoom = false }))
        }
        return nil
    }

    private func dismissLobbySheet() {
        if rulesVisible {
            rulesVisible = false
        } else if stakeTarget != nil {
            stakeTarget = nil
        } else {
            creatingRoom = false
        }
    }

    // MARK: 판

    private var board: some View {
        let layout = TankDuelWindowLayout.self
        return VStack(alignment: .leading, spacing: layout.headerSpacing) {
            if let duel {
                TankDuelHeader(chip: TankDuelText.oneOnOne + " · " + TankDuelText.stake(duel.match?.stake ?? 0), store: duel)
                TankDuelMatchView(store: duel, me: me(), frameRateMonitor: frameRateMonitor)
            }
        }
        .padding(layout.contentPadding)
        .frame(width: layout.contentSize.width, height: layout.contentSize.height, alignment: .topLeading)
        .background(CheckTheme.background)
    }
}

/// 판 화면 머리글 — 탱크 동그라미 · 이름 · 오른쪽 칩('1:1 · 판돈 없이').
struct TankDuelHeader: View {
    let chip: String
    /// 판 시계(머리 가운데) — 판 위를 가리지 않게 판 밖에 둔다. nil 이면 시계 없음.
    var store: TankDuelStore? = nil

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Color.white.opacity(0.08))
                Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(TankColors.meHull)
            }
            .frame(width: 38, height: 38)
            Text(TankDuelNoticeText.gameName)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(CheckTheme.primaryText)
            Spacer(minLength: 0)
            Text(chip)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(Capsule().fill(Color.white.opacity(0.06)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
        }
        .frame(height: TankDuelWindowLayout.headerHeight)
        .overlay {
            if let store {
                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                    let scene = TankDuelStage.scene(store: store, now: store.uptime())
                    if scene.result == nil, let clock = scene.clockText {
                        Text(clock)
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(CheckTheme.primaryText)
                            .padding(.horizontal, 16).frame(height: 32)
                            .background(Capsule().fill(Color.white.opacity(0.06)))
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                    }
                }
            }
        }
    }
}

/// 규칙 시트 — 규칙 한 줄 + 키 안내.
struct TankDuelRulesSheet: View {
    var scrolls = true
    let onClose: () -> Void

    static let keys: [TankDuelControlKey] = [
        TankDuelControlKey(keys: "W A S D · ← ↑ → ↓", meaning: "이동"),
        TankDuelControlKey(keys: "마우스", meaning: "겨누기"),
        TankDuelControlKey(keys: "클릭", meaning: "발사 · 1초에 한 발 · 벽에 세 번 튕겨요"),
        TankDuelControlKey(keys: "스페이스", meaning: "지뢰 놓기"),
    ]

    var body: some View {
        DuelRulesSheet(title: DuelLobbyText.rulesButton, scrolls: scrolls, content: {
            ForEach(TankDuelPanelText.rulesParagraphs, id: \.self) { DuelRulesParagraph(text: $0) }
            ForEach(Self.keys, id: \.self) { key in
                DuelRulesKeyLine(keys: key.keys, meaning: key.meaning)
            }
        }, onClose: onClose)
    }
}

// MARK: - 판 화면

struct TankDuelMatchView: View {
    @Bindable var store: TankDuelStore
    let me: ChessPlayerFace
    var frameRateMonitor: MiniGameFrameRateMonitor?
    @State private var confirmsResign = false

    var body: some View {
        let layout = TankDuelWindowLayout.self
        let match = store.match
        let finished = match?.isFinished ?? false
        let unknown = store.scoreUnknown
        let target = Int(match?.rules?.targetScore ?? TankDuelWireRules.standard.targetScore ?? 5)
        HStack(alignment: .top, spacing: layout.columnSpacing) {
            VStack(spacing: layout.sideSpacing) {
                TankDuelSideCard(caption: TankDuelText.me, badge: nil,
                                 face: CheckMascotAssets.image(for: .neutral, characterID: me.characterID),
                                 name: me.name, ink: TankDuelInk.me, target: target,
                                 score: unknown ? nil : finished ? (match?.myFinalGoals ?? store.myScore) : store.myScore)
                leftAction
            }
            .frame(width: layout.sideColumnWidth)
            TankDuelStage(store: store, frameRateMonitor: frameRateMonitor)
            VStack(spacing: layout.sideSpacing) {
                TankDuelSideCard(caption: TankDuelText.opponentHeading, badge: TankDuelText.platformBadge(match?.opponentPlatform),
                                 face: CheckMascotAssets.image(for: .neutral,
                                                                characterID: match?.opponentCharacter ?? CharacterCatalog.builtInAingID),
                                 name: match?.opponentName ?? TankDuelText.someone, ink: TankDuelInk.opponent, target: target,
                                 score: unknown ? nil : finished ? (match?.theirFinalGoals ?? store.theirScore) : store.theirScore)
                rightAction
            }
            .frame(width: layout.sideColumnWidth)
        }
        .alert(TankDuelText.resignConfirm, isPresented: $confirmsResign) {
            Button(TankDuelText.resign, role: .destructive) { Task { await store.resign() } }
            Button(TankDuelText.cancel, role: .cancel) {}
        }
    }

    @ViewBuilder
    private var leftAction: some View {
        if store.match?.isFinished == true {
            if !store.isSwitchedOff {
                BumpSoccerActionButton(title: TankDuelText.rematch, systemImage: "arrow.counterclockwise",
                                       tint: CheckTheme.accent, prominent: true,
                                       enabled: store.resultUnlocked && !(store.match?.opponentID.isEmpty ?? true)) {
                    Task { await store.rematch() }
                }
            }
        } else {
            BumpSoccerActionButton(title: TankDuelText.resign, systemImage: "flag.fill",
                                   tint: CheckTheme.offWork, prominent: false, enabled: store.canResign) {
                confirmsResign = true
            }
        }
    }

    @ViewBuilder
    private var rightAction: some View {
        if store.match?.isFinished == true {
            BumpSoccerActionButton(title: TankDuelText.backToLobby, systemImage: "chevron.left",
                                   tint: CheckTheme.offWork, prominent: false, enabled: store.resultUnlocked) {
                store.leaveResult()
            }
        } else {
            TankDuelControlBox()
        }
    }
}

enum TankDuelInk {
    static let me = TankColors.meHull
    static let opponent = Color(red: 0xFF / 255, green: 0xA8 / 255, blue: 0x8A / 255)
}

/// 옆 카드 — 작은 글 · 캐릭터 · 이름 · '점수' 큰 숫자 · 목표 칸(먼저 N점). 점수 nil = 모름('—').
struct TankDuelSideCard: View {
    let caption: String
    let badge: String?
    let face: NSImage?
    let name: String
    let ink: Color
    let target: Int
    let score: Int64?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(caption)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(CheckTheme.secondaryText)
                Spacer(minLength: 0)
                if let badge {
                    Text(badge)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .padding(.horizontal, 8)
                        .frame(height: 18)
                        .background(Capsule().fill(Color.white.opacity(0.10)))
                }
            }
            .frame(height: 18)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            ZStack {
                Circle().fill(Color.black.opacity(0.22))
                Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                if let face {
                    Image(nsImage: face).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                        .frame(width: 70, height: 70)
                } else {
                    Circle().fill(ink).frame(width: 52, height: 52)
                }
            }
            .frame(width: 80, height: 80)
            .padding(.top, 24)
            HStack(spacing: 7) {
                Circle().fill(ink).frame(width: 9, height: 9)
                Text(name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
            }
            .frame(height: 22)
            .padding(.top, 10)
            .padding(.horizontal, 12)
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1).padding(.horizontal, 20).padding(.top, 14)
            Text(TankDuelPanelText.scoreCaption)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(CheckTheme.secondaryText)
                .padding(.top, 12)
            Text(score.map { "\($0)" } ?? TankDuelText.unknownScore)
                .font(.system(size: 46, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(score == nil ? CheckTheme.secondaryText : ink)
                .frame(height: 52)
            HStack(spacing: 6) {
                ForEach(0..<max(1, target), id: \.self) { i in
                    if Int64(i) < (score ?? 0) {
                        Circle().fill(ink).frame(width: 12, height: 12)
                    } else {
                        Circle().stroke(Color.white.opacity(0.32), lineWidth: 1.5).frame(width: 11, height: 11)
                    }
                }
            }
            .frame(height: 14)
            .padding(.top, 6)
            Spacer(minLength: 0)
        }
        .frame(width: TankDuelWindowLayout.sideColumnWidth, height: TankDuelWindowLayout.sideCardHeight)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(CheckTheme.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// 판 중 오른쪽 아래 칸 — 키 모양 조작 안내 한 줄.
struct TankDuelControlBox: View {
    var body: some View {
        HStack(spacing: 4) {
            key("WASD"); word("이동")
            dot
            Image(systemName: "computermouse.fill").font(.system(size: 10)).foregroundStyle(CheckTheme.primaryText)
            word("발사")
            dot
            key("␣"); word("지뢰")
        }
        .frame(maxWidth: .infinity)
        .frame(height: TankDuelWindowLayout.actionRowHeight)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.03)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(CheckTheme.border, lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(TankDuelText.controlsLine)
    }

    private func key(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold))
            .foregroundStyle(CheckTheme.primaryText)
            .padding(.horizontal, 4)
            .frame(minWidth: 15, minHeight: 15)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.white.opacity(0.10)))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }

    private func word(_ text: String) -> some View {
        Text(text).font(.system(size: 10.5, weight: .medium)).foregroundStyle(CheckTheme.secondaryText)
    }

    private var dot: some View {
        Text("·").font(.system(size: 10)).foregroundStyle(CheckTheme.secondaryText.opacity(0.6))
    }
}

// MARK: - 장면(그림 밖 글 — 시계 · 맞힘 띠 · 3-2-1 · 결과)

/// 지금 판 위에 얹을 글 한 벌(시험 · 렌더도 이것을 부른다). 판 그림 자체는 `TankDuelPicture`.
struct TankDuelScene: Equatable {
    struct Result: Equatable {
        var outcome: TankDuelOutcome
        var mine: Int64
        var theirs: Int64
        var reason: String
        var footnote: String
        var headline: String?
        var theirsCaption: String
        var scoreUnknown: Bool
        var hidesScore: Bool
    }

    var picture: TankDuelPicture?
    var clockText: String?
    var pointText: String?
    var countdownDigit: Int?
    var result: Result?
}

/// 판 상자(476×400) — 그림 + 시계 · 맞힘 띠 · 3-2-1 · 가림막 · 결과. **잎 뷰**: 판 루프(`store.pump`)를 화면 틱에서 부르는 곳은 여기 하나다.
struct TankDuelStage: View {
    let store: TankDuelStore
    var frameRateMonitor: MiniGameFrameRateMonitor?
    @State private var press = TankPressLatch()

    var body: some View {
        let screen = store.screen
        let live = screen == .countdown || screen == .playing
        let hz = (frameRateMonitor ?? MiniGameFrameRateMonitor.shared).refreshHz
        let palette = TankPalette(.dark)
        let sprites = TankArt.current.sprites()
        let meRider = TankRiderArt.me(hurt: false).map { Image(nsImage: $0) }
        let enemyRider = TankRiderArt.enemy().map { Image(nsImage: $0) }
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        TimelineView(.animation(minimumInterval: MiniGameFrameRate.minimumInterval(forRefreshRate: hz), paused: !live)) { context in
            let scene = Self.scene(store: store, now: store.uptime())
            ZStack(alignment: .top) {
                Canvas(rendersAsynchronously: false) { ctx, _ in
                    guard let picture = scene.picture else { return }
                    TankDuelBoardPainter(picture: picture, palette: palette, sprites: sprites,
                                         meRider: meRider, enemyRider: enemyRider).draw(&ctx)
                }
                TankDuelBoardText(scene: scene)
                    .allowsHitTesting(false)
            }
            .onChange(of: context.date) { _, _ in
                if live { store.pump(now: store.uptime()) }
            }
        }
        .frame(width: TankDuelWindowLayout.boardBox.width, height: TankDuelWindowLayout.boardBox.height)
        .background(shape.fill(palette.boardBox))
        .clipShape(shape)
        .overlay(shape.stroke(palette.boardBoxStroke, lineWidth: 1))
        .contentShape(Rectangle())
        .onContinuousHover(coordinateSpace: .local) { phase in
            switch phase {
            case .active(let p): hover(p)
            case .ended: TankCursor.set(false)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    var next = press
                    let isNewPress = next.changed(start: value.startLocation)
                    if next != press { press = next }
                    hover(isNewPress ? value.startLocation : value.location)
                    if isNewPress, store.takesKeys { store.pressFire() }
                }
                .onEnded { _ in press.ended() }
        )
        .overlay { TankDuelCover(store: store) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(TankDuelText.controlsLine)
    }

    private func hover(_ p: CGPoint) {
        let live = store.takesKeys
        TankCursor.set(live)
        guard live else { return }
        let u = TankMacLayout.units(p)
        store.aim(screenX: u.x, y: u.y)
    }

    /// 지금 얹을 글 한 벌(시험 · 렌더도 이것을 부른다).
    @MainActor
    static func scene(store: TankDuelStore, now: TimeInterval) -> TankDuelScene {
        guard let match = store.match else { return TankDuelScene() }
        var scene = TankDuelScene()
        if let picture = store.picture(at: now) {
            scene.picture = picture
            scene.clockText = picture.hud.clockText
            scene.pointText = picture.point?.text
            scene.countdownDigit = picture.countdownDigit
        } else {
            // 판이 서기 전 — 그 판 씨앗의 맵을 깔아 보여 준다(두 기기 같은 맵).
            scene.picture = Self.previewPicture(store: store)
            scene.clockText = store.scoreUnknown || match.isFinished ? TankDuelText.unknownScore
                : Self.clock(seconds: (match.rules?.engineRules ?? .standard).regulationTicks / TankConst.ticksPerSecond)
        }
        if match.isFinished {
            scene.pointText = nil
            scene.countdownDigit = nil
            let outcome = match.outcome ?? .draw
            let reason = TankDuelNoticeText.endReason(match.endReason, outcome: match.outcome, meReady: match.meReady,
                                                       opponentReady: match.opponentReady, stake: match.stake,
                                                       resignReason: match.endNote, rules: match.rules?.engineRules ?? .standard)
            let delta = match.rubyDelta ?? 0
            scene.result = TankDuelScene.Result(
                outcome: outcome, mine: match.myFinalGoals ?? store.myScore, theirs: match.theirFinalGoals ?? store.theirScore,
                reason: reason, footnote: TankDuelText.resultFootnote(isVoid: match.isVoid, stake: match.stake, delta: delta),
                headline: match.isVoid ? TankDuelText.voidHeadline : nil, theirsCaption: TankDuelText.opponentShort,
                scoreUnknown: store.scoreUnknown, hidesScore: match.endReason == .noShow || match.endReason == .slowLink)
        }
        return scene
    }

    /// 판 중 시계와 같은 꼴('1:30').
    static func clock(seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):\(s % 60 < 10 ? "0" : "")\(s % 60)"
    }

    /// 판이 서기 전 · 세션 없이 끝난 판의 배경 — 그 판 맵에 두 탱크를 처음 자리에 둔 그림.
    @MainActor
    static func previewPicture(store: TankDuelStore) -> TankDuelPicture? {
        guard let match = store.match, let seat = match.seat else { return nil }
        let engine = TankDuelEngine(seed: UInt64(bitPattern: match.seed ?? 0), rules: match.rules?.engineRules ?? .standard)
        return TankDuelPicture(preview: engine, seat: seat)
    }
}

/// 판 위 글(누름을 받지 않는다) — 위 맞힘 띠 · 가운데 3-2-1 · 결과 카드(시계는 머리 가운데).
struct TankDuelBoardText: View {
    let scene: TankDuelScene

    var body: some View {
        ZStack(alignment: .top) {
            if let point = scene.pointText, scene.result == nil {
                Text(point)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 14).frame(height: 30)
                    .background(Capsule().fill(TankDuelInk.me.opacity(0.85)))
                    .padding(.top, 24)
            }
            if let digit = scene.countdownDigit, scene.result == nil {
                Text("\(digit)")
                    .font(.system(size: 72, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white)
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let result = scene.result {
                TankDuelResultCard(result: result)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: TankDuelWindowLayout.boardBox.width, height: TankDuelWindowLayout.boardBox.height, alignment: .top)
    }
}

/// 결과 카드(판 가운데) — 이김/짐/비김(또는 무효) · 점수 · 까닭 · 아랫줄.
struct TankDuelResultCard: View {
    let result: TankDuelScene.Result

    var body: some View {
        ZStack {
            Rectangle().fill(BumpSoccerInk.dim.opacity(0.55))
            VStack(spacing: 8) {
                Text(result.headline ?? TankDuelNoticeText.headline(result.outcome))
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundStyle(ink)
                if !result.hidesScore {
                    HStack(spacing: 18) {
                        column(result.scoreUnknown ? TankDuelText.unknownScore : "\(result.mine)", caption: TankDuelText.me,
                               ink: TankDuelInk.me)
                        Text(":").font(.system(size: 26, weight: .heavy)).foregroundStyle(Color.white.opacity(0.6))
                        column(result.scoreUnknown ? TankDuelText.unknownScore : "\(result.theirs)", caption: result.theirsCaption,
                               ink: TankDuelInk.opponent)
                    }
                }
                if !result.reason.isEmpty {
                    Text(result.reason)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .multilineTextAlignment(.center)
                }
                Text(result.footnote)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.white.opacity(0.6))
            }
            .padding(.horizontal, 26).padding(.vertical, 18)
            .frame(minWidth: 240)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(BumpSoccerInk.navy.opacity(0.95)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(ink.opacity(0.6), lineWidth: 1))
        }
    }

    private var ink: Color {
        if result.headline != nil { return BumpSoccerInk.draw }
        switch result.outcome {
        case .win: return BumpSoccerInk.win
        case .loss: return BumpSoccerInk.loss
        case .draw: return BumpSoccerInk.draw
        }
    }

    private func column(_ value: String, caption: String, ink: Color) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit().foregroundStyle(ink)
            Text(caption).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.white.opacity(0.6))
        }
    }
}

/// 기다림 · 느린 연결 · 가림막 · 결과 확인 중 덮개(축구 1:1 과 같은 단계 · 같은 글).
struct TankDuelCover: View {
    @Bindable var store: TankDuelStore

    var body: some View {
        switch store.screen {
        case .lobby, .finished:
            EmptyView()
        case .waiting:
            ZStack {
                Rectangle().fill(BumpSoccerInk.dim.opacity(0.55))
                VStack(spacing: 8) {
                    BumpSoccerDuelSpinner()
                    Text(TankDuelText.waitingLine(store.match))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.white)
                    if let subline = TankDuelText.waitingSubline(store.match) {
                        Text(subline).font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.7))
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 16)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BumpSoccerInk.navy.opacity(0.92)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(TankDuelInk.me.opacity(0.5), lineWidth: 1))
            }
        case .slowLink:
            TankDuelSlowCard(store: store)
        case .countdown, .playing:
            ZStack {
                if store.waitLevel == .curtain {
                    TankDuelCurtain(store: store)
                } else if store.waitLevel == .hint {
                    VStack {
                        Text(TankDuelText.curtainHint)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 10).frame(height: 22)
                            .background(Capsule().fill(Color.black.opacity(0.55)))
                            .padding(.top, 52)
                        Spacer()
                    }
                }
                if store.finalSent, store.match?.isFinished == false {
                    VStack {
                        Spacer()
                        Text(TankDuelText.resultChecking)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14).frame(height: 28)
                            .background(Capsule().fill(Color.black.opacity(0.6)))
                            .padding(.bottom, 26)
                    }
                }
            }
        }
    }
}

struct TankDuelCurtain: View {
    let store: TankDuelStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let seconds = store.curtainSeconds(at: store.uptime())
            ZStack {
                Rectangle().fill(CheckTheme.panel.opacity(0.92))
                VStack(spacing: 8) {
                    Image(systemName: store.curtainIsMine ? "wifi.exclamationmark" : "hourglass")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(CheckTheme.pending)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(CheckTheme.pending.opacity(0.16)))
                    if seconds > 0 {
                        Text(TankDuelText.curtainTitle(mine: store.curtainIsMine))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(CheckTheme.primaryText)
                        Text("\(seconds)")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(CheckTheme.pending)
                        Text(TankDuelText.curtainBudget)
                            .font(.system(size: 10.5))
                            .foregroundStyle(CheckTheme.secondaryText)
                    } else {
                        Text(TankDuelText.judging)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(CheckTheme.primaryText)
                    }
                }
            }
        }
    }
}

struct TankDuelSlowCard: View {
    @Bindable var store: TankDuelStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let slow = store.match?.slowLink
            let answered = slow?.me != nil || store.slowAnswer != nil
            ZStack {
                Rectangle().fill(BumpSoccerInk.dim.opacity(0.6))
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "tortoise.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(CheckTheme.pending)
                        Text(TankDuelText.slowTitle).font(.system(size: 16, weight: .heavy)).foregroundStyle(Color.white)
                        Spacer(minLength: 0)
                        if let rtt = TankDuelText.slowRTTLine(slow?.rttMs ?? store.readyRTTMs) {
                            Text(rtt).font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.65))
                        }
                    }
                    Text(TankDuelText.slowBody)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Text(TankDuelText.opponentHeading).font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.6))
                        Text(opponentLine(slow?.opponent))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(slow?.opponent == "ok" ? BumpSoccerInk.win : Color.white.opacity(0.85))
                    }
                    if answered {
                        Text(slow?.me == "no" || store.slowAnswer == false ? TankDuelText.slowQuit : TankDuelText.slowMineContinued)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(TankDuelInk.me)
                            .frame(maxWidth: .infinity).frame(height: 30)
                    } else {
                        HStack(spacing: 8) {
                            button(TankDuelText.slowQuit, prominent: false) { store.answerSlowLink(continuePlay: false) }
                            button(TankDuelText.slowContinue, prominent: true) { store.answerSlowLink(continuePlay: true) }
                        }
                    }
                    if let deadline = slow?.deadlineMs {
                        let left = Int(((deadline - store.estimatedServerNowMs) / 1000).rounded(.up))
                        Text(TankDuelText.slowDeadline(left))
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(Color.white.opacity(0.6))
                    }
                }
                .padding(16)
                .frame(width: 296)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BumpSoccerInk.navy.opacity(0.95)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(CheckTheme.pending.opacity(0.6), lineWidth: 1))
            }
        }
    }

    private func opponentLine(_ value: String?) -> String {
        switch value {
        case "ok": TankDuelText.slowOpponentContinued
        case "no": TankDuelText.slowOpponentQuit
        default: TankDuelText.slowOpponentPicking
        }
    }

    private func button(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(prominent ? Color.white : CheckTheme.primaryText)
                .frame(maxWidth: .infinity).frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(prominent ? TankDuelInk.me.opacity(0.9) : Color.white.opacity(0.10)))
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
