import AppKit
import CheckCore
import Observation
import SwiftUI

// MARK: - 아잉 박치기 축구 창 화면 (RULES §3 연습 · §5.2 맥 888×470 · 시안 art3/final mac-practice.png)
//
// 지금 도는 것은 **연습뿐**이다: 로비에서 쉬움 · 보통 · 어려움을 누르면 바로 한 경기(컴퓨터 = 살구 아잉) · 순위 · 루비 · 서버 · 기록 없음.
// 1:1 칸은 자리만 있다(`BumpSoccerDuelSlot.isOpen` — 서버 문이 열리기 전엔 아예 안 그린다 · 1:1 갈래 몫).
// 판 화면 세 열 [나 | 캔버스 | 컴퓨터] — 판 안의 좌우와 같은 방향(나 왼쪽 · 연보라). 결과 단추는 캔버스 밖(왼쪽 [다시 하기] · 오른쪽 [로비로])
// 이고 뜬 뒤 1초는 누름을 버린다(판 끝에 누르던 손이 바로 다음 판을 열지 않게).
//
// 프레임 → 걸음: `TimelineView(.animation)`(창 자기 주사율 — 리터럴 간격 없음)의 날짜 차이를 나노초 정수로 바꿔 `BumpSoccerPracticeRun.advance`
// 에 넘긴다. 정수 걸음 · 1/30초 상한 · 한 프레임 최대 4걸음은 구동 쪽 규칙이다. 정지 · 결과 · 로비에서는 루프가 멈춘다(유휴 0%).

/// 연습 창 하나의 상태(메인 액터 · 관찰). 판 값(`run`)은 캔버스만 읽는다 — 옆 열은 굵은 거울 값(`phase` · 골)만 읽어 프레임마다 안 바뀐다.
@Observable
@MainActor
final class BumpSoccerPracticeModel {
    enum Screen: Equatable {
        case lobby
        case match
    }

    /// 판 화면 단계(굵게 — 프레임마다 안 바뀐다).
    enum Phase: Equatable {
        case playing
        case paused
        case countdown
        case finished
    }

    /// 마지막 세기(기기에 남는 값은 이것 하나 — RULES §3).
    static let levelKey = "bumpSoccer.practiceLevel"
    /// 결과가 뜬 뒤 누름을 버리는 시간.
    static let resultLockSeconds: TimeInterval = 1
    /// 프레임 한 번에 넘기는 시간 상한(초 — 구동이 다시 1/30초로 자른다).
    static let frameGapCap: TimeInterval = 1

