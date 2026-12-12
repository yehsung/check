import AppKit
import SwiftUI
import CheckCore

// MARK: - 1:1 테트리스 창 화면 (v0.3.60)
//
// `CheckTetrisDuelWindowController` 가 담는 화면이다: 로비 → 대결(준비 → 카운트다운 3·2·1 → 판 → 결과) · 관전.
// 상태·동작은 전부 `TetrisDuelStore`(CheckCore)에 있고 여기는 **그리기와 탭 전달**만 한다.
//
// 0.4.7(대표 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로"): 로비는 열두 1:1 창이 같이 쓰는
// 대기창(820×600 · 머리 52 · 두 칸 — `DuelLobbyKit.swift`)이다. 왼쪽 = 나(그림 띠 · 받은 신청 · 보낸 신청), 오른쪽 = 상대
// (기다리는 방 · 상대 고르기 · 지금 대결 중 · 테트리스 순위). 옛 [방 │ 상대 고르기 │ 순위] 탭 · 머리 칩 · 가운데 판돈 창 · 규칙 덮개는
// 칸 · 그림 띠 딱지 · 판돈 시트 · 규칙 시트로 옮겼다. 판 화면(대결 · 결과 · 관전)은 지금 화면 · 지금 크기(900×554) 그대로이고,
// 판이 서면 창이 그 크기로 바뀐다(`DuelWindowStage.swift`).
//
// 이 파일이 지키는 약속(체스 화면에서 물려받은 것 + 테트리스에서 새로 생긴 것):
//   · **Picker/Menu/TextField 를 쓰지 않는다**(ImageRenderer 가 노란 상자로 그리거나 아무것도 안 그린다 — 체스 머리 주석).
//     탭·판돈 고르기·수락·기권은 전부 Button + Shape 다.
//   · ★ **판(`store.duel`)은 관찰 대상이 아니다.** 프레임마다 바뀌는 값이라 관찰하면 그 값을 읽는 모든 뷰가 매 걸음
//     무효화된다. 그래서 판 칸·떨어지는 조각·경과 초·카운트다운은 **잎 뷰의 TimelineView 안에서만** 읽는다
//     (`TetrisDuelBoardView` · `TetrisDuelElapsedLeaf`). 조각이 굳을 때만 바뀌는 숫자(지운 줄·공격·들어올 줄·속도)는
//     관찰 가능한 `store.myStats` 로 읽는다.
//   · **상대 판은 스냅숏이 올 때만 다시 그린다**(`store.match?.opponentBoard` — 관찰 값이고 보고 응답 또는 판 표시 프레임
//     (판 전용 Broadcast · 1초 + 공격 즉시)을 받을 때만 바뀐다. 두 길의 병합은 코어가 한다 — 이 뷰는 값만 읽는다).
//   · 판의 프레임 루프는 **창이 보일 때만** 돈다. 창이 숨어도 판은 스토어의 판 루프가 민다(설계 D10) — 이 뷰의 틱은
//     "더 자주 그리기" 일 뿐이다(같은 시각이면 멱등).
//   · 문구는 `TetrisDuelText`(화면 글자)와 `TetrisDuelNoticeText`(안내·결과 사유, 코어) 두 표에만 있다.

// MARK: - 아이콘 한 출처

/// 1:1 테트리스를 가리키는 아이콘 한 출처(창 머리글 · 팝오버 배너). 두 판이 나란히 선 그림이다 —
/// 솔로 테트리스 칩(`square.grid.2x2.fill`)과 갈려야 "대결 창" 으로 읽힌다.
enum TetrisDuelEntryIcon {
    static let symbol = "rectangle.split.2x1.fill"
    /// 그 이름이 없는 맥에서 쓸 대체 기호.
    static let fallbackSymbol = "square.grid.2x2.fill"

    @MainActor
    static var resolved: String {
        NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil ? symbol : fallbackSymbol
    }
}

// MARK: - 문구

/// 1:1 테트리스 화면의 사용자 문구(순수 — 값으로 검증한다). 진단 어휘를 쓰지 않는다.
enum TetrisDuelText {
    static let title = "1:1 테트리스"
    static let subtitle = "공격형 · 먼저 꼭대기까지 쌓이면 져요"
    static let rulesButton = "규칙"
    static let rulesHelp = "1:1 테트리스 규칙을 봐요"
    static let rulesTitle = "1:1 테트리스 규칙"
    static let close = "닫기"

    /// 로비 상대 고르기 안내(0.4.7 — 로비에서 빼 규칙 시트로 모았다).
    static let lobbyCaption = "근무 중이 아니어도 신청하고 받을 수 있어요"
    static let emptyUsers = "지금 대결할 수 있는 사람이 없어요"
    static let loadingUsers = "상대 목록을 불러오고 있어요"
    static let usersLoadFailed = TetrisDuelNoticeText.checkConnection
    static let reloadUsers = "다시 불러오기"
    static let challenge = "신청"
    static let inMatch = "대결 중"
    static let working = "근무 중"
    /// 근무 중이 아닌 사람의 상태 자리(지금 글 그대로).
    static let notWorking = DuelLobbyText.notWorking

    static let stakeTitle = "판돈"
    /// 판돈 줄. 이기면 **순이익**(판돈 − 수수료, `DuelFee.winnerNet`) — 결과 카드의 루비 변화와 같은 숫자다.
    static func stakeLine(_ stake: Int) -> String { DuelGroupText.stakeLine(stake) }  // 0 = "판돈 없이"(그룹 개편 DU-04)
    static func stakePromptChosen(_ stake: Int) -> String { stake <= 0 ? DuelGroupText.stakeFree : "판돈 \(stakeLine(stake))" }
    static func challengeWithStake(_ stake: Int) -> String { stake <= 0 ? "\(DuelGroupText.stakeFree) 신청하기" : "\(stake) 걸고 신청하기" }
    static let stakeShortfall = CheckCoreShared.shortfallNotice(need: nil, have: nil)

    static func inviteBannerTitle(name: String) -> String { "\(name)님이 테트리스 대결을 신청했어요" }
    static let inviteBannerSubtitle = "1분 안에 응답하세요"
    static let acceptHelp = "수락하고 테트리스 창을 열어요"
    static let viewInvite = "보기"
    static let viewInviteHelp = "테트리스 창에서 이 신청을 봐요"
    static let accept = "수락"
    static let decline = "거절"
    static let cancel = "취소"
    /// 보낸 신청 줄 가운데 글(인계 §4 ③ '💎10 · 답을 기다려요 · 31초').
    static let outgoingWaiting = "답을 기다려요"

    static let liveTitle = "지금 대결 중"
    static let myMatch = "내 판"
    /// 대기창 순위 칸 머리(시안 m-tetris '테트리스 순위').
    static let rankingTitle = "테트리스 순위"

    /// 받은 신청 줄 둘째 줄 — '5 · 48초'(판돈 없으면 '판돈 없이 · 48초').
    static func incomingLine(stake: Int, seconds: Int) -> String {
        "\(DuelGroupText.stakeAmount(stake)) · \(DuelLobbyText.remaining(seconds: seconds))"
    }

    /// 보낸 신청 줄 둘째 줄 — '10 · 답을 기다려요 · 31초'(판돈 없으면 '판돈 없이 · …').
    static func outgoingLine(stake: Int, seconds: Int) -> String {
        "\(DuelGroupText.stakeAmount(stake)) · \(outgoingWaiting) · \(DuelLobbyText.remaining(seconds: seconds))"
    }

    /// 관전 줄 둘째 줄 — '5 · 1분 10초째 · 관전 1'(보는 사람이 없으면 관전 수를 빼고 · 판돈 없으면 '판돈 없이 · …').
    static func liveLine(stake: Int, elapsedSeconds: Int, watchers: Int) -> String {
        _ = elapsedSeconds  // 셋째 판(decl-15) — 지난 시간은 뺐다('5 · 관전 1')
        let head = DuelGroupText.stakeAmount(stake)
        return watchers > 0 ? "\(head) · \(watch) \(watchers)" : head
    }

    /// 순위 줄 오른쪽 값(승점) — '+8' · '0' · '-2'.
    static func rankValue(_ points: Int) -> String { points > 0 ? "+\(points)" : "\(points)" }

    /// 순위 칸 머리 오른쪽 — '승점 = 승 − 패'(서버가 기록 시작일을 주면 ' · M월 d일부터').
    static func rankCaption(since: Date?) -> String {
        guard let since else { return rankHelp }
        return "\(rankHelp) · \(rankSince(since))"
    }

    /// 대기창 알림의 꼴 — 그룹 게임 잠그기 거절 글(이름 붙은 것 포함)은 경고, 그 밖은 안내.
    static func noticeKind(_ text: String) -> DuelLobbyNotice.Kind {
        text == GameBlockText.blockedFallback || text.hasSuffix("사람끼리는 할 수 없는 게임이에요") ? .warning : .info
    }

    // ── 관전 (v0.3.65) ──
    static let watch = "관전"
    static let watchHelp = "이 대결을 구경해요"
    static let watching = "관전 중"
    static let watchLoading = "판을 불러오고 있어요"
    static let watchEnded = "대결이 끝났어요"
    static let watchDraw = "무승부로 끝났어요"
    /// 끝난 판의 승자 한 줄. **3인칭이다** — 관전자에게 "이겼어요" 는 누구 얘긴지 뜻이 없다.
    /// 쓰는 자리는 서버가 `match.winner`(uuid)를 실어 **어느 자리가 이겼는지 아는 때뿐**이다.
    static func watchWinner(_ name: String) -> String { "\(name) 승리" }
    /// 이긴 자리의 이름 카드 캡션(판 아래 줄). 위 머리글과 같은 사실을 짧게 되풀이한다.
    static let watchWinnerCaption = "승리"
    /// 진행 중 관전의 설명 줄. 관전자가 **쓸 수 있는 것이 하나도 없다**는 사실을 말한다.
    static let watchNoInput = "보기만 할 수 있어요"
    static let leaveWatch = "나가기"
    static let leaveWatchHelp = "관전을 끝내고 로비로 돌아가요"
    static let watchBoardMissing = "아직 판이 오지 않았어요"

    static let rankLoading = "순위를 불러오고 있어요"
    static let rankEmpty = "아직 순위가 없어요"
    static let rankFailed = TetrisDuelNoticeText.checkConnection
    static let rankSoon = "순위는 곧 열려요"
    static let rankHelp = "승점 = 승 − 패"
    static func rankSince(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.dateFormat = "M월 d일부터"
        return formatter.string(from: date)
    }

    static func record(_ record: TetrisDuelRecord?) -> String {
        guard let record else { return "0승 0패 0무" }
        return self.record(wins: record.wins, losses: record.losses, draws: record.draws)
    }

    static func record(wins: Int, losses: Int, draws: Int) -> String { "\(wins)승 \(losses)패 \(draws)무" }

    /// 내 전적 한 줄 — 로비 전적이 권위다. 순위 응답의 내 줄이 **같은 전적**일 때만 등수를 덧붙인다(두 출처를 섞지 않는다).
    /// 판 화면 머리 칩과 대기창 그림 띠 딱지가 같은 글을 읽는다.
    @MainActor
    static func recordLine(_ store: TetrisDuelStore) -> String {
        let line = Self.record(store.record)
        guard let mine = store.ranking?.me, let rank = mine.rank, let held = store.record,
              mine.wins == held.wins, mine.losses == held.losses, mine.draws == held.draws
        else { return line }
        return "\(line) · \(rank)위"
    }

