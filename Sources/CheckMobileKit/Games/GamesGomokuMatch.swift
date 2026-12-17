#if os(iOS)
import CheckCore
import SwiftUI

/// 대국 화면(시안 B 09): 탭 막대 숨김 · 가운데 제목 + 판돈 부제 · 규칙 · 더보기(기권) · 상대 카드 · 판(화면 폭 − 24) · 내 카드 ·
/// 아래 반쯤 올라온 대화 서랍(판과 함께 보인다). 두 플레이어 카드는 대칭이다 — 캐릭터 초상 + 돌 배지, 차례인 쪽만 초록 테두리 + 초 링.
///
/// AI 판(1.0.1)도 이 화면이다 — 판 종류별 차이는 `GomokuPhoneMatchChrome` 표 하나가 정한다: 판돈 부제 대신 "AI 대국 · 기록 없음",
/// 대화 서랍(과 그 머리의 신고·차단)·상대 캐릭터·근무 상태 없음, AI 차례의 초 링 자리에 "생각 중", 시계 안내는 "떠나면 멈춰요".
struct GamesGomokuMatch: View {
    let store: GamesStore
    let match: GomokuMatchState
    @Binding var showsResignConfirm: Bool
    /// 데모 스크린샷 전용 미리보기 자리(DEBUG 데모에서만 값이 온다).
    var demoPreview: GomokuPoint?

    @State private var preview = GomokuTapPreview()
    @State private var focusedForbidden: GomokuForbiddenReason?
    @State private var forbiddenMemo = GamesGomokuForbiddenMemo()
    /// 이 화면(이 판)이 나타난 시각 — [기권] 누름 가드의 기준.
    @State private var shownAt: Date?
    @State private var chatExpanded = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    private var gomoku: GomokuStore { store.context.gomoku }
    private var chrome: GomokuPhoneMatchChrome { GomokuPhoneMatchChrome(match: match) }

    private var forbidden: [GomokuPoint: GomokuForbiddenReason] {
        let shows = !match.isFinished && match.myColor == .black && match.turn == .black
        return shows ? forbiddenMemo.points(for: match.board) : [:]
    }

    var body: some View {
        GeometryReader { screen in
            matchBody(visible: screen.size)
        }
    }