    private(set) var screen: Screen = .lobby
    private(set) var level: BumpSoccerPracticeLevel
    private(set) var run: BumpSoccerPracticeRun?
    private(set) var phase: Phase = .playing
    private(set) var myGoals: Int64 = 0
    private(set) var theirGoals: Int64 = 0
    /// 결과 단추가 살아났는가(그리기용 — 판정은 `acceptsResultButton`).
    private(set) var resultUnlocked = false
    private(set) var holdsActivity = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored var makeSeed: () -> UInt64 = { UInt64.random(in: 1...UInt64.max) }
    @ObservationIgnored var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    @ObservationIgnored var onHoldingActivityChange: (@MainActor (Bool) -> Void)?
    /// 연습 입구 잠금 까닭(그룹 게임 막기 — 계정의 `blocked_games` 에 'bump_soccer' · 스위치 켜짐). nil = 열림. 앱 배선이 1:1 스토어에 잇는다.
    @ObservationIgnored var lockReason: @MainActor () -> String? = { nil }
    @ObservationIgnored private var lastFrame: Date?
    @ObservationIgnored private var resultShownAt: TimeInterval?
    @ObservationIgnored private var unlockTask: Task<Void, Never>?
    /// 눌려 있는 키(같은 쪽 두 키 — ← 와 A — 를 따로 센다: 하나를 떼도 다른 하나가 눌려 있으면 계속 간다).
    @ObservationIgnored private(set) var leftKeys: Set<UInt16> = []
    @ObservationIgnored private(set) var rightKeys: Set<UInt16> = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        level = defaults.string(forKey: Self.levelKey).flatMap(BumpSoccerPracticeLevel.init(rawValue:)) ?? .normal
    }

    // MARK: 읽기

    /// 키를 받는 화면인가(판 화면 · 판이 안 끝남 — 정지 · 3-2-1 포함).
    var takesKeys: Bool { screen == .match && run != nil && phase != .finished }
    /// 결과 단추를 받아도 되는가(뜬 뒤 1초).
    var acceptsResultButton: Bool {
        guard phase == .finished, let shown = resultShownAt else { return false }
        return uptime() - shown >= Self.resultLockSeconds
    }

    // MARK: 흐름

    /// 세기를 골라 바로 한 경기.
    func start(_ chosen: BumpSoccerPracticeLevel) {
        guard lockReason() == nil else { return }
        if level != chosen { level = chosen }
        defaults.set(chosen.rawValue, forKey: Self.levelKey)
        run = BumpSoccerPracticeRun(level: chosen, seed: makeSeed())
        if screen != .match { screen = .match }
        lastFrame = nil
        resultShownAt = nil
        unlockTask?.cancel()
        if resultUnlocked { resultUnlocked = false }
        clearKeys()
        sync()
    }

    /// 프레임 하나(TimelineView 날짜). 첫 프레임은 0초.
    func frame(at date: Date) {
        var nanos: Int64 = 0
        if let last = lastFrame {
            let gap = min(max(date.timeIntervalSince(last), 0), Self.frameGapCap)
            nanos = Int64((gap * 1_000_000_000).rounded())
        }
        lastFrame = date
        advance(nanoseconds: nanos)
    }

    /// 흐른 나노초만큼 판을 민다(시험이 직접 부른다). 반환 = 돈 걸음 수.
    @discardableResult
    func advance(nanoseconds: Int64) -> Int {
        guard screen == .match, var current = run else { return 0 }
        current.setHeld(left: !leftKeys.isEmpty, right: !rightKeys.isEmpty)
        let steps = current.advance(nanoseconds: nanoseconds)
        run = current
        sync()
        return steps
    }

    /// 키 명령 하나(`BumpSoccerKeyRule`).
    func apply(_ command: BumpSoccerKeyRule.Command) {
        switch command {
        case .press(let control, let code):
            switch control {
            case .left: leftKeys.insert(code)
            case .right: rightKeys.insert(code)
            case .jump: mutate { $0.pressJump() }
            case .kick: kick()
            case .escape: togglePause()
            }
        case .release(let control, let code):
            switch control {
            case .left: leftKeys.remove(code)
            case .right: rightKeys.remove(code)
            case .jump, .kick, .escape: break
            }
        }
    }

    /// 수식키(⌘ · ⌃ · ⌥)가 눌림 — 누르고 있던 이동 키를 놓는다(⌘ 동안 뗀 keyUp 은 사라질 수 있다 · `BumpSoccerKeyRule.modifierReleasesHeld`).
    /// 정지하지 않는다 · 점프 · 차기 새 누름은 그대로 둔다. 눌린 이동 키가 없으면 아무것도 안 쓴다(관찰자를 깨우지 않게).
    func releaseHeldKeys() {
        guard !leftKeys.isEmpty || !rightKeys.isEmpty else { return }
        leftKeys.removeAll()
        rightKeys.removeAll()
        mutate { $0.setHeld(left: false, right: false) }
    }

    /// 차기(스페이스 · 캔버스 클릭).
    func kick() { mutate { $0.pressKick() } }

    func togglePause() {
        if phase == .paused { resume() } else { pause() }
    }

    func pause() {
        clearKeys()
        mutate { $0.pause() }
    }

    /// [이어하기] → 3-2-1.
    func resume() {
        lastFrame = nil
        clearKeys()
        mutate { $0.resume() }
    }

    /// [그만하기] — 묻지 않고 로비로(잃을 것이 없다).
    func quit() {
        run = nil
        if screen != .lobby { screen = .lobby }
        lastFrame = nil
        unlockTask?.cancel()
        resultShownAt = nil
        clearKeys()
        sync()
    }

    /// 결과 [다시 하기](같은 세기). 뜬 뒤 1초 안이면 버린다.
    @discardableResult
    func again() -> Bool {
        guard acceptsResultButton else { return false }
        start(level)
        return true
    }

    /// 결과 [로비로]. 뜬 뒤 1초 안이면 버린다.
    @discardableResult
    func toLobby() -> Bool {
        guard acceptsResultButton else { return false }
        quit()
        return true
    }

    /// 창이 키를 잃음 · 최소화 — 판이면 정지(눌림은 늘 놓는다: 남의 창으로 간 뗌을 못 받으므로).
    func windowDidResignKey() {
        if phase == .playing || phase == .countdown, run != nil, screen == .match {
            pause()
        } else {
            clearKeys()
        }
    }

    /// 창이 닫힘 — 그만하기와 같다.
    func windowDidClose() { quit() }

    // MARK: 안쪽

    private func mutate(_ change: (inout BumpSoccerPracticeRun) -> Void) {
        guard screen == .match, var current = run else { return }
        change(&current)
        if current != run { run = current }
        sync()
    }

    private func clearKeys() {
        leftKeys.removeAll()
        rightKeys.removeAll()
        if var current = run {
            current.releaseAll()
            if current != run { run = current }
        }
    }

    /// 굵은 거울 값을 판 값에 맞춘다(바뀐 것만 쓴다 — 같은 값 대입도 관찰자를 깨운다).
    private func sync() {
        let next: Phase
        switch run?.stage {
        case .paused: next = .paused
        case .resuming: next = .countdown
        case .finished: next = .finished
        case .playing, nil: next = .playing
        }
        if next != phase {
            phase = next
            if next == .finished { markResult() }
        }
        let mine = run?.myGoals ?? 0, theirs = run?.theirGoals ?? 0
        if mine != myGoals { myGoals = mine }
        if theirs != theirGoals { theirGoals = theirs }
        let hold = screen == .match && (run?.holdsActivity ?? false)
        if hold != holdsActivity {
            holdsActivity = hold
            onHoldingActivityChange?(hold)
        }
    }

    private func markResult() {
        resultShownAt = uptime()
        if resultUnlocked { resultUnlocked = false }
        unlockTask?.cancel()
        unlockTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.resultLockSeconds))
            guard !Task.isCancelled, let self, self.phase == .finished else { return }
            self.resultUnlocked = true
        }
    }

    #if DEBUG
    /// 시험 전용: 판 하나를 그대로 세운다(정해진 장면 렌더).
    func setRunForTesting(_ run: BumpSoccerPracticeRun) {
        self.run = run
        if level != run.level { level = run.level }
        screen = .match
        sync()
    }

    /// 시험 전용: 결과가 뜬 시각을 옮긴다.
    func setResultShownForTesting(_ uptime: TimeInterval) { resultShownAt = uptime }

    /// 시험 전용: 결과 단추를 살린 모습으로 그린다(1초 기다림 없이).
    func unlockResultForTesting() { resultUnlocked = true }
    #endif
}

