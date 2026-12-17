import AppKit
import CheckCore
import Observation
import SwiftUI

// MARK: - 아잉 박치기 축구 창 화면 (RULES §3 연습 · §5.2 맥 888×470 · 시안 art3/final mac-practice.png)
//
// 창은 두 단계다(`.duelWindowStage` — 판이 서면 창이 판 크기로 바뀐다):
//   · **대기창**(맥 0.4.7 한 모양 · 대표 결재 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로") — 820×600 · 머리 52 ·
//     두 칸. 틀 · 부품은 공용 `DuelLobbyKit.swift` · `DuelLobbySheets.swift` · `DuelLobbyRooms.swift` 의 것이고, 시안
//     `.claude/mac-lobby-audit-1211/mock/shots/m-soccer.png` · 인계 `HANDOFF-0407-lobby.md` §3 · §10 의 칸을 세운다:
//       왼쪽 칸(나) = 그림 띠('2승 1패 0무 · 5등' · 내 루비) → 받은 신청 → 보낸 신청(있을 때만) → 연습(살구 아잉 · 세기 세 칸 · [연습 시작]).
//       오른쪽 칸(상대) = 기다리는 방(문이 열렸을 때만) → 상대 고르기 [신청]. 관전 · 순위는 이 게임에 없다(칸째 뺀다).
//     1:1 칸은 서버 문이 열렸을 때만(`BumpSoccerDuelSlot.isOpen` · 지금 조건) — 닫혀 있으면 오른쪽 칸은 지금처럼 킥오프 장면 한 장.
//     판돈은 서버가 둘 이상 줄 때만 [신청] 뒤 시트(아니면 지금처럼 바로 보냄), 규칙 한 줄 · 키 안내는 머리 책 단추 → 규칙 시트,
//     1:1 칸 위 주황 안내 글은 창 아래 알림 하나(§4 · §5). 옛 머리 '연습 · 기록 없음' 딱지는 대기창에서 없앴다(§5-6).
//     대기창 색은 공용 토큰(`DuelLobbyTheme`)뿐 — `BumpSoccerInk.me` 단추 · 칸 색은 걷었다.
//   · **판**(1:1 · 연습 — 지금 화면 · 지금 크기 888×470 그대로): 연습은 쉬움 · 보통 · 어려움 중 고른 세기로 한 경기(컴퓨터 = 살구 아잉) ·
//     순위 · 루비 · 서버 · 기록 없음.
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
    // 〔GGL v2 · 12-11〕 연습(컴퓨터 상대)은 그룹이 막지 않는다(대표 #d_HrSigZXx2cNw) — v1 의 연습 입구 잠금(`lockReason`)은 없앴다.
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
    /// 스냅샷 전용: 판돈 시트를 이 상대에게 띄운 채로 그린다. 앱은 nil.
    var previewStakeTarget: BumpSoccerDuelUserRow? = nil
    /// 스냅샷 전용: 규칙 시트를 띄운 채로 그린다. 앱은 false.
    var previewRules = false

    /// 스냅샷 전용(`bumpSoccerClipsListInsteadOfScroll`): 대기창 칸 · 시트를 ScrollView 대신 잘라 그리고, 창이 없으니 창 단계를 알리지
    /// 않는다(ImageRenderer 는 ScrollView 안쪽 · AppKit 뷰를 못 그린다) · 렌더 그림에 신호등 세 점을 그린다. 앱은 언제나 false.
    @Environment(\.bumpSoccerClipsListInsteadOfScroll) private var clipsListInsteadOfScroll

    /// [신청]을 누른 상대 — 서버가 판돈을 둘 이상 줄 때만 판돈 시트가 이 값으로 열린다. nil 이면 닫혀 있다.
    @State private var stakeTarget: BumpSoccerDuelUserRow?
    /// 머리 책 단추 → 규칙 시트.
    @State private var rulesVisible = false
    /// 기다리는 방 '+ 방 만들기' 시트.
    @State private var creatingRoom = false
    /// 연습 카드에서 고른 세기 칸(nil 이면 마지막 세기) — 1:1 문이 닫힌 창의 킥오프 장면도 이 세기의 하늘로(옛 로비: 고른 줄 = 장면 하늘).
    @State private var practicePick: Int?

    /// 대기창인가 — 1:1 판도 연습 판도 서 있지 않다. 1:1 판이 서 있으면 연습보다 앞선다(판이 서는 순간 연습은 앱 배선이 접는다).
    private var showsLobby: Bool { duel?.match == nil && model.screen == .lobby }

    var body: some View {
        Group {
            if showsLobby { lobby } else { board }
        }
        // 창 단계 — 대기창 820×600 ↔ 판(1:1 · 연습) 888×470(인계 §2). 렌더 시험(클립 갈래)은 창이 없으니 알리지 않는다.
        .duelWindowStage(showsLobby ? .lobby : .board(BumpSoccerWindowLayout.contentSize), isActive: !clipsListInsteadOfScroll)
        // 툴팁 말풍선 레이어 — 창 루트 하나(공용 책 단추 · 그림 띠 딱지의 말풍선).
        .checkTooltipLayer()
        .environment(\.colorScheme, .dark)
        .onChange(of: duel?.match?.id) { _, _ in
            // 판이 시작되면 로비가 사라진다 — 열려 있던 시트를 들고 있으면 로비로 돌아올 때 되살아난다.
            stakeTarget = nil
            creatingRoom = false
            rulesVisible = false
        }
    }

    // MARK: 대기창

    /// 1:1 칸(받은 · 보낸 신청 · 기다리는 방 · 상대 고르기)이 서는가 — 서버 문이 열렸고 스토어가 있을 때만(지금 조건 그대로).
    private var duelShown: BumpSoccerDuelStore? {
        guard BumpSoccerDuelSlot.isOpen(), let duel else { return nil }
        return duel
    }

    private var lobby: some View {
        let clips = clipsListInsteadOfScroll
        let open = duelShown
        return DuelLobbyFrame(
            title: BumpSoccerNoticeText.gameName,
            onRules: { rulesVisible = true },
            notice: lobbyNotice(open),
            sheet: lobbySheet(open),
            onDismissSheet: dismissLobbySheet,
            scrolls: !clips,
            drawsWindowDots: clips,
            noticeStays: clips
        ) {
            BumpSoccerLobbyMine(model: model, duel: open, practicePick: $practicePick)
        } right: {
            if let open {
                BumpSoccerLobbyOthers(store: open, loadsRooms: !clips,
                                      onChallenge: { person in challenge(person, store: open) },
                                      onCreateRoom: { creatingRoom = true })
            } else {
                // 1:1 문이 닫혀 있으면(서버 문 · 스토어 없음) 상대 칸 대신 지금처럼 고른 세기의 킥오프 장면 한 장.
                BumpSoccerLobbyPreview(level: BumpSoccerPracticeCard.level(at: practicePick ?? BumpSoccerPracticeCard.index(of: model.level)),
                                       art: art, players: resolvedPlayers)
            }
        }
        // 순위는 그림 띠 '내 전적' 딱지의 ' · N등' 에만 쓴다(옛 로비 내 전적 줄과 같다 — 순위 칸은 없다).
        .task(id: open == nil) {
            guard let open else { return }
            await open.loadRanking()
        }
    }

    /// [신청] — 서버가 판돈을 둘 이상 줄 때만 판돈 시트, 아니면 지금처럼 바로 보낸다(인계 §5-1 축구).
    private func challenge(_ person: BumpSoccerDuelUserRow, store: BumpSoccerDuelStore) {
        if BumpSoccerStakeSheet.isNeeded(store) {
            stakeTarget = person
        } else {
            Task { await store.challenge(userID: person.id) }
        }
    }

    /// 창 아래 알림 하나 — 축구 안내 먼저(같은 그룹 막힘은 경고), 없으면 방 칸 안내(인계 §4 알림 · §6). 옛 1:1 칸 위 주황 글 자리.
    private func lobbyNotice(_ store: BumpSoccerDuelStore?) -> DuelLobbyNotice? {
        guard let store else { return nil }
        if let text = store.notice {
            return DuelLobbyNotice(text: text, kind: BumpSoccerPanelText.isGameBlockedNotice(text) ? .warning : .info)
        }
        return DuelRoomsSection.notice()
    }

    /// 떠 있는 시트 하나 — 규칙 · 판돈 · 방 만들기(한 번에 하나 · 규칙이 앞).
    private func lobbySheet(_ store: BumpSoccerDuelStore?) -> AnyView? {
        let scrolls = !clipsListInsteadOfScroll
        if rulesVisible || previewRules {
            return AnyView(BumpSoccerRulesSheet(scrolls: scrolls, onClose: { rulesVisible = false }))
        }
        if let store, let target = stakeTarget ?? previewStakeTarget {
            return AnyView(BumpSoccerStakeSheet(store: store, target: target, scrolls: scrolls, onClose: { stakeTarget = nil }))
        }
        if store != nil, creatingRoom, let rooms = DuelRoomsHub.store {
            return AnyView(DuelCreateRoomSheet(store: rooms, game: .bumpSoccer, scrolls: scrolls, onClose: { creatingRoom = false }))
        }
        return nil
    }

    /// 시트 뒤 덮개를 누르면 위의 시트 하나를 닫는다.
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

    /// 판 화면(1:1 · 연습) — 0.4.7 대기창 범위 밖이라 지금 화면 · 지금 크기(888×470) 그대로다.
    private var board: some View {
        let layout = BumpSoccerWindowLayout.self
        return VStack(alignment: .leading, spacing: layout.headerSpacing) {
            if let duel, duel.match != nil {
                // 소개 한 줄은 그 판 행 규칙 값에서(12-08) — 판 행 규칙을 못 읽으면 1:1 본판 값.
                BumpSoccerHeader(art: art, subtitle: BumpSoccerNoticeText.rulesLine(duel.match?.rules?.engineRules ?? .duel),
                                 chip: BumpSoccerDuelText.oneOnOne + " · " + BumpSoccerDuelText.stake(duel.match?.stake ?? 0))
                BumpSoccerDuelMatchView(store: duel, me: me(), art: art, players: resolvedPlayers, frameRateMonitor: frameRateMonitor)
            } else {
                BumpSoccerHeader(art: art)
                BumpSoccerMatchView(model: model, me: me(), art: art, players: resolvedPlayers, frameRateMonitor: frameRateMonitor,
                                    newRoundsAllowed: !(duel?.isSwitchedOff ?? false))
            }
        }
        .padding(layout.contentPadding)
        .frame(width: layout.contentSize.width, height: layout.contentSize.height, alignment: .topLeading)
        .background(CheckTheme.background)
    }

    private var resolvedPlayers: BumpSoccerPlayers { players ?? BumpSoccerFaces.players() }
}