    private func matchBody(visible: CGSize) -> some View {
        let forbidden = forbidden
        let me = GamesMeIdentity.current(store.context)
        let previewPoint = preview.visiblePoint(match: match, isBusy: gomoku.isBusy, forbidden: forbidden)
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                GamesGomokuPlayerCard(
                    store: store, characterID: match.opponent.characterID, mood: match.opponent.mood,
                    name: match.opponent.displayName, center: match.opponent.center, isMe: false, color: match.myColor.opponent,
                    subtitle: (chrome.opponentSubtitle(color: match.myColor.opponent, isWorking: match.opponent.isWorking), MobileTheme.label2),
                    isTurn: match.turn == match.myColor.opponent, isAI: chrome.isAI
                )
                board(side: boardSide(in: visible), forbidden: forbidden)
                GamesGomokuPlayerCard(
                    store: store, characterID: me.characterID, mood: me.mood,
                    name: me.name ?? GomokuPhoneText.me, center: nil, isMe: me.name != nil, isMySeat: true, color: match.myColor,
                    subtitle: myLine(previewPoint: previewPoint), isTurn: match.turn == match.myColor
                )
                footLines
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.top, MobileTheme.space1)
            .padding(.bottom, MobileTheme.space3)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .gamesDemoScrollAnchor(isDemo: store.context.isDemo)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // AI 판에는 서랍이 없다 — 말을 나눌 상대도, 신고·차단할 사람도 없다(맥 AI 판은 그 자리에 안내 카드).
            if chrome.showsChatDrawer {
                GamesGomokuChatDrawer(store: gomoku, opponent: match.opponent,
                                      messages: store.context.links.messages, isExpanded: $chatExpanded)
            }
        }
        .hidesTabBar(for: .gomokuMatch)
        .toolbar {
            ToolbarItem(placement: .principal) {
                GamesNavTitle(title: GomokuPhoneText.title) {
                    if chrome.showsStake {
                        GamesStakeLine(stake: match.stake, suffix: GomokuPhoneText.stakeGainSuffix(match.stake), gemSize: 13)
                    } else {
                        GamesAIMatchLine(difficulty: store.context.gomoku.aiGame?.difficulty ?? store.context.gomoku.aiDifficulty)
                    }
                    // 내 판을 보고 있는 사람 수(0.3.65 — 명세 §3 '대국자 본인 화면: 판돈 칩 줄에 같이').
                    // 폰에서 판돈 칩이 서는 줄은 **내비 부제**다. 0 이면 서지 않으므로 AI 판에서도 모양이 그대로다.
                    GamesWatcherBadge(count: gomoku.spectatorCount, font: .caption)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                GamesGomokuRulesButton(store: gomoku)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) {
                        guard GomokuPhoneResignGuard.acceptsTap(shownAt: shownAt, now: store.context.clock.now()) else { return }
                        showsResignConfirm = true
                    } label: {
                        Label(GomokuPhoneText.resign, systemImage: "flag")
                    }
                    .disabled(match.isFinished || gomoku.isBusy)
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel(GomokuPhoneText.moreMenu)
            }
        }
        .onAppear {
            shownAt = store.context.clock.now()
            if let demoPreview {
                _ = preview.tap(demoPreview, match: match, isBusy: gomoku.isBusy, forbidden: forbidden)
            }
        }
        .onChange(of: match.id) { _, _ in
            shownAt = store.context.clock.now()
            preview.clear()
            focusedForbidden = nil
        }
        .onChange(of: match.moveCount) { _, _ in focusedForbidden = nil }
        .onChange(of: demoPreview) { _, point in
            guard let point else { return }
            _ = preview.tap(point, match: match, isBusy: gomoku.isBusy, forbidden: forbidden)
        }
        // 〔1.0.25 출시 전 · 대표 12-12〕 기권 확인 = 판 위 가운데 상자(`AingCenterConfirm` — 불투명 `surface` 라 대비는 시트 때와 같다). 문구 · 결과 그대로.
        .aingCenterConfirm(isPresented: $showsResignConfirm) {
            AingCenterConfirm(
                title: chrome.resignConfirmTitle,
                message: chrome.resignConfirmMessage,
                confirmTitle: GomokuPhoneText.resignNow,
                cancelTitle: GomokuPhoneText.keepPlaying,
                onConfirm: {
                    showsResignConfirm = false
                    Task { await gomoku.resign() }
                },
                onCancel: { showsResignConfirm = false }
            )
        }
    }

    // MARK: 판

    /// 판 한 장(가운데 정렬 — 기본 글자에서는 화면 폭 − 24 라 좌우 카드보다 4pt 씩 넓다).
    private func board(side: CGFloat, forbidden: [GomokuPoint: GomokuForbiddenReason]) -> some View {
        GamesGomokuPlayBoard(store: gomoku, match: match, side: side, forbidden: forbidden,
                             preview: $preview, focusedForbidden: $focusedForbidden)
            .frame(width: side, height: side)
            .shadow(color: colorScheme == .dark ? .black.opacity(0.35) : Color(red: 80 / 255, green: 50 / 255, blue: 10 / 255).opacity(0.18),
                    radius: 9, y: 6)
            // 내 차례 마지막 3초 — 판 안쪽 가장자리가 빨갛게 빛난다(0.3.51 · 맥과 같은 문턱·그림). 그림자 **뒤**에 얹는다: 앞에 두면
            // 5Hz 틱마다 그림자를 다시 굽는다. 판 뷰(`GamesGomokuPlayBoard`)는 시계를 모르므로 이 자리에서 시계를 넘긴다.
            .overlay { GamesGomokuBoardTimeWarning(store: store) }
            .frame(maxWidth: .infinity)
    }

    /// 판 한 변. 기본 글자에서는 **화면 폭 최대**(시안 B 09)지만, 글자가 커지면 플레이어 카드 두 장이 훨씬 높아져 판과
    /// '내 차례 · 남은 초' 카드가 한 화면에 들어가지 못했다(w15 검증 medium 6). 그때만 보이는 높이에 맞춰 판을 줄인다 —
    /// 대국에서 가장 중요한 상태(내 차례·남은 초)가 판보다 먼저다.
    private func boardSide(in visible: CGSize) -> CGFloat {
        let full = max(240, visible.width - 24)
        guard visible.height > 0, typeSize >= .xLarge else { return full }
        let fraction: CGFloat = typeSize.isAccessibilitySize ? 0.40 : 0.52
        return max(240, min(full, (visible.height * fraction).rounded()))
    }

    // MARK: 내 카드 부제

    /// 우선순위: 금수 자리를 눌렀다(빨강) > 안내 한 줄(앰버) > 내 차례(초록 · 미리보기 칸) > 상대 차례(회색).
    private func myLine(previewPoint: GomokuPoint?) -> (text: String, tint: Color) {
        if let focusedForbidden { return (GomokuPhoneText.forbiddenStatus(focusedForbidden), MobileTheme.danger) }
        if let notice = gomoku.notice { return (notice, MobileTheme.pending) }
        if match.turn == match.myColor {
            // 〔새 디자인 4단계 · U-04〕 내 차례 = accent(초록은 '근무 중' 뜻만).
            return (GomokuPhoneText.myTurn + " · " + GomokuPhoneText.myTurnHint(preview: previewPoint), MobileTheme.accent)
        }
        // AI 차례면 "AI가 생각 중이에요"(맥 상태줄) — 판이 멈춘 게 아니라 생각하는 중이라고 말한다.
        return (chrome.waitingLine(myColor: match.myColor), MobileTheme.label2)
    }

    /// 판 아래 작은 줄(시안 `.b-turnline`): 흑 패스 · 자동 착수 · 연속 경고 · 서버 시계 안내.
    private var footLines: some View {
        VStack(alignment: .leading, spacing: 4) {
            if match.blackPassed {
                footLine(GomokuPhoneText.blackPassed, tint: MobileTheme.label2)
            }
            if !match.autoPoints.isEmpty {
                footLine(GomokuPhoneText.autoPlacedCount(match.autoPoints.count), tint: MobileTheme.label2)
            }
            if let warning = gomoku.autoStreakWarning {
                footLine(warning, tint: MobileTheme.danger, weight: .semibold)
            }
            Label(chrome.clockLine, systemImage: "clock")
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func footLine(_ text: String, tint: Color, weight: Font.Weight = .regular) -> some View {
        Text(text)
            .font(.footnote.weight(weight))
            .foregroundStyle(tint)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - 플레이어 카드

/// 플레이어 한 장: 캐릭터 초상 32 + 돌 배지 · 이름(+ 센터 · '나') · 부제 ·
/// 오른쪽은 차례면 시계 글자, 아니면 상대의 방금 한 말(말풍선 — 8초 뒤 사라진다). 차례인 띠만 accentLine 테(새 디자인 4단계 선수 띠).
struct GamesGomokuPlayerCard: View {
    let store: GamesStore
    let characterID: String?
    let mood: CharacterMood
    let name: String
    /// 센터 **화면 글자**("서울") — 코어 `GomokuUser.center` 규약.
    let center: String?
    let isMe: Bool
    /// 내 자리 카드(이름을 몰라 '나' 칩이 없어도 — `isMe` 는 칩 판정이다). 초상이 읽는 말을 가른다(내 · 상대 캐릭터).
    var isMySeat: Bool = false
    let color: GomokuColor
    let subtitle: (text: String, tint: Color)
    let isTurn: Bool
    /// AI 상대 카드(1.0.1) — 캐릭터 대신 `cpu` 얼굴, 초 링 대신 "생각 중", 말풍선 없음. **맨 끝 · 기본값**이라 사람 판 호출부는 그대로다.
    var isAI: Bool = false

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // 〔새 디자인 4단계〕 선수 띠(`GamesPlayerBand` — Band 52 · 얼굴 32 · 차례 accentLine 테 · 오른쪽 시계 글자).
        GamesPlayerBand(isTurn: isTurn, status: subtitle) {
            if isAI {
                GamesGomokuAIPortrait(size: GamesPlayerBandMetrics.face, stone: color)
            } else {
                CharacterPortrait(id: characterID, mood: mood, size: GamesPlayerBandMetrics.face, badge: .stone(isBlack: color == .black),
                                  subject: isMySeat ? .mine : .opponent)
            }
        } name: {
            PersonName(name, center: CenterLabel.serverValue(forDisplay: center), isMe: isMe, font: MobileTheme.type15Strong)
        } trailing: {
            if isTurn {
                // AI 차례에는 시계가 없다(마감이 없어 0초로 빨갛게 선다) — "생각 중" 표시가 그 자리에 선다(맥과 같다).
                if isAI {
                    GamesGomokuAIThinkingMark()
                        .frame(width: GamesPlayerBandMetrics.face + 8, height: GamesPlayerBandMetrics.face + 8)
                } else {
                    GamesGomokuTurnClock(store: store, isMine: isMySeat)
                }
            } else if !isMe, !isAI, !typeSize.isAccessibilitySize {
                GamesGomokuSayBubble(store: store)
            }
        }
    }
}

/// 상대가 방금 한 말(시안 `.b-saybub`) — 대화 서랍을 보지 않아도 판 위에서 읽힌다. 8초가 지나면 사라진다.
private struct GamesGomokuSayBubble: View {
    let store: GamesStore
    static let holdSeconds: TimeInterval = 8

    var body: some View {
        let gomoku = store.context.gomoku
        if !gomoku.isMuted, let last = gomoku.chat.last(where: { !$0.isMine }) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                if store.context.clock.now().timeIntervalSince(last.sentAt) < Self.holdSeconds {
                    Text(last.body)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MobileTheme.bubbleIn))
                        .accessibilityLabel("상대: " + last.body)
                }
            }
            .fixedSize()
        }
    }
}