    // ── 대결 화면 ──
    static let me = "나"
    static let elapsedTitle = "경과"
    /// 2분이 지나 가속이 걸렸다(설계 D7 — 레벨 바닥이 1 을 넘었다).
    static let speedUp = "속도 올라가는 중"
    static func speedLevel(_ level: Int) -> String { "레벨 \(level)" }
    static let connectionTrouble = "연결 확인 중"
    static let opponentSilent = "상대 연결 확인 중"
    static let linesTitle = "지운 줄"
    static let attackTitle = "보낸 공격"
    static let incomingLinesTitle = "들어올 줄"
    static let ready = "준비 완료"
    static let notReady = "들어오는 중"
    static let finishedPresence = "대결 끝"
    static let waitingTitle = "상대를 기다리는 중"
    static func waitingSubtitle(seconds: Int) -> String { "\(seconds)초 안에 둘 다 들어오면 시작해요" }
    static let waitingAction = "창을 열어 두세요"
    /// 한 판 한 기기(0.3.69) — 이 판은 같은 계정의 다른 기기가 둔다. 제목은 코어 `TetrisDuelNoticeText.otherDevice`.
    static let otherDeviceSubtitle = "신청하거나 수락한 기기에서만 둘 수 있어요"
    static let otherDeviceAction = "그 기기에서 이어 가세요"
    static let startingSoon = "곧 시작해요"
    static let playingNow = "대결 중"
    static let toppedOutTitle = "꼭대기에 닿았어요"
    static let toppedOutSubtitle = "결과를 기다리는 중"
    static let resign = "기권"
    static let confirmResign = "기권하기"
    static let keepPlaying = "계속하기"
    static let resignWarning = "기권하면 판돈을 잃어요"
    static let backToLobby = "로비로"
    static let keysTitle = "조작"
    /// 셋째 판(duel-result #4) — 오른쪽 칸 '⌨ 조작' 한 줄을 펼친 채로 두었는가(다음 판에도 그대로). 기본은 접힘.
    static let keysExpandedKey = "tetrisDuel.keysExpanded"
    static let keysFoldHelp = "누르면 조작 키를 펼치거나 접어요"
    // 셋째 판(duel-result #5 · #7~#10) — 판 위 결과 카드 하나의 단추 자리.
    static let rematch = "다시 신청"
    static let rematchHelp = "같은 상대 · 같은 판돈으로 다시 신청해요"
    static let rematchSent = "다시 신청 보냄"
    static func rematchIncoming(_ name: String) -> String { "\(name)님이 다시 하자고 해요" }
    static let rematchNotTaken = "상대가 받지 않았어요"
    /// 상대가 안 들어온 판(no_show) 결과 제목 — 비긴 판처럼 읽히는 '무승부예요' 대신(#7).
    static let voidTitle = "무효예요"
    /// 조작 안내(솔로와 같은 키). **ESC 정지는 없다** — 대결은 멈출 수 없다.
    static let keys: [(key: String, action: String)] = [
        ("← →", "이동"), ("↑ · X", "회전"), ("Z", "반대로 회전"),
        ("↓", "빨리 내리기"), ("스페이스", "바로 내리기"), ("C", "홀드")
    ]
    static let gameHint = "창을 가리거나 내려도 판은 계속 흘러가요"

    static func outcomeTitle(_ outcome: TetrisDuelOutcome?) -> String {
        switch outcome {
        case .won?: return "이겼어요"
        case .lost?: return "졌어요"
        case .draw?: return "무승부예요"
        case nil: return "대결이 끝났어요"
        }
    }

    /// 판 시계 글자(`m:ss`). 음수는 0 으로.
    static func clock(_ seconds: Double) -> String {
        let whole = Int(max(0, seconds).rounded(.down))
        return String(format: "%d:%02d", whole / 60, whole % 60)
    }

    /// 루비 증감 글자(+N / −N / 0).
    static func rubyDelta(_ value: Int) -> String { value > 0 ? "+\(value)" : "\(value)" }

    /// 규칙 보기의 줄들. 공격 표 · 가속 · 침묵 · 판돈은 **설계서 결정 그대로**다(D2 · D5 · D7 · D4).
    static let rules: [(title: String, detail: String)] = [
        ("공격", "2줄을 한 번에 지우면 상대에게 방해 줄 1줄, 3줄은 2줄, 4줄은 4줄을 보내요. "
            + "들어올 방해 줄이 있으면 내가 보낼 줄이 먼저 그것을 지워요."),
        ("방해 줄", "줄을 지우지 못한 채 조각이 굳으면 아래에서 회색 줄이 올라와요. 우물 왼쪽 빨간 막대가 들어올 줄이에요."),
        ("승부", "먼저 꼭대기까지 쌓이는 쪽이 져요. 2분이 지나면 떨어지는 속도가 점점 빨라져요."),
        ("연결", "창을 가리거나 내려도 판은 계속 흘러가요. 15초 넘게 연결이 끊기면 그쪽이 져요."),
        // v0.3.64: 판돈 수수료를 없앴다(사용자 결정 2026-10-22) — 이긴 사람은 판돈만큼 더 받는다(2×판돈).
        ("판돈", "수락하는 순간 두 사람 모두 판돈을 걸어요. 이기면 판돈만큼 더 받고, "
            + "무승부면 돌려받아요. 30초 안에 둘 다 들어오지 않아도 돌려받아요.")
    ]
}

// MARK: - 창 루트

struct TetrisDuelPanel: View {
    let store: TetrisDuelStore
    /// 내 얼굴을 읽는 문(앱 배선이 WorkTimerStore 에서 읽는다 — 체스와 같은 얼굴 값).
    var me: @MainActor () -> ChessPlayerFace = { ChessPlayerFace.fallback }
    /// 스냅샷 전용: 목록을 ScrollView 대신 클립으로 그린다(ImageRenderer 는 ScrollView 안을 못 그린다). 앱은 false.
    var clipsOverflowInsteadOfScroll: Bool = false
    /// 스냅샷 전용: 판돈 창을 이 상대에게 띄운 채로 그린다. 앱은 nil.
    var previewStakeTarget: TetrisDuelUser? = nil
    /// 스냅샷 전용: 판돈 창에서 이 판돈을 고른 상태로. 앱은 nil.
    var previewStakeSelection: TetrisDuelStake? = nil
    /// 스냅샷 전용: [기권] 자리를 확인 상태로. 앱은 false.
    var previewConfirmResign: Bool = false
    /// 스냅샷 전용: 규칙 창(대기창은 규칙 시트 · 판 화면은 규칙 덮개)을 띄운 채로. 앱은 false.
    var previewRules: Bool = false
    /// 스냅샷 전용: 판 화면 '⌨ 조작'을 펼친 채로(nil 이면 기억한 값). 앱은 nil.
    var previewKeysExpanded: Bool? = nil
    /// 스냅샷 전용: 결과 화면에서 [다시 신청]을 누른 뒤로(받지 않았어요 자리를 그릴 때). 앱은 false.
    var previewRematchAsked: Bool = false
    /// 사람 아바타의 캐릭터 한 표를 읽는 곳. nil 이면 이니셜로 떨어진다.
    var safety: WorkTimerStore? = nil

    @State private var confirmResign = false
    @State private var stakeTarget: TetrisDuelUser?
    @State private var rulesVisible = false
    /// 결과 화면에서 [다시 신청]을 눌렀는가(셋째 판 duel-result #8 · #10). 판이 바뀌면 내린다.
    @State private var rematchAsked = false
    /// 대기방 '+ 방 만들기' 시트(0.4.7 — 방 칸이 오른쪽 칸 맨 위로 올라오며 방 만들기도 판돈 시트 꼴이 됐다).
    @State private var creatingRoom = false

    private var activeStakeTarget: TetrisDuelUser? { stakeTarget ?? previewStakeTarget }
    private var myUserID: String? { safety?.session?.userID.lowercased() }
    /// 대기창 단계인가 — 내 판(준비 · 대결 · 결과)도 관전도 아니다. 아니면 판 단계(창이 판 크기 900×554 로 바뀐다).
    private var isLobby: Bool { !(store.match != nil && store.phase != .lobby) && store.spectating == nil }

    var body: some View {
        stageContent
            // 툴팁 말풍선 레이어 — 창 루트 하나(새 창 루트에는 이 한 줄이 반드시 있어야 말풍선이 뜬다).
            .checkTooltipLayer()
            // 사람 아바타의 캐릭터 한 표. nil 이면 빈 표 = 모르는 사람은 착용값·그마저 없으면 이니셜.
            .appUserAvatarCharacters(from: safety)
            // 대기창 820×600 ↔ 판 900×554(인계 §2). 스냅숏은 창이 없다 — AppKit 뷰를 깔지 않는다.
            .duelWindowStage(isLobby ? .lobby : .board(TetrisDuelWindowLayout.contentSize),
                             isActive: !clipsOverflowInsteadOfScroll)
            .onChange(of: store.match?.id) { _, _ in
                confirmResign = false
                rematchAsked = false
                // 판이 시작되면 로비가 사라진다 — 열려 있던 판돈 시트를 들고 있으면 로비로 돌아올 때 되살아난다.
                stakeTarget = nil
            }
            // 기권 확인은 **그 판 그 화면에서 연 것**만 산다.
            .onChange(of: store.phase) { _, _ in confirmResign = false }
            .onChange(of: store.isWindowVisible) { _, _ in confirmResign = false }
    }

    @ViewBuilder
    private var stageContent: some View {
        if isLobby {
            lobby
        } else {
            board
        }
    }

    // MARK: 판 단계(대결 · 결과 · 관전) — 0.4.6 화면 그대로

    private var board: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: TetrisDuelWindowLayout.headerSpacing) {
                TetrisDuelHeader(store: store, onRules: { rulesVisible = true })
                    .frame(height: TetrisDuelWindowLayout.headerHeight)
                content
                    .frame(width: TetrisDuelWindowLayout.innerWidth, height: TetrisDuelWindowLayout.bodyHeight,
                           alignment: .topLeading)
            }
            .padding(TetrisDuelWindowLayout.contentPadding)
            if rulesVisible || previewRules {
                TetrisDuelRulesOverlay(onClose: { rulesVisible = false })
            }
        }
        .frame(width: TetrisDuelWindowLayout.contentSize.width, height: TetrisDuelWindowLayout.contentSize.height,
               alignment: .topLeading)
        .background(CheckTheme.background)
        .foregroundStyle(CheckTheme.primaryText)
    }

    @ViewBuilder
    private var content: some View {
        if let match = store.match, store.phase != .lobby {
            matchView(match)
        } else if let watch = store.spectating {
            // 관전은 **로비 자리**에 선다(`phase` 는 `.lobby` 그대로이고 `spectating` 하나가 화면을 가른다 — 체스와 같다).
            // 내 판 갈래를 **먼저** 본다: 내 판이 서면 스토어가 관전을 내리지만, 그 한 틱 사이에도 판이 관전을 이긴다.
            TetrisDuelSpectateView(store: store, watch: watch)
        }
    }

    // MARK: 대기창 단계(0.4.7 — 공용 틀 820×600 · 두 칸)

    private var lobby: some View {
        DuelLobbyFrame(
            title: TetrisDuelText.title,
            onRules: { rulesVisible = true },
            notice: lobbyNotice,
            sheet: lobbySheet,
            onDismissSheet: dismissSheet,
            scrolls: !clipsOverflowInsteadOfScroll,
            drawsWindowDots: clipsOverflowInsteadOfScroll,
            noticeStays: clipsOverflowInsteadOfScroll
        ) {
            TetrisDuelLobbyMine(store: store)
        } right: {
            TetrisDuelLobbyOthers(store: store, myUserID: myUserID,
                                  onChallenge: { stakeTarget = $0 }, onCreateRoom: { creatingRoom = true })
        }
        // 순위가 늘 보인다(옛 [순위] 탭을 열 때 묻던 한 번 — 60초 스로틀이라 폴링과 겹치지 않는다).
        .task { store.refreshRankingIfStale() }
    }

    /// 대기창 알림 하나 — 게임 안내가 먼저, 없으면 방 칸 안내(인계 §4 알림 · 지시서 5).
    private var lobbyNotice: DuelLobbyNotice? {
        if let text = store.notice { return DuelLobbyNotice(text: text, kind: TetrisDuelText.noticeKind(text)) }
        return DuelRoomsSection.notice()
    }

    /// 떠 있는 시트는 한 번에 하나 — 규칙 · 판돈 · 방 만들기 차례(옛 덮개 차례 그대로: 규칙이 먼저).
    private var lobbySheet: AnyView? {
        if rulesVisible || previewRules {
            return AnyView(TetrisDuelRulesSheet(scrolls: !clipsOverflowInsteadOfScroll, onClose: { rulesVisible = false }))
        }
        if let target = activeStakeTarget, store.phase == .lobby {
            return AnyView(TetrisDuelStakeSheet(store: store, target: target, initialSelection: previewStakeSelection,
                                                scrolls: !clipsOverflowInsteadOfScroll, onClose: { stakeTarget = nil }))
        }
        if creatingRoom, let rooms = DuelRoomsHub.store {
            return AnyView(DuelCreateRoomSheet(store: rooms, game: .tetris, scrolls: !clipsOverflowInsteadOfScroll,
                                               onClose: { creatingRoom = false }))
        }
        return nil
    }

    private func dismissSheet() {
        rulesVisible = false
        stakeTarget = nil
        creatingRoom = false
    }

    // MARK: 대결 (위 띠 + 세 열)

    private func matchView(_ match: TetrisDuelMatchState) -> some View {
        VStack(alignment: .leading, spacing: TetrisDuelWindowLayout.matchTopBarSpacing) {
            TetrisDuelTopBar(store: store, match: match)
                .frame(height: TetrisDuelWindowLayout.matchTopBarHeight)
            HStack(alignment: .top, spacing: TetrisDuelWindowLayout.columnSpacing) {
                VStack(spacing: TetrisDuelWindowLayout.playerCardSpacing) {
                    TetrisDuelMyCard(store: store, face: me())
                        .frame(height: TetrisDuelWindowLayout.playerCardHeight)
                    TetrisDuelBoardView(store: store)
                        .frame(width: TetrisDuelWindowLayout.canvasSize.width,
                               height: TetrisDuelWindowLayout.canvasSize.height)
                        .overlay {
                            // 셋째 판(duel-result #5) — 결과는 판 위 카드 하나가 말한다(오른쪽 결과 카드 · 아래 [로비로]는 없앴다).
                            if match.isFinished, store.phase == .finished {
                                TetrisDuelResultCard(store: store, match: match,
                                                     rematchAsked: Binding(get: { rematchAsked || previewRematchAsked },
                                                                           set: { rematchAsked = $0 }))
                            }
                        }
                }
                .frame(width: TetrisDuelWindowLayout.canvasSize.width)
                TetrisDuelOpponentColumn(store: store, match: match)
                    .frame(width: TetrisDuelWindowLayout.opponentColumnWidth,
                           height: TetrisDuelWindowLayout.matchColumnHeight, alignment: .top)
                TetrisDuelMatchSide(store: store, match: match, confirmResign: $confirmResign,
                                    showsConfirmPreview: previewConfirmResign, previewKeysExpanded: previewKeysExpanded)
                    .frame(width: TetrisDuelWindowLayout.sideColumnWidth,
                           height: TetrisDuelWindowLayout.matchColumnHeight, alignment: .top)
                    .clipped()
            }
        }
    }
}