/// 판 화면 머리글 — 공 동그라미 · 이름 · 둘째 줄 · 오른쪽 칩(지금 그대로). 대기창 머리는 공용 `DuelLobbyFrame` 머리(이름 + 책)다.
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

// MARK: 대기창 — 왼쪽 칸(나)

/// ① 그림 띠(내 전적 · 내 루비) → ② 받은 신청 → ③ 보낸 신청 → ④ 연습. 받은 · 보낸 칸은 1:1 문이 열렸고 있을 때만 선다(§3).
/// 1:1 문이 닫혀 있으면(`duel` nil) 띠 딱지(1:1 전적 · 루비)도 없다 — 옛 연습만 도는 로비에도 없었다.
struct BumpSoccerLobbyMine: View {
    let model: BumpSoccerPracticeModel
    /// 1:1 문이 열린 스토어(닫혔으면 nil).
    let duel: BumpSoccerDuelStore?
    /// 연습 카드에서 고른 세기 칸(창 루트가 쥔다 — nil 이면 마지막 세기).
    @Binding var practicePick: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbyHeroBand(art: .bumpSoccer,
                              record: duel.flatMap { BumpSoccerPanelText.bandRecord(me: $0.lobby?.me, rank: $0.ranking?.me?.rank) },
                              trailing: duel.map { DuelLobbyBandTrailing.ruby(BumpSoccerPanelText.rubyBalance($0)) })
            if let duel { BumpSoccerDuelRequests(store: duel) }
            DuelLobbySectionHeader(title: DuelLobbyText.practice)
            BumpSoccerPracticeCard(model: model, picked: $practicePick)
        }
    }
}