// MARK: - 창 화면

struct BumpSoccerPanel: View {
    let model: BumpSoccerPracticeModel
    let me: @MainActor () -> ChessPlayerFace
    var frameRateMonitor: MiniGameFrameRateMonitor?
    /// 그림 저장소(시험은 임시 폴더 저장소를 끼운다). 만들 때 한 번 정한다.
    var art: BumpSoccerArt = BumpSoccerArt.current
    /// 판 위 아잉 두 장(시험이 정해 줄 수 있다 — nil 이면 공용 굽기).
    var players: BumpSoccerPlayers?
    /// 1:1 스토어(앱 배선 · 1:1 시험만 — nil 이면 연습만 도는 창).
    var duel: BumpSoccerDuelStore?

    var body: some View {
        let layout = BumpSoccerWindowLayout.self
        VStack(alignment: .leading, spacing: layout.headerSpacing) {
            if let duel, duel.match != nil {
                // 1:1 판이 서 있으면 연습보다 앞선다(판이 서는 순간 연습은 앱 배선이 접는다).
                // 소개 한 줄은 그 판 행 규칙 값에서(12-08) — 판 행 규칙을 못 읽으면 1:1 본판 값.
                BumpSoccerHeader(art: art, subtitle: BumpSoccerNoticeText.rulesLine(duel.match?.rules?.engineRules ?? .duel),
                                 chip: BumpSoccerDuelText.oneOnOne + " · " + BumpSoccerDuelText.stake(duel.match?.stake ?? 0))
                BumpSoccerDuelMatchView(store: duel, me: me(), art: art, players: resolvedPlayers, frameRateMonitor: frameRateMonitor)
            } else {
                BumpSoccerHeader(art: art)
                switch model.screen {
                case .lobby:
                    BumpSoccerLobby(model: model, art: art, players: resolvedPlayers, duel: duel)
                case .match:
                    BumpSoccerMatchView(model: model, me: me(), art: art, players: resolvedPlayers, frameRateMonitor: frameRateMonitor)
                }
            }
        }
        .padding(layout.contentPadding)
        .frame(width: layout.contentSize.width, height: layout.contentSize.height, alignment: .topLeading)
        .background(CheckTheme.background)
        .environment(\.colorScheme, .dark)
    }