// MARK: - 머리글

private struct TetrisDuelHeader: View {
    let store: TetrisDuelStore
    let onRules: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(CheckTheme.accent.opacity(0.18))
                Image(systemName: TetrisDuelEntryIcon.resolved)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
            }
            .frame(width: 38, height: 38)
            // 셋째 판(duel-result #1 · #2) — 머리는 게임 이름과 [규칙]만. 규칙 설명 줄은 [규칙] 안 첫 줄로,
            // 전적 · 루비 잔액 칩은 대기창(그림 띠)에서만 본다.
            Text(TetrisDuelText.title).font(.title3.weight(.bold))
            Spacer(minLength: 12)
            TetrisDuelActionButton(title: TetrisDuelText.rulesButton, icon: "book.fill", style: .outline,
                                   height: 30, action: onRules)
                .checkTooltip(TetrisDuelText.rulesHelp)
        }
    }
}

// MARK: - 대기창: 왼쪽 칸(나)

/// 대기창 왼쪽 칸 = 나(인계 §3 · §10 테트리스 줄): ① 그림 띠(내 전적 · 내 루비) → ② 받은 신청(있을 때만 · 여러 건이면 한 카드에
/// 줄로, 머리 오른쪽 'N건') → ③ 보낸 신청(있을 때만). 테트리스는 연습이 없다 — ④ 는 칸째 뺀다.
struct TetrisDuelLobbyMine: View {
    let store: TetrisDuelStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbyHeroBand(art: .tetris, record: TetrisDuelText.recordLine(store), trailing: .ruby(store.rubyBalance))
            let incoming = store.visibleIncomingInvites
            if !incoming.isEmpty {
                DuelLobbySectionHeader(
                    title: DuelLobbyText.received,
                    trailing: incoming.count > 1 ? .caption(DuelLobbyText.count(items: incoming.count)) : .none
                )
                DuelLobbyList(data: incoming, id: \.id) { invite in
                    TetrisDuelIncomingRow(store: store, invite: invite)
                }
            }
            if let outgoing = store.outgoing {
                DuelLobbySectionHeader(title: DuelLobbyText.sent)
                DuelLobbyCard { TetrisDuelOutgoingRow(store: store, invite: outgoing) }
            }
        }
    }
}

/// 대기창 줄의 얼굴(사진 → 캐릭터 → 머리글자).
@MainActor
private func tetrisLobbyFace(_ user: TetrisDuelUser, size: CGFloat = DuelLobbyLayout.faceSize,
                             showsWorking: Bool = false) -> DuelLobbyFace {
    DuelLobbyFace(name: user.displayName, userID: user.id, avatarURL: user.avatarURL.flatMap(URL.init(string:)),
                  characterHint: user.characterID, size: size, isWorking: showsWorking && user.isWorking)
}

/// 대기창 줄의 초 — 남은 초(신청 만료까지) · 흐른 초(판 시작부터). 음수는 0, 소수는 버린다(옛 `TetrisDuelText.clock` 과 같은 셈).
enum TetrisDuelLobbyClock {
    static func secondsLeft(until deadline: Date, now: Date) -> Int {
        Int(max(0, deadline.timeIntervalSince(now)).rounded(.down))
    }

    static func secondsSince(_ start: Date, now: Date) -> Int {
        Int(max(0, now.timeIntervalSince(start)).rounded(.down))
    }
}

/// ② 받은 신청 줄 — 얼굴 · 이름 · '💎5 · 이기면 +5 · 48초' · [거절][수락]. 남은 초는 **잎**에서만 흐르고 창이 안 보이면 멈춘다
/// (옛 `TetrisDuelCountdownText` 와 같은 규약 — '지금' 은 스토어 벽시계라 시험이 갈아 끼운다).
private struct TetrisDuelIncomingRow: View {
    let store: TetrisDuelStore
    let invite: TetrisDuelInvite

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { _ in
            let seconds = TetrisDuelLobbyClock.secondsLeft(until: invite.expiresAt, now: store.clock())
            DuelLobbyRow(
                title: invite.peer.displayName,
                line: .ruby(stake: invite.stake, text: TetrisDuelText.incomingLine(stake: invite.stake, seconds: seconds)),
                face: { tetrisLobbyFace(invite.peer) }
            ) {
                HStack(spacing: 6) {
                    DuelLobbyButton(title: TetrisDuelText.decline, kind: .secondary, isEnabled: !store.isBusy) {
                        Task { await store.respond(inviteID: invite.id, accept: false) }
                    }
                    DuelLobbyButton(title: TetrisDuelText.accept, kind: .primary, isEnabled: !store.isBusy) {
                        Task { await store.respond(inviteID: invite.id, accept: true) }
                    }
                }
            }
        }
    }
}

/// ③ 보낸 신청 줄 — 얼굴 · 이름 · '💎10 · 답을 기다려요 · 31초' · [취소].
private struct TetrisDuelOutgoingRow: View {
    let store: TetrisDuelStore
    let invite: TetrisDuelInvite

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { _ in
            let seconds = TetrisDuelLobbyClock.secondsLeft(until: invite.expiresAt, now: store.clock())
            DuelLobbyRow(
                title: invite.peer.displayName,
                line: .ruby(stake: invite.stake, text: TetrisDuelText.outgoingLine(stake: invite.stake, seconds: seconds)),
                face: { tetrisLobbyFace(invite.peer) }
            ) {
                DuelLobbyButton(title: TetrisDuelText.cancel, kind: .secondary, isEnabled: !store.isBusy) {
                    Task { await store.cancelChallenge() }
                }
            }
        }
    }
}

// MARK: - 대기창: 오른쪽 칸(상대)