/// ④ 연습 카드 — 살구 아잉 얼굴 · '컴퓨터와 연습' · '살구 아잉과 한 경기 · 루비 · 기록 없이' · 세기 세 칸(쉬움 '아침 하늘' │ 보통 '해질녘' │
/// 어려움 '밤 경기') · [연습 시작](인계 §5-3 축구 = 지금 세기 세 칸). 처음 고른 칸은 지금처럼 마지막에 한 세기(없으면 보통) — 칸을 고르는
/// 것만으로는 아무것도 남기지 않고, [연습 시작]이 지금 세기 단추와 같은 `model.start` 를 부른다(세기를 남기는 것도 그때).
struct BumpSoccerPracticeCard: View {
    let model: BumpSoccerPracticeModel
    /// 고른 칸(nil 이면 마지막 세기).
    @Binding var picked: Int?

    static let levels = BumpSoccerPracticeLevel.allCases.map {
        DuelLobbyChoice(title: BumpSoccerNoticeText.levelName($0), detail: BumpSoccerPracticeText.skyName($0))
    }

    /// 세기 → 칸 번호.
    static func index(of level: BumpSoccerPracticeLevel) -> Int {
        BumpSoccerPracticeLevel.allCases.firstIndex(of: level) ?? 0
    }

    /// 칸 번호 → 세기(범위 밖은 가장 가까운 칸).
    static func level(at index: Int) -> BumpSoccerPracticeLevel {
        let all = BumpSoccerPracticeLevel.allCases
        return all[min(max(0, index), all.count - 1)]
    }