    private var resolvedPlayers: BumpSoccerPlayers { players ?? BumpSoccerFaces.players() }
}

/// 머리글 — 공 동그라미 · 이름 · 둘째 줄 · 오른쪽 칩.
struct BumpSoccerHeader: View {
    let art: BumpSoccerArt
    var subtitle: String = BumpSoccerPracticeText.subtitle
    var chip: String = BumpSoccerPracticeText.headerChip

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Color.white.opacity(0.08))
                Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                BumpSoccerBallIcon(art: art).frame(width: 26, height: 26)
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(BumpSoccerNoticeText.gameName)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.primaryText)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(CheckTheme.secondaryText)
            }
            Spacer(minLength: 0)
            Text(chip)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CheckTheme.primaryText)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(Capsule().fill(Color.white.opacity(0.06)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
        }
        .frame(height: BumpSoccerWindowLayout.headerHeight)
    }
}

/// 공 한 개(받은 그림 · 없으면 벡터).
struct BumpSoccerBallIcon: View {
    let art: BumpSoccerArt

    var body: some View {
        if let image = art.image(.ball) {
            Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
        } else {
            Canvas(rendersAsynchronously: false) { context, size in
                var c = context
                c.translateBy(x: size.width / 2, y: size.height / 2)
                BumpSoccerPainter.vectorBall(&c, d: min(size.width, size.height))
            }
        }
    }
}

// MARK: 로비

struct BumpSoccerLobby: View {
    let model: BumpSoccerPracticeModel
    let art: BumpSoccerArt
    let players: BumpSoccerPlayers
    var duel: BumpSoccerDuelStore?

    var body: some View {
        let layout = BumpSoccerWindowLayout.self
        HStack(alignment: .top, spacing: layout.columnSpacing) {
            if BumpSoccerDuelSlot.isOpen(), let duel {
                // 1:1 칸(받은 신청 · 보낸 신청 · 대기방 · 사람 · 전적). 서버 문이 닫혀 있으면 이 칸은 아예 없다(미리보기 그대로).
                BumpSoccerDuelLobbyColumn(store: duel)
            } else {
                preview
            }
            practiceCard
        }
    }

    /// 고른 세기의 하늘로 킥오프 장면 한 장(멈춤).
    private var preview: some View {
        let run = BumpSoccerPracticeRun(level: model.level, seed: 1)
        let sprites = art.sprites(for: .practice(model.level))
        return VStack(spacing: 0) {
            Canvas(rendersAsynchronously: false) { context, size in
                var scene = BumpSoccerScene(run: run)
                scene.showsMeMarker = false   // 멈춘 미리보기 — '나 ▼' 는 판이 돌 때만
                BumpSoccerPainter.paint(scene, sprites: sprites, players: players, in: context, size: size)
            }
            .frame(width: BumpSoccerWindowLayout.canvasSize.width, height: BumpSoccerWindowLayout.canvasSize.height)
            .bumpSoccerCanvasFrame()
            BumpSoccerControlRow()
        }
        .accessibilityHidden(true)
    }