/// 대기창 오른쪽 칸 = 상대: ⑤ 기다리는 방(서버가 문을 열었을 때만) → ⑥ 상대 고르기 → ⑦ 지금 대결 중(판이 있을 때만) → ⑧ 테트리스 순위.
/// 옛 [방 │ 상대 고르기 │ 순위] 탭은 없앴다 — 칸이 차례로 선다.
struct TetrisDuelLobbyOthers: View {
    let store: TetrisDuelStore
    let myUserID: String?
    let onChallenge: (TetrisDuelUser) -> Void
    let onCreateRoom: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelRoomsSection(game: .tetris, onCreate: onCreateRoom, isFirst: true)
            opponents
            live
            ranking
        }
    }

    // MARK: ⑥ 상대 고르기

    @ViewBuilder
    private var opponents: some View {
        let users = store.visibleUsers
        DuelLobbySectionHeader(
            title: DuelLobbyText.opponents,
            trailing: users.isEmpty ? .none : .caption(DuelLobbyText.count(people: users.count)),
            isFirst: !DuelRoomsSection.isAvailable()
        )
        DuelLobbyCard {
            if users.isEmpty {
                DuelLobbyEmptyRow(text: emptyText)
                if store.lobbyLoadFailed {
                    DuelLobbyButton(title: TetrisDuelText.reloadUsers, systemImage: "arrow.clockwise", kind: .secondary,
                                    fillsWidth: true) {
                        Task { await store.refreshLobby() }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
                }
            } else {
                // 서버 정렬 그대로(스토어 `sortedForLobby` 가 같은 규칙으로 되맞춘다 — 못 하는 사람은 맨 뒤).
                ForEach(Array(users.enumerated()), id: \.element.id) { index, user in
                    if index > 0 { DuelLobbyRowDivider() }
                    TetrisDuelOpponentRow(user: user, isEnabled: canChallenge(user), onChallenge: { onChallenge(user) })
                }
            }
        }
        // 〔GGL v2 · 인계 §6〕 같이 못 하는 사람이 하나라도 있으면 목록 아래 풀이 한 줄.
        if users.contains(where: \.gameBlocked) {
            DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
        }
    }

    /// [신청] — 서버가 어차피 거절할 상대(구버전 · 대결 중 · 집중)만 끈다. **근무 여부는 보지 않는다**(D1).
    private func canChallenge(_ user: TetrisDuelUser) -> Bool {
        // 〔GGL v2〕 같은 그룹이라 함께 못 하는 상대는 `canBeChallenged` 가 뺀다(서버 로비 `game_blocked` — 보는 사람 기준).
        user.canBeChallenged && !store.isBusy && store.availability == .available
    }

    private var emptyText: String {
        switch store.availability {
        case .updateRequired: return TetrisDuelNoticeText.updateMine
        case .serverMissing: return TetrisDuelNoticeText.unavailable
        case .available: break
        }
        if store.lobbyLoadFailed { return TetrisDuelText.usersLoadFailed }
        return store.hasLoadedLobby ? TetrisDuelText.emptyUsers : TetrisDuelText.loadingUsers
    }

    // MARK: ⑦ 지금 대결 중

    @ViewBuilder
    private var live: some View {
        let matches = store.liveMatches
        if !matches.isEmpty {
            DuelLobbySectionHeader(title: TetrisDuelText.liveTitle,
                                   trailing: .caption(DuelLobbyText.count(matches: matches.count)))
            DuelLobbyCard {
                ForEach(Array(matches.enumerated()), id: \.element.id) { index, live in
                    if index > 0 { DuelLobbyRowDivider(inset: TetrisDuelLiveRow.textInset) }
                    // [관전](v0.3.65): 주 스위치가 꺼진 배선에서는 **단추 자체를 두지 않는다**(`onWatch` nil).
                    // 잠금 게이트는 `watchUnavailable` 하나다 — `rankingUnavailable` 과 겸업시키면 멀쩡한
                    // 관전 입구가 순위 404 하나로 죽는다(오목이 2026-10-01 에 데인 자리).
                    TetrisDuelLiveRow(
                        store: store, live: live, isMine: isMine(live), canWatch: !store.watchUnavailable,
                        onWatch: store.spectatorFeaturesEnabled ? { store.startWatching(matchID: live.id) } : nil)
                }
            }
        }
    }

    private func isMine(_ live: TetrisDuelLiveMatch) -> Bool {
        if live.id == store.match?.id { return true }
        guard let myUserID else { return false }
        return live.a.id == myUserID || live.b.id == myUserID
    }

    // MARK: ⑧ 순위

    @ViewBuilder
    private var ranking: some View {
        DuelLobbySectionHeader(title: TetrisDuelText.rankingTitle,
                               trailing: .caption(TetrisDuelText.rankCaption(since: store.ranking?.recordSince)))
        DuelLobbyCard {
            if let board = store.ranking, !board.entries.isEmpty {
                // 서버 순서 그대로. 순위 줄은 사이 선 없이 — 내 줄 틴트가 카드 모서리를 넘지 않게 자른다.
                VStack(spacing: 0) {
                    ForEach(board.entries) { entry in
                        DuelLobbyRankRow(
                            rank: entry.rank, name: entry.user.displayName, isMe: entry.user.id == myUserID,
                            line: TetrisDuelText.record(wins: entry.wins, losses: entry.losses, draws: entry.draws),
                            value: TetrisDuelText.rankValue(entry.points)
                        ) {
                            tetrisLobbyFace(entry.user)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: DuelLobbyLayout.cardRadius, style: .continuous))
            } else {
                DuelLobbyEmptyRow(text: rankEmptyText)
            }
        }
    }

    private var rankEmptyText: String {
        if store.rankingUnavailable { return TetrisDuelText.rankSoon }
        if store.rankingLoadFailed, !store.hasLoadedRanking { return TetrisDuelText.rankFailed }
        if !store.hasLoadedRanking { return TetrisDuelText.rankLoading }
        return TetrisDuelText.rankEmpty
    }
}

/// ⑥ 상대 줄 60 — 얼굴 40(+ 근무 점) · 이름 · 상태 · [신청] 틴트. 못 거는 줄은 같은 단추 꺼진 꼴(글은 '신청' 그대로).
/// 〔GGL v2 · 인계 §6〕 같이 못 하는 사람 = 상태 자리 '이 게임 못 함' · 줄 흐림 0.55 · 맨 뒤(스토어 정렬) · 단추 글은 그대로 꺼짐.
struct TetrisDuelOpponentRow: View {
    let user: TetrisDuelUser
    let isEnabled: Bool
    let onChallenge: () -> Void

    var body: some View {
        DuelLobbyRow(title: user.displayName, line: Self.statusLine(user), dimmed: user.gameBlocked,
                     face: { tetrisLobbyFace(user, showsWorking: true) }) {
            DuelLobbyButton(title: TetrisDuelText.challenge, kind: .tint, isEnabled: isEnabled, action: onChallenge)
        }
    }

    /// 상태 글: 이 게임 못 함 > 구버전 > 대결 중 > 집중 모드 > 근무 중 > "—"(같은 상태는 같은 글 — 인계 §9).
    static func statusLine(_ user: TetrisDuelUser) -> DuelLobbyRowLine {
        if user.gameBlocked { return .muted(DuelLobbyText.blockedStatus) }
        if !user.isCapable { return .plain(DuelLobbyText.updateRequired) }
        if user.inMatch { return .plain(TetrisDuelText.inMatch) }
        if user.isFocused { return .plain(DuelLobbyText.focused) }
        return user.isWorking ? .working(TetrisDuelText.working) : .plain(TetrisDuelText.notWorking)
    }
}

/// ⑦ 관전 줄 64 — 겹친 얼굴 32 둘 · 'A vs B' · '💎5 · 1분 10초째 · 관전 1' · [관전](또는 내 판이면 '내 판' 딱지 · 주 스위치가
/// 꺼진 배선이면 아무것도). 공용 `DuelLobbyWatchRow` 와 같은 값이고 오른쪽 자리만 셋으로 가른다. 흐른 초는 잎에서만 흐른다.
private struct TetrisDuelLiveRow: View {
    let store: TetrisDuelStore
    let live: TetrisDuelLiveMatch
    let isMine: Bool
    /// [관전]을 누를 수 있는가(서버에 관전이 열렸는가). 잠기면 꺼진 꼴로 서 있다.
    var canWatch: Bool = true
    /// [관전]. **nil 이면 단추가 없다** — 주 스위치가 꺼진 배선이 그렇다.
    var onWatch: (() -> Void)? = nil

    /// 줄 사이 선 들여쓰기 = 왼쪽 16 + 겹친 얼굴 54 + 12.
    static let textInset: CGFloat = DuelLobbyLayout.rowInset + 54 + DuelLobbyLayout.rowGap

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { _ in
            let elapsed = TetrisDuelLobbyClock.secondsSince(live.startedAt, now: store.clock())
            HStack(spacing: DuelLobbyLayout.rowGap) {
                HStack(spacing: -10) {
                    tetrisLobbyFace(live.a, size: 32)
                    tetrisLobbyFace(live.b, size: 32)
                        .overlay(Circle().stroke(DuelLobbyTheme.surface, lineWidth: 2))
                }
                .frame(width: 54, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    Text(DuelLobbyText.versus(live.a.displayName, live.b.displayName))
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    DuelLobbyRowLineView(
                        line: .ruby(stake: live.stake.rawValue,
                                    text: TetrisDuelText.liveLine(stake: live.stake.rawValue, elapsedSeconds: elapsed,
                                                                  watchers: live.watchers)),
                        fontSize: 12)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
            }
            .padding(.horizontal, DuelLobbyLayout.rowInset)
            .frame(height: DuelLobbyLayout.watchRowHeight)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if isMine {
            DuelLobbyBadge(text: TetrisDuelText.myMatch)
        } else if let onWatch {
            DuelLobbyButton(title: TetrisDuelText.watch, systemImage: "eye", kind: .secondary, isEnabled: canWatch,
                            action: onWatch)
                .checkTooltip(canWatch ? TetrisDuelText.watchHelp : TetrisDuelNoticeText.unavailable)
        }
    }
}

// MARK: - 대결: 위 띠

private struct TetrisDuelTopBar: View {
    let store: TetrisDuelStore
    let match: TetrisDuelMatchState

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                if DuelGroupText.showsRuby(stake: match.stake) {  // 판돈 없는 판(0)은 루비 그림 · 머리말 없이 이름만(그룹 개편 DU-04)
                    Text(TetrisDuelText.stakeTitle).foregroundStyle(CheckTheme.secondaryText)
                    RubyIcon(size: 15)
                }
                // 셋째 판(duel-result #3) — '판돈 💎 5'만. '이기면 +5'는 같은 숫자라 판돈을 고르는 시트 도움 줄 한 곳에서만 말한다.
                Text(DuelGroupText.stakeAmount(match.stake)).monospacedDigit().lineLimit(1)
            }
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 12)
            .frame(height: TetrisDuelWindowLayout.matchTopBarHeight)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
            // 내 판을 보고 있는 사람 수(v0.3.65 — `tetris__state` 가 싣는다). **판돈 칩 줄**에 같이 선다. 0 이면 안 그린다.
            WatcherCountChip(count: store.spectatorCount, height: 22)
            TetrisDuelElapsedLeaf(store: store)
            if let floor = store.myStats?.levelFloor, floor > 1, !match.isFinished {
                // 2분이 지나 가속이 걸렸다(D7). 바닥은 10초마다 오르므로 이 칩은 그때만 다시 그려진다(관찰 값).
                HStack(spacing: 5) {
                    Image(systemName: "hare.fill")
                    Text(TetrisDuelText.speedUp)
                    Text(TetrisDuelText.speedLevel(floor)).monospacedDigit().foregroundStyle(CheckTheme.secondaryText)
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(CheckTheme.pending)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule().fill(CheckTheme.pending.opacity(0.16)))
                .overlay(Capsule().stroke(CheckTheme.pending.opacity(0.45), lineWidth: 1))
                .checkTooltip("2분이 지나면 떨어지는 속도가 점점 빨라져요")
            }
            Spacer(minLength: 4)
            if store.connectionTrouble {
                Label(TetrisDuelText.connectionTrouble, systemImage: "wifi.exclamationmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(CheckTheme.danger)
            }
        }
    }
}

/// 경과 시간 — **잎 뷰**(초를 읽는 것은 여기 TimelineView 뿐이다). 창이 안 보이거나 판이 아니면 멈춘다.
struct TetrisDuelElapsedLeaf: View {
    let store: TetrisDuelStore

    var body: some View {
        let live = store.isWindowVisible && store.phase == .playing
        TimelineView(.animation(minimumInterval: 0.5, paused: !live)) { _ in
            // 끝난 판은 **엔진에 흘린 판 시간**에서 멈춘다 — 단조 시계로 재면 결과 화면에서도 경과가 계속 자란다.
            let elapsed = store.phase == .finished
                ? (store.duel?.simulated ?? 0)
                : max(0, store.matchElapsedSeconds() ?? 0)
            HStack(spacing: 5) {
                Image(systemName: "timer")
                Text(TetrisDuelText.clock(elapsed)).monospacedDigit()
            }
            .font(.callout.weight(.bold))
            .foregroundStyle(CheckTheme.primaryText)
            .padding(.horizontal, 12)
            .frame(height: TetrisDuelWindowLayout.matchTopBarHeight)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
            .accessibilityLabel("\(TetrisDuelText.elapsedTitle) \(TetrisDuelText.clock(elapsed))")
        }
    }
}

// MARK: - 대결: 내 카드 · 내 판

private struct TetrisDuelMyCard: View {
    let store: TetrisDuelStore
    let face: ChessPlayerFace