    private var selection: Binding<Int> {
        Binding(get: { picked ?? Self.index(of: model.level) }, set: { picked = $0 })
    }

    var body: some View {
        DuelLobbyPracticeCard(
            title: DuelLobbyText.practiceAI,
            line: BumpSoccerPracticeText.lobbyLine,
            levels: Self.levels,
            level: selection,
            face: { BumpSoccerPracticeFace() },
            onStart: { model.start(Self.level(at: selection.wrappedValue)) }
        )
        .accessibilityElement(children: .contain)
    }
}

/// 연습 줄 얼굴 — 판의 컴퓨터 카드와 같은 살구 아잉(정면 아잉을 살구로 · `BumpSoccerFaces.cpuFace`). 그림이 없으면 컴퓨터 기호.
struct BumpSoccerPracticeFace: View {
    var body: some View {
        if let face = BumpSoccerFaces.cpuFace() {
            Image(nsImage: face)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .scaleEffect(1.18, anchor: .center)
                .frame(width: DuelLobbyLayout.faceSize, height: DuelLobbyLayout.faceSize)
                .background(Circle().fill(DuelLobbyTheme.surface2))
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(DuelLobbyTheme.stroke, lineWidth: 1))
                .accessibilityLabel(BumpSoccerPracticeText.cpuName)
        } else {
            DuelLobbySymbolFace(systemImage: "desktopcomputer")
        }
    }
}

/// 1:1 문이 닫힌 대기창의 오른쪽 칸 — 지금처럼 고른 세기의 하늘로 킥오프 장면 한 장(멈춤) + 조작 줄.
struct BumpSoccerLobbyPreview: View {
    let level: BumpSoccerPracticeLevel
    let art: BumpSoccerArt
    let players: BumpSoccerPlayers

    var body: some View {
        let run = BumpSoccerPracticeRun(level: level, seed: 1)
        let sprites = art.sprites(for: .practice(level))
        VStack(spacing: 0) {
            Canvas(rendersAsynchronously: false) { context, size in
                var scene = BumpSoccerScene(run: run)
                scene.showsMeMarker = false   // 멈춘 미리보기 — '나 ▼' 는 판이 돌 때만
                BumpSoccerPainter.paint(scene, sprites: sprites, players: players, in: context, size: size)
            }
            .frame(width: BumpSoccerWindowLayout.canvasSize.width, height: BumpSoccerWindowLayout.canvasSize.height)
            .bumpSoccerCanvasFrame()
            BumpSoccerControlRow()
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .accessibilityHidden(true)
    }
}

/// 규칙 시트(인계 §5-2) — 머리 책 단추에서. 대기창에서 뺀 규칙 한 줄('60초 · 먼저 5골 · 같으면 연장 30초' — 1:1 칸 머리 · 연습 카드)과
/// 키 안내(옛 미리보기 아래 조작 줄 '← → 이동 · ↑ 점프 · 스페이스 차기 · esc 정지')를 모은다. 제목은 책 단추 이름 '규칙'.
struct BumpSoccerRulesSheet: View {
    var scrolls = true
    let onClose: () -> Void

    var body: some View {
        DuelRulesSheet(title: DuelLobbyText.rulesButton, scrolls: scrolls, content: {
            ForEach(BumpSoccerPanelText.rulesParagraphs, id: \.self) { DuelRulesParagraph(text: $0) }
            ForEach(BumpSoccerPanelText.controlKeys, id: \.self) { key in
                DuelRulesKeyLine(keys: key.keys, meaning: key.meaning)
            }
        }, onClose: onClose)
    }
}

// MARK: 판 화면

struct BumpSoccerMatchView: View {
    let model: BumpSoccerPracticeModel
    let me: ChessPlayerFace
    let art: BumpSoccerArt
    let players: BumpSoccerPlayers
    var frameRateMonitor: MiniGameFrameRateMonitor?
    /// 〔게임 스위치〕 `bump_soccer` 가 꺼지면 연습도 새 판이 없다 — 끝난 판의 [다시]를 숨긴다(하던 판은 끝까지).
    var newRoundsAllowed: Bool = true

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
            if newRoundsAllowed {
                BumpSoccerActionButton(title: BumpSoccerPracticeText.again, systemImage: "arrow.counterclockwise",
                                       tint: CheckTheme.accent, prominent: true, enabled: model.resultUnlocked) {
                    model.again()
                }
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