/// 차례인 사람의 시계 글자 — **잎 뷰**. 남은 시간은 코어가 서버 마감으로 계산한다(`remainingSeconds(now:)`).
/// 〔새 디자인 4단계〕 옛 초 링(44 · 초록/앰버/빨강) → `GamesTurnClockText`(type17 고정폭 · 내 차례 accent · 10초 이하 danger).
struct GamesGomokuTurnClock: View {
    let store: GamesStore
    let isMine: Bool

    var body: some View {
        let gomoku = store.context.gomoku
        TimelineView(.animation(minimumInterval: 0.2, paused: !gomoku.isWindowVisible)) { _ in
            let remaining = gomoku.remainingSeconds(now: store.context.clock.now()) ?? 0
            GamesTurnClockText(seconds: remaining, text: GomokuPhoneText.remaining(remaining),
                               accessibility: GomokuPhoneText.clockAccessibility(remaining), isMine: isMine)
        }
    }
}

/// 내 차례 마지막 3초의 판 테두리 빛(0.3.51) — **잎 뷰**. 판정·세기·그림은 코어 `GomokuTurnWarning`(맥 `GomokuBoardTimeWarning` 과 한 벌)이고,
/// 여기는 초 링과 같은 시계(`store.context.clock` — 데모는 고정 시계, 테스트는 조작 시계)로 남은 초를 읽어 넘기기만 한다.
///
/// 상대 차례·AI 차례·멈춘 AI 시계·끝난 판에서는 꺼지고 TimelineView 도 멈춘다. 멈춘 TimelineView 는 마지막 그림을 들고 있으므로
/// 켜짐 판정을 본문에서 한 번 더 한다. 탭(미리보기·착수)과 보이스오버 칸 요소를 가리지 않는다.
struct GamesGomokuBoardTimeWarning: View {
    let store: GamesStore