    var body: some View {
        HStack(spacing: 10) {
            CharacterPortrait(characterID: face.characterID)
                .frame(width: 34, height: 34)
            HStack(spacing: 6) {
                Text(face.name)
                    .font(.callout.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(TetrisDuelText.me)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(CheckTheme.accent)
                    .padding(.horizontal, 6)
                    .frame(height: 16)
                    .background(Capsule().fill(CheckTheme.accent.opacity(0.18)))
            }
            // 셋째 판(duel-result #6) — 이름 칸에는 이름만. 지운 줄 · 보낸 공격은 판 왼쪽 아래 글자 겹이 같은 숫자를 말한다.
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CheckTheme.panel.opacity(0.9)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }
}

/// 내 판 — 캔버스 한 장(`TetrisBoardPainter`) + 글자 겹 + 덮개(준비·카운트다운·탑아웃·결과).
///
/// ★ 판은 **이 잎의 TimelineView 안에서만** 읽는다(`store.duel` 은 관찰 대상이 아니다). 프레임마다 `store.tick()` 을
/// 불러 판을 지금까지 미는데, 판 루프가 0.05초마다 같은 일을 하므로 이 틱이 없어도 판은 흐른다(창이 숨으면 이쪽이 멈춘다).
struct TetrisDuelBoardView: View {
    let store: TetrisDuelStore

    /// 판 구동기가 아직 없을 때(시드를 받기 전) 그릴 빈 판.
    private static let placeholder = TetrisGame(seed: 0)

    var body: some View {
        let phase = store.phase
        let live = store.isWindowVisible && (phase == .countdown || phase == .playing)
        TimelineView(.animation(minimumInterval: MiniGameFrameRate.minimumInterval(
            forRefreshRate: MiniGameFrameRateMonitor.shared.refreshHz), paused: !live)) { context in
            let game = store.duel?.game ?? Self.placeholder
            ZStack {
                Canvas(rendersAsynchronously: false) { canvas, size in
                    TetrisBoardPainter.drawGame(game, into: &canvas, size: size)
                }
                hud(game)
                overlay(phase: phase)
            }
            .onChange(of: context.date) { _, _ in
                TetrisDuelKeys.releaseStuckKeys(store: store)
                store.tick()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
    }

    private var accessibility: String {
        let stats = store.myStats
        return "내 판, \(TetrisDuelText.linesTitle) \(stats?.lines ?? 0), \(TetrisDuelText.incomingLinesTitle) "
            + "\(stats?.pendingGarbage ?? 0)"
    }

    // MARK: 글자 겹(솔로와 같은 자리 · 같은 크기 — 점수 대신 공격)

    private func hud(_ game: TetrisGame) -> some View {
        GeometryReader { geo in
            let t = MiniGameProjection(container: geo.size, logicalSize: TetrisLayout.logicalSize)
            ZStack(alignment: .topLeading) {
                place(t, CGRect(x: TetrisLayout.textMinX, y: TetrisLayout.labelY,
                                width: TetrisLayout.columnWidth, height: TetrisLayout.labelHeight)) {
                    caption("홀드")
                }
                place(t, CGRect(x: TetrisLayout.rightColumnX, y: TetrisLayout.labelY,
                                width: TetrisLayout.columnWidth, height: TetrisLayout.labelHeight)) {
                    caption("다음")
                }
                statBlock(t, captionY: TetrisLayout.levelCaptionY, valueY: TetrisLayout.levelValueY,
                          caption: "레벨", value: String(game.difficultyLevel))
                statBlock(t, captionY: TetrisLayout.linesCaptionY, valueY: TetrisLayout.linesValueY,
                          caption: "줄", value: String(game.lines))
                band(t, game: game)
            }
            .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
        }
        .allowsHitTesting(false)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(CheckTheme.secondaryText)
    }

    private func statBlock(_ t: MiniGameProjection, captionY: CGFloat, valueY: CGFloat,
                           caption: String, value: String) -> some View {
        ZStack(alignment: .topLeading) {
            place(t, CGRect(x: TetrisLayout.textMinX, y: captionY,
                            width: TetrisLayout.columnWidth, height: TetrisLayout.captionHeight)) {
                Text(caption)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(CheckTheme.secondaryText)
            }
            place(t, CGRect(x: TetrisLayout.textMinX, y: valueY,
                            width: TetrisLayout.columnWidth, height: TetrisLayout.valueHeight)) {
                Text(value)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(CheckTheme.primaryText)
            }
        }
    }

    /// 하단 밴드: 왼쪽 보낸 공격 · 오른쪽 들어올 줄(미터와 같은 빨강 — 막대가 무엇인지 글자로 한 번 말한다).
    private func band(_ t: MiniGameProjection, game: TetrisGame) -> some View {
        place(t, CGRect(x: TetrisLayout.textMinX, y: TetrisLayout.bandY,
                        width: TetrisLayout.textMaxX - TetrisLayout.textMinX, height: TetrisLayout.bandHeight)) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(TetrisDuelText.attackTitle)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(CheckTheme.secondaryText)
                Text(String(game.attackSentTotal))
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(CheckTheme.working)
                Spacer(minLength: 4)
                if game.pendingGarbageLines > 0 {
                    Text("\(TetrisDuelText.incomingLinesTitle) \(game.pendingGarbageLines)")
                        .font(.system(size: 9, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(TetrisDuelPalette.meterColor)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(TetrisDuelPalette.meterColor.opacity(0.18)))
                        .overlay(Capsule().stroke(TetrisDuelPalette.meterColor.opacity(0.5), lineWidth: 1))
                        .fixedSize()
                }
            }
        }
    }

    private func place<V: View>(_ t: MiniGameProjection, _ rect: CGRect, @ViewBuilder _ content: () -> V) -> some View {
        content()
            .frame(width: rect.width * t.scale, height: rect.height * t.scale, alignment: .leading)
            .position(x: t.x(rect.midX), y: t.y(rect.midY))
    }

    // MARK: 덮개

    @ViewBuilder
    private func overlay(phase: TetrisDuelPhase) -> some View {
        switch phase {
        case .ready where store.playingElsewhere:
            // 같은 계정의 다른 기기가 두는 판 — 이 창에는 판이 없다(코어가 구동기를 안 만든다). 기다리라는 말 대신 사실을 말한다.
            MiniGameOverlayCard(title: TetrisDuelNoticeText.otherDevice,
                                subtitle: TetrisDuelText.otherDeviceSubtitle,
                                action: TetrisDuelText.otherDeviceAction,
                                icon: "macbook.and.iphone", tint: CheckTheme.accent)
        case .ready:
            let seconds = readySecondsLeft()
            MiniGameOverlayCard(title: TetrisDuelText.waitingTitle,
                                subtitle: TetrisDuelText.waitingSubtitle(seconds: seconds),
                                action: TetrisDuelText.waitingAction,
                                icon: "hourglass", tint: CheckTheme.accent)
        case .countdown:
            let remaining = store.countdownSeconds() ?? 0
            VStack(spacing: 4) {
                Text(String(max(1, Int(remaining.rounded(.up)))))
                    .font(.system(size: 72, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(CheckTheme.primaryText)
                    .shadow(color: .black.opacity(0.6), radius: 6, y: 2)
                Text(TetrisDuelText.startingSoon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(CheckTheme.secondaryText)
            }
            .accessibilityLabel("\(TetrisDuelText.startingSoon) \(max(1, Int(remaining.rounded(.up))))")
        case .playing:
            if store.myStats?.toppedOut == true {
                MiniGameOverlayCard(title: TetrisDuelText.toppedOutTitle,
                                    subtitle: TetrisDuelText.toppedOutSubtitle,
                                    action: TetrisDuelText.playingNow,
                                    icon: "exclamationmark.triangle.fill", tint: CheckTheme.danger)
            }
        case .finished:
            // 셋째 판 — 결과 카드는 창 루트가 판 위에 얹는다(단추가 있어 판의 접근성 묶음 밖에 선다 · `TetrisDuelResultCard`).
            EmptyView()
        case .lobby:
            EmptyView()
        }
    }

    /// 준비 마감까지 남은 초(스토어 벽시계 — 테스트가 갈아 끼운다). 모르면 30.
    private func readySecondsLeft() -> Int {
        guard let deadline = store.match?.readyDeadline else { return 30 }
        return max(0, Int(deadline.timeIntervalSince(store.clock()).rounded(.up)))
    }
}

// MARK: - 대결: 상대 열

private struct TetrisDuelOpponentColumn: View {
    let store: TetrisDuelStore
    let match: TetrisDuelMatchState

    var body: some View {
        let board = match.opponentBoard
        VStack(spacing: TetrisDuelWindowLayout.playerCardSpacing) {
            HStack(spacing: 8) {
                // 대국 중 판 옆 선수 = 무대 → 초상(내 카드 · 관전 카드와 같은 꼴, 12-06 결재 #d_ZyQZSTg31DEm). 사진은 로비 줄의 것.
                CharacterPortrait(characterID: match.opponent.characterID ?? ChessPlayerFace.fallbackCharacterID)
                    .frame(width: 30, height: 30)
                    .stageFaceSpoken(.opponent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(match.opponent.displayName)
                        .font(.callout.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    // 셋째 판(duel-result #6) — 끝난 뒤엔 이름만('꼭대기에 닿았어요'는 상대 판 위 글이 말한다).
                    // 판 중의 '준비 완료' · '상대 연결 확인 중'은 판 위에 없는 말이라 남긴다.
                    if !match.isFinished {
                        TetrisDuelOpponentPresence(store: store, board: board, isFinished: false)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: TetrisDuelWindowLayout.playerCardHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CheckTheme.panel.opacity(0.9)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))

            VStack(spacing: 12) {
                // 상대 판 — 스냅숏이 올 때만 바뀌는 관찰 값이라 프레임 루프가 없다.
                Canvas(rendersAsynchronously: false) { canvas, size in
                    TetrisBoardPainter.drawMiniBoard(board.cells, into: &canvas, size: size)
                }
                .frame(width: TetrisMiniBoardLayout.boardSize.width, height: TetrisMiniBoardLayout.boardSize.height)
                .overlay {
                    if board.toppedOut {
                        Text(TetrisDuelText.toppedOutTitle)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(CheckTheme.danger)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.black.opacity(0.65)))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("상대 판")
                VStack(spacing: 6) {
                    statRow(TetrisDuelText.linesTitle, board.lines, tint: CheckTheme.primaryText)
                    statRow(TetrisDuelText.attackTitle, board.attackSent, tint: CheckTheme.working)
                    statRow(TetrisDuelText.incomingLinesTitle, board.pending,
                            tint: board.pending > 0 ? TetrisDuelPalette.meterColor : CheckTheme.secondaryText)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .tetrisDuelCard(padding: 0)
        }
    }

    private func statRow(_ title: String, _ value: Int, tint: Color) -> some View {
        HStack {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(CheckTheme.secondaryText)
            Spacer(minLength: 4)
            Text(String(value))
                .font(.callout.weight(.heavy))
                .monospacedDigit()
                .foregroundStyle(tint)
        }
    }
}

/// 상대 상태 한 줄 — 준비 · 연결 확인 중(잎 — 침묵 초를 읽는 것은 여기 TimelineView 뿐이다).
struct TetrisDuelOpponentPresence: View {
    let store: TetrisDuelStore
    let board: TetrisDuelOpponentBoard
    let isFinished: Bool

    /// 상대 보고가 이만큼 끊기면 "상대 연결 확인 중" 을 띄운다(서버 판정 15초의 1/3 — 1초 하트비트 서넛을 놓친 자리).
    /// 재료(`opponentSilenceSeconds`)는 DB 의 상대 last_seen 과 판 표시 프레임 수신 시각 중 **최근 쪽**이다 — 체크포인트(3초)
    /// 동안에도 프레임(1초)이 오면 뜨지 않고, 프레임과 보고가 함께 끊기면 뜬다(코어 `opponentSilenceSeconds`).
    static let silenceHintSeconds: TimeInterval = 5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible || isFinished)) { _ in
            let silent = !isFinished && board.ready && (store.opponentSilenceSeconds() ?? 0) >= Self.silenceHintSeconds
            Text(silent ? TetrisDuelText.opponentSilent : Self.label(board: board, phase: store.phase, isFinished: isFinished))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(silent ? CheckTheme.pending : CheckTheme.secondaryText)
                .lineLimit(1)
        }
    }

    /// "준비 완료" 는 판이 서기 전까지만 — 판 중·끝난 뒤에도 남으면 상대가 아직 안 들어온 것처럼 읽힌다.
    static func label(board: TetrisDuelOpponentBoard, phase: TetrisDuelPhase, isFinished: Bool) -> String {
        if board.toppedOut { return TetrisDuelText.toppedOutTitle }
        if !board.ready { return TetrisDuelText.notReady }
        if isFinished { return TetrisDuelText.finishedPresence }
        return phase == .playing ? TetrisDuelText.playingNow : TetrisDuelText.ready
    }
}

// MARK: - 대결: 오른쪽 열

/// 오른쪽 열 — 판 중: 상태 · '⌨ 조작' 한 줄 · [기권]. 끝난 뒤: '⌨ 조작' 한 줄만(셋째 판 duel-result #4 · #5 —
/// 결과는 판 위 결과 카드 하나가 말하고 [로비로]도 그 카드 안에 있다).
private struct TetrisDuelMatchSide: View {
    let store: TetrisDuelStore
    let match: TetrisDuelMatchState
    @Binding var confirmResign: Bool
    let showsConfirmPreview: Bool
    /// 스냅샷 전용: 조작 표를 펼친 채로(nil 이면 기억한 값).
    var previewKeysExpanded: Bool? = nil

    /// 펼친 채로 두면 다음 판에도 펼쳐진다(#4). 기본은 접힘.
    @AppStorage(TetrisDuelText.keysExpandedKey) private var keysExpanded = false

    private var showsConfirm: Bool { confirmResign || showsConfirmPreview }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !match.isFinished {
                statusBox
            }
            keysCard
            Spacer(minLength: 0)
            if !match.isFinished {
                actionRow
                    .frame(height: TetrisDuelWindowLayout.actionRowHeight)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var statusBox: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(headline)
                .font(.callout.weight(.bold))
                .foregroundStyle(store.phase == .playing ? CheckTheme.working : CheckTheme.pending)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tetrisDuelCard(padding: 12)
    }

    private var headline: String {
        switch store.phase {
        case .ready: return store.playingElsewhere ? TetrisDuelNoticeText.otherDevice : TetrisDuelText.waitingTitle
        case .countdown: return TetrisDuelText.startingSoon
        case .playing:
            return store.myStats?.toppedOut == true ? TetrisDuelText.toppedOutTitle : TetrisDuelText.playingNow
        case .finished, .lobby: return TetrisDuelText.outcomeTitle(match.outcome)
        }
    }

    private var detail: String? {
        // 제목이 이미 그 안내다 — 같은 줄을 두 번 쓰지 않는다.
        if store.playingElsewhere { return TetrisDuelText.otherDeviceSubtitle }
        if let notice = store.notice { return notice }
        switch store.phase {
        case .ready: return TetrisDuelText.waitingAction
        case .playing, .countdown: return TetrisDuelText.gameHint
        case .finished, .lobby: return nil
        }
    }

    /// '⌨ 조작 ⌄' 한 줄 — 누르면 여섯 줄이 같은 카드 안에 펼쳐진다(#4).
    private var keysCard: some View {
        let expanded = previewKeysExpanded ?? keysExpanded
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                keysExpanded.toggle()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(CheckTheme.secondaryText)
                    Text(TetrisDuelText.keysTitle)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                    Spacer(minLength: 4)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CheckTheme.secondaryText)
                }
                .frame(height: TetrisDuelWindowLayout.keysFoldRowHeight - 2 * 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .checkTooltip(TetrisDuelText.keysFoldHelp)
            .accessibilityLabel(TetrisDuelText.keysTitle)
            if expanded {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(TetrisDuelText.keys, id: \.key) { line in
                        HStack(spacing: 8) {
                            Text(line.key)
                                .font(.caption2.weight(.bold))
                                .monospacedDigit()
                                .padding(.horizontal, 6)
                                .frame(minWidth: 58, minHeight: 18)
                                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.08)))
                                .overlay(RoundedRectangle(cornerRadius: 5).stroke(CheckTheme.border, lineWidth: 1))
                            Text(line.action)
                                .font(.caption2)
                                .foregroundStyle(CheckTheme.secondaryText)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tetrisDuelCard(padding: 12)
    }

    @ViewBuilder
    private var actionRow: some View {
        if showsConfirm {
            HStack(spacing: 8) {
                TetrisDuelActionButton(title: TetrisDuelText.confirmResign, tint: CheckTheme.danger,
                                       height: TetrisDuelWindowLayout.actionRowHeight, fullWidth: true,
                                       isEnabled: !store.isBusy) {
                    confirmResign = false
                    Task { await store.resign() }
                }
                .checkTooltip(TetrisDuelText.resignWarning)
                TetrisDuelActionButton(title: TetrisDuelText.keepPlaying, tint: CheckTheme.offWork, style: .outline,
                                       height: TetrisDuelWindowLayout.actionRowHeight, fullWidth: true) {
                    confirmResign = false
                }
            }
        } else {
            TetrisDuelActionButton(title: TetrisDuelText.resign, icon: "flag.fill", tint: CheckTheme.danger,
                                   style: .outline, height: TetrisDuelWindowLayout.actionRowHeight, fullWidth: true) {
                confirmResign = true
            }
        }
    }
}

/// 판 위 결과 카드 하나(셋째 판 duel-result #5 · #7~#10) — 제목 · 까닭 · +루비 알약과 그 아래 단추 자리.
/// 단추 자리는 넷 중 하나다: [다시 신청][로비로] → 보낸 뒤 '다시 신청 보냄 · 31초 [취소]' → 상대가 보낸 다시 하기
/// '민수님이 다시 하자고 해요 · 48초' + [수락][거절] → 받지 않았으면 '상대가 받지 않았어요 · [로비로]'.
/// [다시 신청]은 결과에 머문다(대기창으로 넘어가며 창이 줄었다 커지던 일이 없다) — 같은 상대 · 같은 판돈으로 보통 신청을 보낸다.
struct TetrisDuelResultCard: View {
    let store: TetrisDuelStore
    let match: TetrisDuelMatchState
    /// 이 결과 화면에서 [다시 신청]을 눌렀는가(창 루트가 들고 있다 — 판이 바뀌면 내린다).
    @Binding var rematchAsked: Bool

    /// 단추 자리 넷.
    enum Slot: Equatable {
        case choose
        case sent(TetrisDuelInvite)
        case received(TetrisDuelInvite)
        case notTaken(String)
    }

    static func tint(_ outcome: TetrisDuelOutcome?) -> Color {
        switch outcome {
        case .won?: return CheckTheme.working
        case .lost?: return CheckTheme.danger
        default: return CheckTheme.offWork
        }
    }

    static func icon(_ outcome: TetrisDuelOutcome?) -> String {
        switch outcome {
        case .won?: return "trophy.fill"
        case .lost?: return "xmark.circle.fill"
        default: return "equal.circle.fill"
        }
    }

    /// 제목 — 상대가 안 들어온 판은 '무효예요'(비긴 판처럼 읽히지 않게, #7).
    static func title(_ match: TetrisDuelMatchState) -> String {
        match.endReason == .noShow ? TetrisDuelText.voidTitle : TetrisDuelText.outcomeTitle(match.outcome)
    }

    /// 까닭 한 줄 — 무효 판은 '판돈을 돌려받았어요'만('대결이 시작되지 않아'는 제목이 말한다).
    static func reason(_ match: TetrisDuelMatchState) -> String {
        if match.endReason == .noShow { return DuelGroupText.refundLine(stake: match.stake) }
        return TetrisDuelNoticeText.endReason(match.endReason, outcome: match.outcome, stake: match.stake)
    }

    /// 루비 증감 — 스토어가 낸 값(승 `DuelFee.winnerNet` · 패 −판돈 · 무 0). 없으면 같은 식으로 다시 낸다.
    static func delta(_ match: TetrisDuelMatchState) -> Int {
        if let rubyDelta = match.rubyDelta { return rubyDelta }
        switch match.outcome {
        case .won?: return DuelFee.winnerNet(stake: match.stake)
        case .lost?: return -match.stake
        default: return 0
        }
    }

    /// '+4 루비' 알약. 루비가 오가지 않은 판(무효 · 무승부 · 판돈 없는 판)은 없다 — '0 루비'는 까닭 줄과 같은 말이다(#7).
    static func rubyPill(_ match: TetrisDuelMatchState) -> String? {
        let delta = delta(match)
        guard match.stake > 0, delta != 0 else { return nil }
        return TetrisDuelText.rubyDelta(delta) + " 루비"
    }

    /// 받지 않았을 때 한 마디. 거절 · 시간 초과는 '상대가 받지 않았어요', 신청이 막힌 까닭(루비 부족 · 다른 대결 중 …)은 그 글 그대로.
    static func notTakenLine(_ notice: String?) -> String {
        let plain: Set<String> = [TetrisDuelNoticeText.inviteDeclined, TetrisDuelNoticeText.inviteTimedOut,
                                  TetrisDuelNoticeText.challenge(.ok)]
        guard let notice, !notice.isEmpty, !plain.contains(notice) else { return TetrisDuelText.rematchNotTaken }
        return notice
    }

    static func slot(store: TetrisDuelStore, match: TetrisDuelMatchState, rematchAsked: Bool) -> Slot {
        let opponentID = match.opponent.id.lowercased()
        if let invite = store.visibleIncomingInvites.first(where: { $0.peer.id.lowercased() == opponentID }) {
            return .received(invite)
        }
        if let sent = store.outgoing, sent.peer.id.lowercased() == opponentID { return .sent(sent) }
        if rematchAsked, store.outgoing == nil, !store.isBusy { return .notTaken(notTakenLine(store.notice)) }
        return .choose
    }

    var body: some View {
        let tint = Self.tint(match.outcome)
        VStack(spacing: 6) {
            Image(systemName: Self.icon(match.outcome))
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: MiniGameCardChrome.iconDiameter, height: MiniGameCardChrome.iconDiameter)
                .background(Circle().fill(tint.opacity(0.16)))
                .overlay(Circle().stroke(tint.opacity(0.40), lineWidth: 1))
            Text(Self.title(match))
                .font(.headline)
                .foregroundStyle(CheckTheme.primaryText)
            Text(Self.reason(match))
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .multilineTextAlignment(.center)
            if let pill = Self.rubyPill(match) {
                Text(pill)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(tint.opacity(0.16)))
                    .overlay(Capsule().stroke(tint.opacity(0.35), lineWidth: 1))
                    .padding(.top, 2)
            }
            slotView
                .padding(.top, 8)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, MiniGameCardChrome.verticalPadding)
        .frame(width: MiniGameCardChrome.width)
        .modifier(MiniGameCardChrome(tint: tint))
    }

    private static let buttonHeight: CGFloat = 34

    @ViewBuilder
    private var slotView: some View {
        switch Self.slot(store: store, match: match, rematchAsked: rematchAsked) {
        case .choose:
            HStack(spacing: 8) {
                TetrisDuelActionButton(title: TetrisDuelText.rematch, icon: "arrow.clockwise",
                                       height: Self.buttonHeight, fullWidth: true,
                                       isEnabled: !store.isBusy && !store.playingElsewhere) {
                    rematchAsked = true
                    let stake = TetrisDuelStake(rawValue: match.stake) ?? .free
                    Task { await store.challenge(userID: match.opponent.id, stake: stake) }
                }
                .checkTooltip(TetrisDuelText.rematchHelp)
                lobbyButton
            }
        case .sent(let invite):
            HStack(spacing: 8) {
                TetrisDuelWaitBox {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .bold))
                        .opacity(0.55)
                    Text(TetrisDuelText.rematchSent + " · ")
                    TetrisDuelSecondsLeftText(expiresAt: invite.expiresAt, isLive: store.isWindowVisible,
                                              now: store.clock)
                }
                TetrisDuelActionButton(title: TetrisDuelText.cancel, style: .outline, height: Self.buttonHeight,
                                       fullWidth: true, isEnabled: !store.isBusy) {
                    rematchAsked = false
                    Task { await store.cancelChallenge() }
                }
                .frame(width: 60)
            }
        case .received(let invite):
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(CheckTheme.accent)
                    Text(TetrisDuelText.rematchIncoming(invite.peer.displayName.isEmpty
                                                        ? match.opponent.displayName : invite.peer.displayName))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    DuelInviteCountdownPill(expiresAt: invite.expiresAt, now: store.clock)
                }
                HStack(spacing: 8) {
                    TetrisDuelActionButton(title: TetrisDuelText.accept, height: Self.buttonHeight, fullWidth: true,
                                           isEnabled: !store.isBusy) {
                        Task { await store.respond(inviteID: invite.id, accept: true) }
                    }
                    TetrisDuelActionButton(title: TetrisDuelText.decline, style: .outline, height: Self.buttonHeight,
                                           fullWidth: true, isEnabled: !store.isBusy) {
                        Task { await store.respond(inviteID: invite.id, accept: false) }
                    }
                }
            }
        case .notTaken(let line):
            HStack(spacing: 8) {
                TetrisDuelWaitBox {
                    Text(line)
                }
                lobbyButton
                    .frame(width: 76)
            }
        }
    }