    private var practiceCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(BumpSoccerPracticeText.lobbyTitle)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(CheckTheme.primaryText)
            Text(BumpSoccerPracticeText.lobbyLine)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(CheckTheme.secondaryText)
                .padding(.top, 4)
            Text(BumpSoccerPracticeText.lobbyRules)   // 연습 엔진 규칙 값에서 만든 한 줄(12-08)
                .font(.system(size: 11))
                .foregroundStyle(CheckTheme.secondaryText.opacity(0.85))
                .padding(.top, 2)
            VStack(spacing: 10) {
                ForEach(BumpSoccerPracticeLevel.allCases, id: \.self) { level in
                    levelButton(level)
                }
            }
            .padding(.top, 18)
            .disabled(model.lockReason() != nil)
            .opacity(model.lockReason() != nil ? MiniGameLockBadge.lockedOpacity : 1)   // 〔GGL〕 막힌 칸 · 문과 같은 0.55
            if let reason = model.lockReason() {
                // 그룹 게임 막기(내 그룹이 이 게임을 막아 둠 · 스위치 켜짐) — 자물쇠 + 한 줄 까닭(GGL §3-3).
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold))
                    Text(reason).font(.system(size: 11.5, weight: .semibold)).lineLimit(2)
                }
                .foregroundStyle(CheckTheme.pending)
                .padding(.top, 10)
            }
            Spacer(minLength: 0)
            Text(BumpSoccerPracticeText.lobbyPick)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(CheckTheme.secondaryText)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: BumpSoccerWindowLayout.bodyHeight, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(CheckTheme.border, lineWidth: 1))
    }

    private func levelButton(_ level: BumpSoccerPracticeLevel) -> some View {
        let chosen = level == model.level
        let sky = BumpSoccerPainter.skyColors(.practice(level))
        return Button {
            model.start(level)
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .fill(LinearGradient(colors: [sky.top, sky.band], startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1))
                    .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(BumpSoccerNoticeText.levelName(level))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(CheckTheme.primaryText)
                    Text(BumpSoccerPracticeText.skyName(level))
                        .font(.system(size: 11))
                        .foregroundStyle(CheckTheme.secondaryText)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(chosen ? BumpSoccerInk.me : CheckTheme.secondaryText)
            }
            .padding(.horizontal, 14)
            .frame(height: BumpSoccerWindowLayout.lobbyLevelRowHeight)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(chosen ? BumpSoccerInk.me.opacity(0.14) : Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(chosen ? BumpSoccerInk.me.opacity(0.55) : CheckTheme.border, lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(BumpSoccerNoticeText.practiceChip(level))
    }
}

// MARK: 판 화면

struct BumpSoccerMatchView: View {
    let model: BumpSoccerPracticeModel
    let me: ChessPlayerFace
    let art: BumpSoccerArt
    let players: BumpSoccerPlayers
    var frameRateMonitor: MiniGameFrameRateMonitor?

    var body: some View {
        let layout = BumpSoccerWindowLayout.self
        HStack(alignment: .top, spacing: layout.columnSpacing) {
            VStack(spacing: layout.sideSpacing) {
                BumpSoccerSideCard(caption: BumpSoccerPracticeText.meShort, badge: nil,
                                   face: CheckMascotAssets.image(for: .neutral, characterID: me.characterID),
                                   name: me.name, ink: BumpSoccerInk.me, goals: model.myGoals, art: art)
                leftAction
            }
            .frame(width: layout.sideColumnWidth)
            VStack(spacing: 0) {
                BumpSoccerCanvasLeaf(model: model, art: art, players: players, frameRateMonitor: frameRateMonitor)
                BumpSoccerControlRow()
            }
            VStack(spacing: layout.sideSpacing) {
                BumpSoccerSideCard(caption: BumpSoccerPracticeText.cpuCaption,
                                   badge: BumpSoccerNoticeText.levelName(model.level),
                                   face: BumpSoccerFaces.cpuFace(), name: BumpSoccerPracticeText.cpuName,
                                   ink: BumpSoccerInk.opponent, goals: model.theirGoals, art: art)
                rightAction
            }
            .frame(width: layout.sideColumnWidth)
        }
    }

    @ViewBuilder
    private var leftAction: some View {
        if model.phase == .finished {
            BumpSoccerActionButton(title: BumpSoccerPracticeText.again, systemImage: "arrow.counterclockwise",
                                   tint: CheckTheme.accent, prominent: true, enabled: model.resultUnlocked) {
                model.again()
            }
        } else {
            BumpSoccerActionButton(title: BumpSoccerPracticeText.quit, systemImage: "stop.fill",
                                   tint: CheckTheme.offWork, prominent: false, enabled: true) {
                model.quit()
            }
        }
    }

    @ViewBuilder
    private var rightAction: some View {
        if model.phase == .finished {
            BumpSoccerActionButton(title: BumpSoccerPracticeText.toLobby, systemImage: "chevron.left",
                                   tint: CheckTheme.offWork, prominent: false, enabled: model.resultUnlocked) {
                model.toLobby()
            }
        } else {
            Text(BumpSoccerPracticeText.levelHint)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(CheckTheme.secondaryText)
                .frame(maxWidth: .infinity)
                .frame(height: BumpSoccerWindowLayout.actionRowHeight)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.03)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(CheckTheme.border, lineWidth: 1))
        }
    }
}