    var body: some View {
        let gomoku = store.context.gomoku
        let watches = GomokuTurnWarning.watchesMyClock(gomoku.match)
        TimelineView(.animation(minimumInterval: 0.2, paused: !gomoku.isWindowVisible || !watches)) { _ in
            let remaining = GomokuTurnWarning.watchesMyClock(gomoku.match)
                ? gomoku.remainingSeconds(now: store.context.clock.now()) : nil
            if GomokuTurnWarning.isActive(remaining: remaining) {
                let intensity = GomokuTurnWarning.intensity(remaining: remaining)
                Canvas { context, size in
                    GomokuTurnWarning.drawEdgeGlow(into: &context, side: min(size.width, size.height), intensity: intensity)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - 결과

/// 결과 — 〔B14 · 새 디자인 4단계〕 대국과 같은 짜임(상대 띠 · 판 · 내 띠) 위에 **판 위 유리 덮개 하나**(`GamesResultOverlay`):
/// 내 캐릭터(이김 웃음 · 짐 시무룩) · 결과 제목 · 끝난 이유 · 루비 변화 + 오른쪽 위 접기(승리선 · 마지막 수 보기).
/// 단추는 화면 아래 고정 [로비로][같은 판돈으로 다시 신청] — 대화 서랍 위. 탭 막대는 대국과 같이 숨긴다.
/// 글 · 루비 값 · 다시 흐름은 옛 결과 카드 그대로다(비평 26 의 '긴 [다시]는 제 폭 · [로비로]가 남은 폭'도 단추 줄이 지킨다).
///
/// AI 판(1.0.1): 루비 변화 없음(±0 을 그리면 걸었다가 돌려받은 것처럼 읽힌다 — 맥과 같은 판단) · [같은 색으로 다시 두기]는 새 로컬 판 ·
/// 상대 띠는 AI · 서랍 대신 기록이 안 남는다는 한 줄.
struct GamesGomokuResult: View {
    let store: GamesStore
    let match: GomokuMatchState

    @State private var chatExpanded = false
    @State private var isFolded = GamesResultDemo.startsFolded
    @Environment(\.colorScheme) private var colorScheme

    private var gomoku: GomokuStore { store.context.gomoku }
    private var chrome: GomokuPhoneMatchChrome { GomokuPhoneMatchChrome(match: match) }

    private var delta: Int {
        if let rubyDelta = match.rubyDelta { return rubyDelta }
        switch match.outcome {
        // 승자 순이익 = `DuelFee.winnerNet`(서버 `duel_fee` 와 같은 식 — v0.3.64 부터 0 이라 +판돈). 패배 −판돈 · 무승부 0.
        case .won?: return DuelFee.winnerNet(stake: match.stake)
        case .lost?: return -match.stake
        default: return 0
        }
    }

    private var tone: GamesResultTone {
        switch match.outcome {
        case .won?: return .won
        case .lost?: return .lost
        default: return .draw
        }
    }

    /// 루비 칸 — 판돈 없는 판(0) · AI 판은 없음(그룹 개편 DU-04).
    private var ruby: (delta: Int, text: String)? {
        guard chrome.showsStake, match.stake > 0 else { return nil }
        return (delta, GomokuPhoneText.rubyDelta(delta))
    }

    var body: some View {
        let me = GamesMeIdentity.current(store.context)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                GamesGomokuPlayerCard(
                    store: store, characterID: match.opponent.characterID, mood: match.opponent.mood,
                    name: match.opponent.displayName, center: match.opponent.center, isMe: false, color: match.myColor.opponent,
                    subtitle: (chrome.opponentSubtitle(color: match.myColor.opponent, isWorking: match.opponent.isWorking), MobileTheme.label2),
                    isTurn: false, isAI: chrome.isAI
                )
                board(me: me)
                GamesGomokuPlayerCard(
                    store: store, characterID: me.characterID, mood: me.mood,
                    name: me.name ?? GomokuPhoneText.me, center: nil, isMe: me.name != nil, isMySeat: true, color: match.myColor,
                    subtitle: (GomokuPhoneText.stoneName(match.myColor), MobileTheme.label2), isTurn: false
                )
                if let notice = gomoku.notice {
                    InlineNotice(text: notice, kind: .warning)
                }
                if chrome.isAI {
                    Label {
                        Text(GomokuPhoneText.aiNoRecord)
                    } icon: {
                        Image(systemName: "cpu")
                            .foregroundStyle(MobileTheme.accent)
                    }
                    .font(MobileTheme.type13)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.top, MobileTheme.space1)
            .padding(.bottom, MobileTheme.space3)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .gamesDemoScrollAnchor(isDemo: store.context.isDemo)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                GamesBottomBar {
                    // 〔게임 스위치 12-12〕 꺼진 오목이면 다시 단추(사람 · 컴퓨터 상대 모두)를 숨긴다 — 로비로만.
                    GamesResultActions(againTitle: gomoku.isSwitchedOff ? nil : chrome.rematchTitle, againDisabled: gomoku.isBusy || gomoku.outgoing != nil,
                                       lobbyTitle: GomokuPhoneText.backToLobby,
                                       onLobby: { gomoku.backToLobby() }, onAgain: rematch)
                }
                if chrome.showsChatDrawer {
                    GamesGomokuChatDrawer(store: gomoku, opponent: match.opponent,
                                          messages: store.context.links.messages, isExpanded: $chatExpanded)
                }
            }
        }
        .hidesTabBar(for: .gomokuMatch)
        .toolbar {
            ToolbarItem(placement: .principal) {
                GamesNavTitle(title: GomokuPhoneText.title) {
                    if chrome.showsStake {
                        GamesStakeLine(stake: match.stake, suffix: GomokuPhoneText.stakeGainSuffix(match.stake), gemSize: 13)
                    } else {
                        GamesAIMatchLine(difficulty: store.context.gomoku.aiGame?.difficulty ?? store.context.gomoku.aiDifficulty)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                GamesGomokuRulesButton(store: gomoku)
            }
        }
        .onChange(of: match.id) { _, _ in isFolded = false }
        .sensoryFeedback(match.outcome == .won ? .success : .warning, trigger: match.id)
    }

    /// 승리선이 그어진 판(대국 판과 같은 폭 — 화면 폭 − 24) + 결과 덮개.
    private func board(me: GamesMeIdentity) -> some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    GamesGomokuBoardCanvas(board: match.board, geometry: GomokuPhoneBoardGeometry(side: geo.size.width),
                                           lastMove: match.lastMove, autoPoints: match.autoPoints,
                                           winLine: match.endReason == .five ? GomokuPhoneWinLine.ends(board: match.board, lastMove: match.lastMove) : nil,
                                           stoneSkins: match.stoneSkins)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(GomokuPhoneText.boardAccessibility(match, forbiddenCount: 0))
                }
            }
            .shadow(color: colorScheme == .dark ? .black.opacity(0.35) : Color(red: 80 / 255, green: 50 / 255, blue: 10 / 255).opacity(0.18),
                    radius: 9, y: 6)
            .overlay {
                GamesResultOverlay(title: GomokuPhoneText.outcomeTitle(match.outcome), tone: tone,
                                   reason: chrome.endReason(match.endReason, outcome: match.outcome), ruby: ruby,
                                   isFolded: $isFolded) {
                    CharacterPortrait(id: me.characterID, mood: .plain, size: GamesResultOverlayMetrics.portrait,
                                      badge: .stone(isBlack: match.myColor == .black), expression: tone == .lost ? .negative : .neutral)
                }
            }
            .padding(.horizontal, 12 - MobileTheme.sideMargin)
    }

    private func rematch() {
        // AI 판의 "다시"는 신청이 아니라 같은 색의 새 로컬 판이다(맥 [같은 색으로 다시 두기]와 같은 문).
        if chrome.isAI {
            gomoku.restartAIMatch()
        } else {
            Task { await gomoku.rematch() }
        }
    }
}

/// AI 판의 내비 부제(판돈 줄 자리) — 걸린 루비가 없다는 것을 같은 자리에서 말한다(맥 AI 판 판돈 칩 자리의 "AI 대국 · 기록 없음").
private struct GamesAIMatchLine: View {
    /// 이 판의 난이도(폰 1.0.18 — 맥 0.3.82 과 같이 칩에 "AI 대국 · 보통 · 기록 없음").
    let difficulty: GomokuAIDifficulty

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "cpu")
                .accessibilityHidden(true)
            Text(GomokuPhoneText.aiStakeChip(difficulty))
        }
        .accessibilityElement(children: .combine)
    }
}

#endif