    private var lobbyButton: some View {
        TetrisDuelActionButton(title: TetrisDuelText.backToLobby, icon: "chevron.left", style: .outline,
                               height: Self.buttonHeight, fullWidth: true) {
            store.backToLobby()
        }
    }
}

/// 결과 카드의 기다림 칸(누를 수 없는 회색 테 상자) — '다시 신청 보냄 · 31초' · '상대가 받지 않았어요'.
private struct TetrisDuelWaitBox<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 5) { content }
            .font(.caption.weight(.semibold))
            .foregroundStyle(CheckTheme.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }
}

/// 보낸 다시 신청의 남은 초 — **잎**(창이 안 보이면 멈춘다). '31초' 한 꼴(받은 신청 띠와 같은 글).
private struct TetrisDuelSecondsLeftText: View {
    let expiresAt: Date
    let isLive: Bool
    var now: () -> Date = { Date() }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !isLive)) { _ in
            Text(TopBannerText.countdown(expiresAt.timeIntervalSince(now())))
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(CheckTheme.pending)
        }
    }
}

// MARK: - 관전 (v0.3.65)
//
// 본보기는 **체스 관전**이다(`ChessPanel.swift` 관전 절): 로비 자리에 서고, 읽기 전용이고, [나가기] 하나로 돌아온다.
// 테트리스에서 달라지는 것은 둘이다.
//   · 그리는 것이 **두 사람 판**이다(체스는 한 판이다). a·b 는 **uuid 오름차순**이고 색이 아니다 — 왼쪽이 흑도
//     challenger 도 아니다. 그래서 자리에 "누가 도전자" 라는 말을 적지 않는다.
//   · ★ **승자는 서버가 말해 줄 때만 말한다.** 전선의 `match.winner`(이긴 사람 uuid)가 `TetrisSpectateState.aWon`·
//     `.bWon` 으로 와 있고, 화면은 그 uuid 가 **어느 자리의 사람인지만** 본다. `result`("challenger_win"…)로
//     역산하지 마라 — 관전 봉투에는 challenger 표시가 없어 둘일 때 맞는 식이 셋째 경우에 거짓말한다.
//     둘 다 거짓인 정상 상태가 있다(무승부 · 진행 중 · 승자 칸을 모르는 옛 서버) — 그때는 "대결이 끝났어요"
//     (무승부만 따로)와 **3인칭 사유**까지다. 시간이 다 돼 보여도 결과를 지어내지 마라(체스 0.3.41 이 데인 자리).
//   · ★ 승자 문장도 **3인칭**이다("밥 승리"). 관전자에게 "이겼어요/졌어요" 는 누구 얘긴지 뜻이 없다(오목이 데인 자리).
// 판 그림은 **기존 `TetrisBoardPainter.drawMiniBoard`** 한 벌을 그대로 쓴다(새로 그리지 않는다 — 두 벌을 두면
// 방해 줄 회색이 언젠가 한쪽에서만 바뀐다). 입력은 0건이다: 이 절의 판·카드에는 Button·제스처·탭이 하나도 없다.