/// 옆 카드(나 · 컴퓨터) — 머리 · 얼굴 · 이름(색 점) · 선 · 골 숫자 · 공 다섯.
struct BumpSoccerSideCard: View {
    let caption: String
    let badge: String?
    let face: NSImage?
    let name: String
    let ink: Color
    /// 골 수. nil = 모름(1:1 최종 보고 뒤 다시 켠 앱) — 숫자 자리 '—' · 공 다섯은 빈 고리.
    let goals: Int64?
    let art: BumpSoccerArt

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
            .padding(.top, 30)
            HStack(spacing: 7) {
                Circle().fill(ink).frame(width: 9, height: 9)
                Text(name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
            }
            .frame(height: 22)
            .padding(.top, 10)
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1).padding(.horizontal, 20).padding(.top, 14)
            Text("골")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(CheckTheme.secondaryText)
                .padding(.top, 12)
            Text(goals.map { "\($0)" } ?? BumpSoccerDuelText.unknownScore)
                .font(.system(size: 46, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(goals == nil ? CheckTheme.secondaryText : ink)
                .frame(height: 52)
            HStack(spacing: 6) {
                ForEach(0..<5, id: \.self) { i in
                    if Int64(i) < (goals ?? 0) {
                        BumpSoccerBallIcon(art: art).frame(width: 15, height: 15)
                    } else {
                        Circle().stroke(Color.white.opacity(0.32), lineWidth: 1.5).frame(width: 13, height: 13).frame(width: 15, height: 15)
                    }
                }
            }
            .padding(.top, 6)
            Spacer(minLength: 0)
        }
        .frame(width: BumpSoccerWindowLayout.sideColumnWidth, height: BumpSoccerWindowLayout.sideCardHeight)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(CheckTheme.border, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// 옆 열 아래 단추 한 줄(34pt).
struct BumpSoccerActionButton: View {
    let title: String
    let systemImage: String
    let tint: Color
    let prominent: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: systemImage).font(.system(size: 10, weight: .bold))
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(prominent ? Color.white : tint)
            .frame(maxWidth: .infinity)
            .frame(height: BumpSoccerWindowLayout.actionRowHeight)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(prominent ? tint.opacity(enabled ? 0.85 : 0.35) : tint.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(tint.opacity(0.45), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

/// 판 아래 조작 줄 — '← → 이동 · ↑ 점프 · 스페이스 차기 · esc 정지'.
struct BumpSoccerControlRow: View {
    var body: some View {
        BumpSoccerKeyGuide(showsPause: true)
            .frame(width: BumpSoccerWindowLayout.canvasSize.width, height: BumpSoccerWindowLayout.controlRowHeight, alignment: .bottom)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(BumpSoccerPracticeText.canvasAccessibility)
    }
}

/// 조작 안내 한 줄(키 모양 글자) — 연습 판 아래 줄과 1:1 오른쪽 아래 칸이 같은 그림을 쓴다(12-07 K5). 1:1 은 정지가 없다.
struct BumpSoccerKeyGuide: View {
    var showsPause: Bool
    var spacing: CGFloat = 5

    var body: some View {
        HStack(spacing: spacing) {
            key("←"); key("→"); word(BumpSoccerPracticeText.keyMove)
            dot
            key("↑"); word(BumpSoccerPracticeText.keyJump)
            dot
            key(BumpSoccerPracticeText.spaceKey); word(BumpSoccerPracticeText.keyKick)
            if showsPause {
                dot
                key("esc"); word(BumpSoccerPracticeText.keyPause)
            }
        }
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

/// 판 캔버스 — **잎 뷰**. 프레임 루프(`model.frame(at:)`)를 부르는 곳은 여기 하나다.
struct BumpSoccerCanvasLeaf: View {
    let model: BumpSoccerPracticeModel
    let art: BumpSoccerArt
    let players: BumpSoccerPlayers
    var frameRateMonitor: MiniGameFrameRateMonitor?

    var body: some View {
        let hz = (frameRateMonitor ?? MiniGameFrameRateMonitor.shared).refreshHz
        let live = model.screen == .match && (model.run?.runsFrameLoop ?? false)
        let sprites = art.sprites(for: .practice(model.level))
        TimelineView(.animation(minimumInterval: MiniGameFrameRate.minimumInterval(forRefreshRate: hz), paused: !live)) { context in
            let run = model.run
            Canvas(rendersAsynchronously: false) { ctx, size in
                guard let run else { return }
                BumpSoccerPainter.paint(BumpSoccerScene(run: run), sprites: sprites, players: players, in: ctx, size: size)
            }
            .onChange(of: context.date) { _, date in
                model.frame(at: date)
            }
        }
        .frame(width: BumpSoccerWindowLayout.canvasSize.width, height: BumpSoccerWindowLayout.canvasSize.height)
        .contentShape(Rectangle())
        .onTapGesture { model.kick() }
        .overlay {
            if model.phase == .paused { BumpSoccerPauseCover(model: model) }
        }
        .bumpSoccerCanvasFrame()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(BumpSoccerPracticeText.canvasAccessibility)
    }
}

/// 정지 가림막(불투명 — 판을 가린다).
struct BumpSoccerPauseCover: View {
    let model: BumpSoccerPracticeModel

    var body: some View {
        ZStack {
            Rectangle().fill(CheckTheme.panel)
            VStack(spacing: 10) {
                Image(systemName: "pause.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.pending)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(CheckTheme.pending.opacity(0.16)))
                Text(BumpSoccerPracticeText.pausedTitle)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(CheckTheme.primaryText)
                Text("\(model.myGoals) : \(model.theirGoals)")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(CheckTheme.secondaryText)
                Button {
                    model.resume()
                } label: {
                    Text(BumpSoccerPracticeText.resume)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 140, height: 32)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.accent))
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                Text(BumpSoccerPracticeText.pausedHint)
                    .font(.system(size: 10.5))
                    .foregroundStyle(CheckTheme.secondaryText)
            }
        }
    }
}

// 테두리는 `strokeBorder`(안쪽 한 열)다 — `stroke` 는 모서리 선을 가운데로 걸쳐 1배 모니터에서 두 열에 반 밝기로 번진다(12-07 검토 · 렌더 시험
// `rendersCrispEdgesAtOneX`). 1.5pt 둘(판 캔버스 연보라 테 · 빈 골 자리 동그라미)은 시안 크기 그대로 걸친다.
extension View {
    /// 판 캔버스 테두리(모서리 14 · 연보라 테 — 시안).
    func bumpSoccerCanvasFrame() -> some View {
        let shape = RoundedRectangle(cornerRadius: BumpSoccerWindowLayout.canvasCorner, style: .continuous)
        return clipShape(shape)
            .overlay(shape.stroke(BumpSoccerInk.me.opacity(0.40), lineWidth: 1.5))
            .background(shape.fill(Color.black.opacity(0.25)).padding(-4))
    }
}