/// 관전 상태 상자가 그리는 **두 줄**(순수 값). 뷰에서 떼어 두어야 테스트가 "관전자가 읽는 글자" 를 되묻는다 —
/// 체스 `ChessWatchStatusText` 와 같은 규약이다.
///
/// ★ `headline` 은 `result` 가 'challenger_win' 이든 'opponent_win' 이든 **같은 글자**다. 그것이 계약이다 —
///   다르게 만드는 순간 관전 화면이 모르는 것을 아는 척하게 된다. 승자를 말하는 유일한 근거는
///   `winnerUserID`(= 서버의 `match.winner`)가 어느 자리의 사람인지 가린 `aWon`·`bWon` 뿐이다.
enum TetrisWatchStatusText {
    static func headline(_ watch: TetrisSpectateState) -> String {
        if watch.isFinished {
            // 서버가 이긴 사람 uuid 를 실었고 그게 두 자리 중 하나면 **그 사람 이름**을 3인칭으로 말한다.
            if let name = winnerName(watch) { return TetrisDuelText.watchWinner(name) }
            // 모르면(무승부 · 승자 칸이 없는 옛 서버 · 아직 이름을 못 받음) 승자를 말하지 않는다.
            return watch.result == "draw" ? TetrisDuelText.watchDraw : TetrisDuelText.watchEnded
        }
        if !watch.hasServerState { return TetrisDuelText.watchLoading }
        return TetrisDuelText.watching
    }

    /// 이긴 사람의 **이름**. 값이 있는 때는 하나뿐이다 — 서버가 `match.winner` 를 실었고, 그 uuid 가 a·b 두
    /// 자리 중 한 사람이고, 그 사람의 이름이 비어 있지 않을 때. 그 밖에는 nil 이고 화면은 승자를 말하지 않는다.
    ///
    /// ★ `result` 를 보지 않는다. 이 함수가 `result` 를 읽기 시작하면 'challenger_win' 이 **어느 자리**인지
    ///   모르는 채로 한쪽을 지목하게 된다(관전 봉투에 challenger 표시가 없다).
    static func winnerName(_ watch: TetrisSpectateState) -> String? {
        let raw: String?
        if watch.aWon {
            raw = watch.a.user?.displayName
        } else if watch.bWon {
            raw = watch.b.user?.displayName
        } else {
            return nil
        }
        guard let name = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
        return name
    }

    /// 둘째 줄. 끝난 판은 **3인칭 사유**(`TetrisDuelNoticeText.endReason` 은 내 기준 1인칭이라 관전에 쓰면
    /// 관전자가 패자의 문장을 읽는다 — 체스가 2026-10-05 에 고친 그것).
    static func detail(_ watch: TetrisSpectateState, notice: String?) -> String {
        if watch.isFinished { return reason(watch.endReason) }
        if let notice { return notice }
        return TetrisDuelText.watchNoInput
    }

    /// 끝난 사유(3인칭 · **누가 이겼는지 말하지 않는다**). 모르면 빈 문자열.
    static func reason(_ reason: TetrisDuelEndReason?) -> String {
        guard let reason else { return "" }
        switch reason {
        case .topout: return "한쪽이 꼭대기까지 쌓였어요"
        case .resign: return "한 사람이 기권했어요"
        // ★ "연결이 끊겼어요" 로 쓰지 마라 — 그건 **내 기준 패배** 문장과 글자까지 같아서, 관전 사유가
        //   1인칭으로 되돌아가도 아무 그물에 안 걸린다(실측으로 걸린 자리다).
        case .disconnect: return "한쪽 연결이 끊겼어요"
        case .timeCap: return "시간이 다 돼 끝났어요"
        case .noShow: return "대결이 시작되지 않았어요"
        case .abandoned: return "한 사람이 대결을 떠났어요"
        }
    }
}

/// 관전 화면 — 세 열 [a | b | 오른쪽]. 입력은 [나가기] 하나뿐이다(판에는 하나도 없다).
private struct TetrisDuelSpectateView: View {
    let store: TetrisDuelStore
    let watch: TetrisSpectateState

    var body: some View {
        HStack(alignment: .top, spacing: TetrisDuelWindowLayout.columnSpacing) {
            TetrisDuelSpectateSide(side: watch.a, seat: watch.faces.first, isFinished: watch.isFinished,
                                   didWin: watch.aWon)
                .frame(width: TetrisDuelWindowLayout.spectateSideWidth,
                       height: TetrisDuelWindowLayout.bodyHeight, alignment: .top)
                .clipped()
            TetrisDuelSpectateSide(side: watch.b, seat: watch.faces.count > 1 ? watch.faces[1] : nil,
                                   isFinished: watch.isFinished, didWin: watch.bWon)
                .frame(width: TetrisDuelWindowLayout.spectateSideWidth,
                       height: TetrisDuelWindowLayout.bodyHeight, alignment: .top)
                .clipped()
            TetrisDuelSpectateInfo(store: store, watch: watch)
                .frame(width: TetrisDuelWindowLayout.spectateInfoWidth,
                       height: TetrisDuelWindowLayout.bodyHeight, alignment: .top)
                .clipped()
        }
    }
}

/// 한 자리(a 또는 b): **판이 먼저, 이름·숫자가 아래**다(명세 §4 — 관전자의 눈이 먼저 가는 것은 판이다).
/// **탑아웃한 쪽은 흐리게.**
private struct TetrisDuelSpectateSide: View {
    let side: TetrisSpectateSide
    /// 로비 카드에서 빌린 얼굴(첫 응답 전에는 이것만 있다). 서버 행이 오면 `side.user` 가 이긴다.
    let seat: TetrisDuelUser?
    /// 서버가 판을 닫았는가. **승패가 아니라** 캡션 한 줄만 가른다("대결 중" → "대결 끝").
    let isFinished: Bool
    /// 이 자리의 사람이 이겼는가. 부모가 `watch.aWon`/`watch.bWon` 을 그대로 넘긴다 — 서버가 실은
    /// `match.winner`(uuid)가 이 자리의 사람일 때만 참이고, 모르면(무승부·진행 중·옛 서버) **거짓**이다.
    /// ★ 이 값을 `result` 로 만들어 넘기지 마라(관전 봉투에 challenger 표시가 없다).
    let didWin: Bool

    private var user: TetrisDuelUser? { side.user ?? seat }

    /// 이름 아래 캡션. 승패를 말하는 근거는 `didWin` **하나뿐**이다. 탑아웃은 서버가 그 자리에 대해 직접
    /// 말해 준 사실이라 먼저 온다(진 쪽이 흐려진 채 "승리" 라고 적히는 일이 없다).
    private var caption: String {
        if side.toppedOut { return TetrisDuelText.toppedOutTitle }
        if didWin { return TetrisDuelText.watchWinnerCaption }
        return isFinished ? TetrisDuelText.finishedPresence : TetrisDuelText.playingNow
    }

    private var captionTint: Color {
        if side.toppedOut { return CheckTheme.danger }
        return didWin ? CheckTheme.working : CheckTheme.secondaryText
    }

    var body: some View {
        VStack(spacing: TetrisDuelWindowLayout.playerCardSpacing) {
            boardCard
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            nameCard
                .frame(height: TetrisDuelWindowLayout.playerCardHeight)
        }
        // 탑아웃한 쪽은 흐리게 — "이쪽은 이미 끝났다" 를 색이 아니라 밝기로 말한다(색은 방해 줄·조각이 이미 쓴다).
        .opacity(side.toppedOut ? 0.55 : 1)
    }

    private var nameCard: some View {
        HStack(spacing: 8) {
            // 대국 중 · 관전 중 판 옆 얼굴은 모두 **초상**이다(내 카드 · 상대 열 · 관전 카드 — 12-06 결재 #d_ZyQZSTg31DEm,
            // 체스 `ChessWatchPlayerCard` · 오목 `GomokuSpectateFaceCard` 와 같다). 사진 아바타(`CheckAvatarView`)는 로비 줄의 것이다.
            CharacterPortrait(characterID: user?.characterID ?? ChessPlayerFace.fallbackCharacterID)
                .frame(width: 34, height: 34)
                .stageFaceSpoken(.player)
            VStack(alignment: .leading, spacing: 1) {
                Text(user?.displayName ?? "—")
                    .font(.callout.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(caption)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(captionTint)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CheckTheme.panel.opacity(0.9)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }

    private var boardCard: some View {
        VStack(spacing: TetrisDuelWindowLayout.spectateBoardGap) {
            board
            VStack(spacing: TetrisDuelWindowLayout.spectateStatSpacing) {
                statRow(TetrisDuelText.linesTitle, side.lines, tint: CheckTheme.primaryText)
                statRow(TetrisDuelText.attackTitle, side.attackSent, tint: CheckTheme.working)
                statRow(TetrisDuelText.incomingLinesTitle, side.pending,
                        tint: side.pending > 0 ? TetrisDuelPalette.meterColor : CheckTheme.secondaryText)
            }
            .frame(height: TetrisDuelWindowLayout.spectateStatsHeight)
        }
        .padding(TetrisDuelWindowLayout.spectateCardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .tetrisDuelCard(padding: 0)
    }

    /// 판 한 장. 보고가 아직 없거나 글자가 망가진 자리는 `cells` 가 nil 이고 — **그래도 화면은 선다**(빈 우물 + 안내 한 줄).
    @ViewBuilder
    private var board: some View {
        let size = TetrisDuelWindowLayout.spectateBoardSize
        Canvas(rendersAsynchronously: false) { canvas, canvasSize in
            TetrisBoardPainter.drawMiniBoard(side.cells ?? [], into: &canvas, size: canvasSize,
                                             cell: TetrisDuelWindowLayout.spectateBoardCell)
        }
        .frame(width: size.width, height: size.height)
        .overlay {
            if side.cells == nil {
                Text(TetrisDuelText.watchBoardMissing)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(CheckTheme.secondaryText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.65)))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(user?.displayName ?? "—") 판")
    }

    private func statRow(_ title: String, _ value: Int, tint: Color) -> some View {
        HStack {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(CheckTheme.secondaryText)
            Spacer(minLength: 4)
            Text(String(value))
                .font(.callout.weight(.heavy))
                .monospacedDigit()
                .foregroundStyle(tint)
        }
        .frame(height: TetrisDuelWindowLayout.spectateStatRowHeight)
    }
}

/// 관전 오른쪽 열 — 판돈 칩(관전자 수와 **같은 줄**) · 상태 상자 · [나가기].
private struct TetrisDuelSpectateInfo: View {
    let store: TetrisDuelStore
    let watch: TetrisSpectateState

    var body: some View {
        VStack(alignment: .leading, spacing: TetrisDuelWindowLayout.spectateInfoSpacing) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    if DuelGroupText.showsRuby(stake: watch.stake) {  // 판돈 없는 판(0)은 루비 그림 · 머리말 없이 이름만(그룹 개편 DU-04)
                        Text(TetrisDuelText.stakeTitle).foregroundStyle(CheckTheme.secondaryText)
                        RubyIcon(size: 15)
                    }
                    // ★ 관전 칩은 판돈 **숫자만** 말한다 — "이기면 +n" 은 대국자의 문장이다(관전자는 이겨도 얻는 것이 없다).
                    Text(watch.stake.map { $0 <= 0 ? DuelGroupText.stakeFree : String($0) } ?? "—").monospacedDigit().lineLimit(1)
                }
                .font(.callout.weight(.semibold))
                .padding(.horizontal, 12)
                .frame(height: TetrisDuelWindowLayout.matchTopBarHeight)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.05)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
                Spacer(minLength: 4)
            }
            // 나 말고 몇 명이 같이 보고 있는가. **여기만 글자 문구**("N명이 보고 있어요")다 — 이 열은 자리가 넉넉하고
            // 로비 줄처럼 숫자만 두면 옆에 견줄 것이 없어 무엇의 N 인지 안 읽힌다. 0 이면 아무것도 안 그린다
            // (서버가 수를 모르는 접힌 길도 0 으로 온다 — 없는 숫자를 지어내지 않는다).
            WatcherCountChip(count: store.spectatorCount, height: 24, showsCaption: true)
            statusBox
            Spacer(minLength: 0)
            TetrisDuelActionButton(title: TetrisDuelText.leaveWatch, icon: "xmark", tint: CheckTheme.offWork,
                                   style: .outline, height: TetrisDuelWindowLayout.spectateLeaveHeight,
                                   fullWidth: true) {
                store.leaveWatch()
            }
            .frame(height: TetrisDuelWindowLayout.spectateLeaveHeight)
            .checkTooltip(TetrisDuelText.leaveWatchHelp)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var statusBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(TetrisWatchStatusText.headline(watch))
                .font(.headline)
                .foregroundStyle(watch.isFinished ? CheckTheme.offWork : CheckTheme.working)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Text(TetrisWatchStatusText.detail(watch, notice: store.notice))
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: TetrisDuelWindowLayout.spectateStatusMinHeight, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }
}

// MARK: - 대기창 시트(0.4.7)

/// 판돈 시트 — [신청]을 누르면 머리 아래로 '<이름>님에게 신청'(인계 §5-1 · 옛 가운데 판돈 창을 이것으로).
/// 고르기 = 서버 판돈 그대로(0 이 있을 때만 맨 앞에 '판돈 없이') · **처음엔 아무것도 안 골라져 있고** 골라야 확인 단추가 켜진다 ·
/// 루비가 모자란 칸은 흐리고 못 누른다(잔액을 모르면 막지 않는다 — 서버가 `insufficient` 로 말한다). 글은 옛 판돈 창 그대로.
struct TetrisDuelStakeSheet: View {
    let store: TetrisDuelStore
    let target: TetrisDuelUser
    /// 스냅숏 전용: 처음 고른 판돈. 앱은 nil.
    let initialSelection: TetrisDuelStake?
    var scrolls = true
    let onClose: () -> Void

    @State private var selection: Int?

    private var chosen: Int? { selection ?? initialSelection?.rawValue }

    var body: some View {
        // 서버 판돈 그대로(`offeredStakes` = `DuelStakeSheetText.options` 와 같은 거르기) · 잔액을 모르면 막지 않는다.
        let balance = store.rubyBalance
        let options = store.offeredStakes.map { stake in
            DuelStakeOption(stake: stake.rawValue, isAffordable: stake.rawValue <= 0 || (balance ?? Int.max) >= stake.rawValue)
        }
        let shortfall = chosen.flatMap { stake in
            options.first { $0.stake == stake }.map(\.isAffordable) == false ? TetrisDuelText.stakeShortfall : nil
        }
        DuelStakeSheet(
            title: DuelLobbyText.challengeTitle(target.displayName),
            options: options,
            selection: Binding(get: { chosen }, set: { selection = $0 }),
            confirmTitle: { $0.map(TetrisDuelText.challengeWithStake) ?? TetrisDuelText.challenge },
            isConfirmEnabled: !store.isBusy,
            warning: shortfall,
            scrolls: scrolls,
            onCancel: onClose,
            onConfirm: { stake in
                guard let value = TetrisDuelStake(rawValue: stake) else { return }
                onClose()
                Task { await store.challenge(userID: target.id, stake: value) }
            }
        )
    }
}

/// 규칙 시트 — 대기창 머리 책 단추(인계 §5-2). 로비에서 뺀 부제 · 상대 고르기 안내와 옛 규칙 덮개의 다섯 줄을 그대로 모은다.
struct TetrisDuelRulesSheet: View {
    var scrolls = true
    let onClose: () -> Void

    var body: some View {
        DuelRulesSheet(title: TetrisDuelText.rulesTitle, maxBodyHeight: 420, scrolls: scrolls, content: {
            DuelRulesParagraph(text: TetrisDuelText.subtitle)
            DuelRulesParagraph(text: TetrisDuelText.lobbyCaption)
            ForEach(TetrisDuelText.rules, id: \.title) { line in
                DuelRulesHeading(text: line.title)
                DuelRulesParagraph(text: line.detail)
            }
        }, onClose: onClose)
    }
}

// MARK: - 판 화면 덮개

/// 규칙 보기(판 화면 머리 [규칙]) — 사용자 어휘로 다섯 줄. 대기창은 같은 글을 `TetrisDuelRulesSheet` 로 본다.
private struct TetrisDuelRulesOverlay: View {
    let onClose: () -> Void

    var body: some View {
        TetrisDuelOverlayScrim {
            VStack(alignment: .leading, spacing: 10) {
                Text(TetrisDuelText.rulesTitle).font(.headline)
                // 셋째 판(duel-result #1) — 판 머리에서 뺀 설명 줄(대기창 규칙 시트 첫 줄과 같은 글).
                Text(TetrisDuelText.subtitle)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                ForEach(TetrisDuelText.rules, id: \.title) { line in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.title).font(.caption.weight(.bold)).foregroundStyle(CheckTheme.accent)
                        Text(line.detail)
                            .font(.caption)
                            .foregroundStyle(CheckTheme.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                TetrisDuelActionButton(title: TetrisDuelText.close, style: .outline, height: 32, fullWidth: true,
                                       action: onClose)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(20)
            .frame(width: 520, alignment: .leading)
            .tetrisDuelCard(padding: 0)
        }
    }
}

private struct TetrisDuelOverlayScrim<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            CheckTheme.panelElevated.opacity(0.93)
            content
        }
        .frame(width: TetrisDuelWindowLayout.contentSize.width, height: TetrisDuelWindowLayout.contentSize.height)
    }
}

// MARK: - 공용 조각

/// 신청 만료까지 남은 초 — **잎 뷰**. 창이 안 보이면 멈춘다. '지금' 은 스토어 벽시계(테스트가 갈아 끼운다).
struct TetrisDuelCountdownText: View {
    let expiresAt: Date
    let isLive: Bool
    var now: () -> Date = { Date() }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !isLive)) { _ in
            Text(TetrisDuelText.clock(expiresAt.timeIntervalSince(now())))
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(CheckTheme.pending)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Capsule().fill(CheckTheme.pending.opacity(0.14)))
        }
    }
}

/// 팝오버 배너의 남은 초 — **잎**(팝오버가 닫혀 창이 비활성이면 멈춘다 — 체스 배너와 같은 규약).
struct TetrisDuelInviteBannerCountdown: View {
    let invite: TetrisDuelInvite
    @Environment(\.controlActiveState) private var controlActiveState

    var body: some View {
        DuelInviteCountdownPill(expiresAt: invite.expiresAt)  // 셋째 판 decl-03 #2 — '48초' 한 꼴(열두 띠 공용 알약)
    }
}

/// 팝오버의 **받은 테트리스 신청 배너**(v0.3.60). 체스 배너(`ChessInviteBanner`)와 모양·높이가 같다.
///
/// ★ 이 배너가 없으면 신청을 받은 사람이 팝오버에서 볼 곳이 없다 — 창을 여는 길은 미니게임 머리글 하나뿐이고
///   테트리스 폴링은 창이 보일 때만 돈다.
struct TetrisDuelInviteBanner: View {
    let invite: TetrisDuelInvite
    let onAccept: () -> Void
    let onDecline: () -> Void
    var onOpen: (() -> Void)? = nil

    /// 셋째 판(top-banners #2) — 다른 받은 신청 수. 0 보다 크면 둘째 줄 끝에 '외 N건'.
    var moreCount: Int = 0

    /// 셋째 판 — 열두 게임 한 부품(`DuelInviteBannerCard` · decl-03): 둘째 줄은 판돈만, 남은 시간 '48초', 셋째 단추 [보기].
    var body: some View {
        DuelInviteBannerCard(
            icon: TetrisDuelEntryIcon.resolved,
            title: TetrisDuelText.inviteBannerTitle(name: invite.peer.displayName),
            stake: invite.stake,
            moreCount: moreCount,
            acceptTitle: TetrisDuelText.accept,
            declineTitle: TetrisDuelText.decline,
            acceptHelp: TetrisDuelText.acceptHelp,
            openHelp: TetrisDuelText.viewInviteHelp,
            onAccept: onAccept,
            onDecline: onDecline,
            onOpen: onOpen
        ) {
            TetrisDuelInviteBannerCountdown(invite: invite)
        }
    }
}

/// 둥근 사각 버튼(채움/외곽선) — 체스 창과 같은 모양. Menu·Picker 대신 쓴다.
struct TetrisDuelActionButton: View {
    enum Style { case filled, outline }

    let title: String
    var icon: String? = nil
    var tint: Color = CheckTheme.accent
    var style: Style = .filled
    var height: CGFloat = 30
    var fullWidth: Bool = false
    var isEnabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: max(10, height * 0.34), weight: .bold))
                }
                Text(title)
                    .font(height >= 38 ? .callout.weight(.bold) : .caption.weight(.bold))
                    .lineLimit(1)
            }
            .foregroundStyle(style == .filled ? Color.white : tint)
            .padding(.horizontal, 14)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: height * 0.3, style: .continuous)
                    .fill(style == .filled ? tint : tint.opacity(0.14))
            )
            .overlay(
                RoundedRectangle(cornerRadius: height * 0.3, style: .continuous)
                    .stroke(tint.opacity(style == .filled ? 0 : 0.45), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
    }
}

extension View {
    /// 테트리스 창 카드 크롬(체스 창 카드와 같은 모양).
    func tetrisDuelCard(padding: CGFloat = TetrisDuelWindowLayout.cardPadding) -> some View {
        self
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(CheckTheme.panel.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }
}
