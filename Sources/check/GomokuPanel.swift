import AppKit
import SwiftUI
import CheckCore

// MARK: - 1:1 오목 창 화면 (v0.3.27)
//
// `CheckGomokuWindowController` 가 담는 화면이다: 로비(상대 고르기·판돈·신청) → 대국(15×15 판) → 결과, 그리고
// 어느 화면에서든 [규칙] 로 여는 렌주 설명 오버레이. 상태·동작은 전부 `GomokuStore`(§6.3 선언)에 있고 여기는 그리기만 한다.
//
// 화면은 전부 **두 열**이다(v0.3.30). 대국은 [판 | 오른쪽 열]이고 오른쪽 열이 위에서부터 상대 카드 · 내 카드 ·
// 판돈과 상태줄 · **채팅 카드** · [기권]이다 — 옛 세 번째 채팅 열을 카드와 [기권] 사이 빈 공간으로 옮겼고,
// 보낸 말은 그 사람 카드 안 말풍선으로도 5초 뜬다. 결과는 [판 | 결과 카드 · 채팅 카드](끝난 뒤 인사 유예 120초).
// 로비는 맥 0.4.7 부터 1:1 대기창 공용 틀(`DuelLobbyFrame` — 820×600 · 머리 52 · 두 칸)이다(대표 결재 #d_OXH1glyynva3
// "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로" · 인계 `HANDOFF-0407-lobby.md`). 왼쪽 칸 = 나(그림 띠 · 받은 신청 ·
// 보낸 신청 · 연습 = AI 카드), 오른쪽 칸 = 상대(기다리는 방 · 상대 고르기 · 지금 대결 중 · 오목 순위). 판돈은 [도전] 뒤 머리 아래
// 시트(`GomokuStakeSheet`), 규칙은 머리 책 단추 → 시트(`GomokuRulesSheet`), 안내는 창 아래 알림 알약 하나다.
// 판(대국 · 결과 · 관전)이 서면 창이 판 크기(1240×700)로 바뀌고 판 화면은 0.4.6 그대로다(`.duelWindowStage`).
// 관전(0.3.41)은 `store.spectating` 이 있으면 **판 단계**에 서는 [판 | 오른쪽 열]이다(`phase` 는 `.lobby` 그대로). 판은
// 입력이 없고(탭·호버·미리보기 돌·금수 X 없음), 오른쪽 열은 흑·백 카드 · 판돈과 상태 상자 · **받은 신청 카드와 보낸 신청
// [취소]와 안내줄(C12 — 관전 중에도 신청을 거둘 수 있어야 한다)** · 관전 안내 카드 · [나가기]다. 채팅 카드는 없다.
//
// 이 파일이 지키는 약속:
//   · **Picker/Menu/TextField 를 쓰지 않는다.** ImageRenderer 가 노란 상자(255,204,0)로 그려 렌더 검증이 그 자리에서
//     눈이 먼다. 판돈 선택·수락·기권·판은 전부 Button + Shape/Canvas 다.
//     ★ 채팅 입력칸만은 **`CheckTextEditor`** 다(메시지 작성기가 정본). AppKit 을 감싼 뷰라 스냅샷에서는
//     `rendersPlainText` 대체 경로로 글자만 그린다 — 그 갈래가 없으면 입력칸 자리가 노란 상자가 된다.
//     전송 세 갈래(버튼·↩·⌘↩)는 전부 `CheckEditorSend.commitThenSend` 를 지난다(IME 마지막 음절 유실 방지).
//   · **초 단위 값(남은 시간·신청 만료)은 잎 뷰 TimelineView 안에서만 읽는다**(`GomokuTurnClock` · `GomokuCountdownText` ·
//     0.3.51 판 테두리 경고 `GomokuBoardTimeWarning`). 창 루트가 시계를 읽으면 5Hz 로 창 전체가 다시 그려진다.
//     잎은 창이 안 보이면 멈춘다(`isWindowVisible`).
//   · 툴팁은 `.checkTooltip`, 창 루트에 `.checkTooltipLayer()` 하나. 정보는 툴팁에만 두지 않는다 —
//     금수 이유는 오른쪽 상태줄에도 글자로 뜬다(툴팁은 픽셀을 안 만들어 렌더 검증이 못 본다).
//   · 문구는 사용자 어휘만(`GomokuText`).

// MARK: - 나(플레이어 얼굴)

/// 카드에 그릴 사람 한 명의 얼굴. 스토어(§6.3)는 **상대만** 들고 있어서 나는 앱 배선이 `WorkTimerStore` 에서 읽어 넘긴다.
struct GomokuPlayerFace: Equatable {
    let name: String
    let avatarURL: URL?
    let characterID: String
    /// 소속 센터의 **화면 글자**("서울"/"부산"). 얼굴 모서리 배지로 그린다. nil 이면 배지가 없다.
    /// **기본값이 있는 채로 맨 끝** — 이 타입을 멤버와이즈로 만드는 테스트가 그대로 컴파일돼야 한다.
    var center: String? = nil

    /// 캐릭터를 모를 때 쓰는 기본 캐릭터(앱의 첫 캐릭터).
    static let fallbackCharacterID = "aing"
    static let fallback = GomokuPlayerFace(name: "나", avatarURL: nil, characterID: fallbackCharacterID)

    /// 로그인한 나. 이름·아바타는 스토어의 내 칸(`myPersonCard` — 팀 명단의 내 줄 → 그룹 현황의 내 줄 → 로그인 별명),
    /// 캐릭터는 이 맥에서 고른 캐릭터(`characterDefaults`, 앱에선 `.standard`)에서 읽는다. 명단만 보면 그룹 없는 개인은
    /// 명단이 없어(GR-02) '나' · 사진 없음으로 떨어진다.
    @MainActor
    static func me(from store: WorkTimerStore) -> GomokuPlayerFace {
        let card = store.myPersonCard
        let character = CheckCharacter3DScene.selectedCharacter(defaults: store.characterDefaults).id
        // 내 센터는 오목 응답에 없다(로비 목록엔 내가 없고, 상태의 opponent 는 상대다) — 앱이 이미 아는 값을 쓴다.
        // `myCenter` 는 서버 어휘라 여기서 한 번 `CenterLabel` 을 지난다. 아직 못 받았으면 nil = 배지 없음.
        return GomokuPlayerFace(name: card?.displayName ?? "나", avatarURL: card?.avatarUrl.flatMap(URL.init(string:)),
                                characterID: character, center: CenterLabel.display(store.myCenter))
    }

    static func of(_ user: GomokuUser) -> GomokuPlayerFace {
        GomokuPlayerFace(
            name: user.displayName,
            avatarURL: user.avatarURL.flatMap(URL.init(string:)),
            characterID: user.characterID ?? fallbackCharacterID,
            // 이미 화면 글자다(스토어 경계에서 한 번 변환했다) — 여기서 또 바꾸지 마라.
            center: user.center
        )
    }
}

// MARK: - 문구

/// 오목 화면의 사용자 문구(순수 — 값으로 검증한다). 진단 어휘를 쓰지 않는다.
enum GomokuText {
    static let title = "1:1 오목"
    static let subtitle = "렌주룰 · 흑 선공 · 한 수 30초"
    static let rulesButton = "규칙"
    static let rulesTitle = "렌주 규칙"
    static let close = "닫기"

    /// 한 수 제한(초). 서버 `gomoku_turn_seconds()` 와 **짝인 상수**다 — 링이 몇 초에서 가득 차는지만 정한다
    /// (남은 시간 자체는 서버 마감에서 온다).
    static let turnSeconds: Double = 30

    /// v0.3.30 — 서버가 신청·수락의 근무 조건을 지웠다. 옛 문구("둘 다 근무 중일 때 신청하고 받을 수 있어요")를 남기면
    /// 근무 안 하는 사람의 [도전]이 켜져 있는데 안내는 못 한다고 말하는, 화면끼리 싸우는 줄이 된다.
    /// 0.4.7 — 상대 칸 머리 오른쪽 자리는 'N명'이 되어 이 글은 규칙 시트(머리 책)로 옮겼다(인계 §5-2).
    static let lobbyCaption = "근무 중이 아니어도 신청하고 받을 수 있어요"
    static let emptyUsers = "지금 대결할 수 있는 사람이 없어요"
    /// 상대 목록을 아직 한 번도 받지 못했다(첫 조회가 도는 중).
    static let loadingUsers = "상대 목록을 불러오고 있어요"
    /// 상대 목록 조회가 실패했다 — 빈 목록을 "상대가 없다"로 보이지 않는다.
    static let usersLoadFailed = GomokuNoticeText.checkConnection
    static let reloadUsers = "다시 불러오기"
    static let challenge = DuelLobbyText.challenge
    /// 판 단계 판돈 칩 머리말(대국 · 관전).
    static let stakeTitle = "판돈"
    /// 판돈 문구는 **순수익** 기준이다(수락 때 건 판돈을 빼고 이기면 판돈만큼 더 받는다) — 결과 카드의 +N 과 같은 눈금.
    /// v0.3.64: 판돈 수수료를 없앴다(사용자 결정 2026-10-22 "멀티 미니게임 수수료 다시 제거해줘") — 이긴 사람은 2×판돈을 받는다.
    /// 숫자는 바로 위 "이기면 +N" 이 순이익으로 말한다: 3/5/10 → +3/+5/+10.
    static let stakeCaption = "수락하는 순간 두 사람 모두 걸고, 이기면 판돈만큼 더 받아요"
    /// 판돈 시트에서 '판돈 없이'를 골랐을 때의 도움 줄 — '걸고 · 더 받아요'가 틀린 말이 된다(그룹 개편 DU-04).
    static let stakeFreeCaption = DuelGroupText.stakeFreeMatch + " · 루비가 오가지 않아요"
    /// 판돈을 고른 뒤 요약 줄(v0.3.30) — 무엇을 걸었는지와 이기면 얼마인지를 대국 화면 판돈 줄과 **같은 말**로.
    static func stakePromptChosen(_ stake: Int) -> String { stake <= 0 ? DuelGroupText.stakeFree : "판돈 \(stakeLine(stake))" }
    /// 판돈을 고르면 확인 단추가 되는 글(v0.3.30). 누르기 전에 무엇을 거는지 한 번 더 읽히게 숫자를 싣는다.
    static func challengeWithStake(_ stake: Int) -> String { DuelLobbyText.challengeWithStake(stake) }
    /// 루비가 모자라 못 고르는 판돈의 이유 한 줄. 정본은 `WorkTimerStore.shortfallNotice(need:have:)` 의
    /// 모르는 경우 문구와 **같은 말**이다(같은 사실이 화면마다 다른 말을 하면 그게 곧 다음 조사거리다).
    static let stakeShortfall = "루비가 모자라요"
    static let incomingTitle = "받은 신청"
    /// 보낸 신청 줄 둘째 줄 가운데(0.4.7 인계 §4 ③ '💎10 · 답을 기다려요 · 31초').
    static let outgoingWaiting = "답을 기다려요"
    static let accept = "수락"
    static let decline = "거절"
    static let cancel = "취소"

    static let myTurn = "내 차례예요"
    static let opponentTurn = "상대 차례예요"
    static let blackPassed = "흑이 둘 곳이 없어 차례가 백으로 넘어갔어요"
    static let resign = "기권"
    static let resignConfirm = "기권하면 건 루비를 잃어요"
    static let resignNow = "기권하기"
    static let keepPlaying = "계속 두기"

    static let backToLobby = "로비로"
    static let rematch = "같은 판돈으로 다시 신청"

    static func record(_ record: GomokuRecord?) -> String {
        guard let record else { return "전적 —" }
        return Self.record(wins: record.wins, losses: record.losses, draws: record.draws)
    }

    /// 전적 한 줄의 정본 꼴 — 머리글 캡슐·순위 행이 같은 글자를 쓴다(순위 응답의 `me`·행은 `GomokuRecord` 가 아니라 숫자 셋이다).
    static func record(wins: Int, losses: Int, draws: Int) -> String { "\(wins)승 \(losses)패 \(draws)무" }

    /// 대기창 그림 띠 왼쪽 아래 '내 전적' 딱지(0.4.6 머리글 전적 캡슐 글 그대로) — **한 출처**(C16). 순위 응답의 `me` 가 로비 전적과
    /// 같을 때만(`myRankConsistentWithRecord`) 전적·순위·승점을 전부 그 값으로 그린다. 순위가 아직·실패·어긋나면 종전대로 로비
    /// 전적만 — 두 출처를 섞으면 "8승 3패 · 승점 +4" 같은 자기모순 문장이 뜬다. 0판(순위 밖)이면 전적만.
    @MainActor
    static func recordLine(_ store: GomokuStore) -> String {
        guard let mine = store.myRankConsistentWithRecord else { return record(store.record) }
        let line = record(wins: mine.wins, losses: mine.losses, draws: mine.draws)
        guard let rank = mine.rank else { return line }
        return "\(line) · \(myRank(rank: rank, points: mine.points))"
    }

    /// 대기창 그림 띠 '내 전적' 딱지 — 전적 · 순위만('3승 4패 0무 · 9위'). 0.4.6 #d_aDb0JFlIefFq: 승점은 순위 칸이 말한다(열 게임 같은 꼴).
    /// 출처 규칙은 `recordLine` 과 같다(순위 응답이 로비 전적과 같을 때만 순위). 머리글 캡슐은 `recordLine` 그대로다.
    @MainActor
    static func bandLine(_ store: GomokuStore) -> String {
        guard let mine = store.myRankConsistentWithRecord else { return record(store.record) }
        let line = record(wins: mine.wins, losses: mine.losses, draws: mine.draws)
        guard let rank = mine.rank else { return line }
        return "\(line) · \(rank)위"
    }

    /// [도전] 툴팁. 판돈은 **이 버튼을 누른 뒤에** 고르므로 여기서 숫자를 말하지 않는다(v0.3.29).
    static let challengeHelp = "판돈을 고르고 신청해요"

    /// 상대 줄 둘째 줄 문구. 우선순위: 대국 중 > 앱 업데이트가 필요해요 > 근무 중/근무 안 함.
    /// 0.4.7 — 같은 상태는 열두 대기창이 같은 글(인계 §9 '업데이트 필요' → '앱 업데이트가 필요해요').
    static func status(for user: GomokuUser) -> String {
        // 〔GGL〕 그룹이 막아 이 게임을 못 하는 사람(로비 `game_blocked`) — 안드로이드 판 14 오목 부제 자리.
        if user.gameBlocked { return GameBlockText.lobbyUserBlocked }
        if user.inMatch { return inMatch }
        if !user.isCapable { return DuelLobbyText.updateRequired }
        return user.isWorking ? "근무 중" : DuelLobbyText.notWorking
    }

    /// 게임하고 있는 사람 — 둘째 줄 글이자 그 줄의 꺼진 단추 글(옛 '대국 중' — 0.4.6 열 게임 같은 글 '대결 중').
    static let inMatch = DuelLobbyText.inMatch

    /// 받은 신청 줄 둘째 줄 — '5 · 이기면 +5 · 48초' / '판돈 없이 · 48초'(인계 §4 ②). 남은 초는 잎(TimelineView)만 읽는다.
    static func incomingLine(stake: Int, remaining seconds: Double) -> String {
        "\(stakeLine(stake)) · \(DuelLobbyText.remaining(seconds: Int(max(0, seconds).rounded(.up))))"
    }

    /// 보낸 신청 줄 둘째 줄 — '10 · 답을 기다려요 · 31초' / '판돈 없이 · 답을 기다려요 · 31초'(인계 §4 ③).
    static func outgoingLine(stake: Int, remaining seconds: Double) -> String {
        "\(DuelGroupText.stakeAmount(stake)) · \(outgoingWaiting) · \(DuelLobbyText.remaining(seconds: Int(max(0, seconds).rounded(.up))))"
    }

    /// 지금 대결 중 줄 둘째 줄 — '10 · 1분 35초째 · 관전 3'(관전자가 없으면 끝 조각 없음 · 인계 §4 ⑦).
    static func liveLine(stake: Int, elapsed seconds: Double, watchers: Int) -> String {
        var parts = [DuelGroupText.stakeAmount(stake), DuelLobbyText.elapsed(seconds: Int(max(0, seconds)))]
        if watchers > 0 { parts.append("\(watch) \(watchers)") }
        return parts.joined(separator: " · ")
    }

    static func reasonLabel(_ reason: GomokuForbiddenReason) -> String {
        switch reason {
        case .doubleThree: return "3-3 금수"
        case .doubleFour: return "4-4 금수"
        case .overline: return "장목 금수"
        case .budget: return "판정할 수 없는 자리"
        }
    }

    /// X 위 툴팁.
    static func forbiddenTooltip(_ reason: GomokuForbiddenReason) -> String {
        reason == .budget ? "판정할 수 없는 자리예요" : "\(reasonLabel(reason)) 자리예요"
    }

    /// 상태줄(호버·클릭).
    static func forbiddenStatus(_ reason: GomokuForbiddenReason) -> String {
        reason == .budget ? "판정할 수 없는 자리예요" : "\(reasonLabel(reason))라 둘 수 없어요"
    }

    /// 대국 화면 판돈 줄. 이기면 **순이익**(판돈 − 수수료, `DuelFee.winnerNet`) — 결과 카드의 루비 변화와 같은 숫자를 말한다.
    /// (v0.3.54~0.3.63 은 수수료를 뗀 +2/+4/+8 이었다. v0.3.64 에 수수료가 0 이 되어 다시 +판돈이다 — 식은 `DuelFee` 한 곳이다.)
    static func stakeLine(_ stake: Int) -> String { DuelGroupText.stakeLine(stake) }  // 0 = "판돈 없이"(그룹 개편 DU-04)

    /// 관전 화면 판돈 줄 — 걸린 루비만 말한다. "이기면 +N" 을 붙이면 주어가 없다: 관전자는 이겨도 한 푼도 얻지 못한다.
    static func watchStakeLine(_ stake: Int) -> String { stake <= 0 ? DuelGroupText.stakeFree : "\(stake)" }

    /// 판돈을 아직 모른다(관전 첫 응답 전).
    static let stakeUnknown = "—"

    /// 보이스오버: 판 전체를 한 요소로 읽는다(돌 수 · 마지막 수 · 누구 차례 · 금수 자리 수).
    static func boardAccessibility(_ match: GomokuMatchState, forbiddenCount: Int) -> String {
        var black = 0
        var white = 0
        for y in 0..<GomokuBoard.size {
            for x in 0..<GomokuBoard.size {
                guard let point = GomokuPoint(x: x, y: y) else { continue }
                switch match.board[point] {
                case .black?: black += 1
                case .white?: white += 1
                case nil: break
                }
            }
        }
        var parts = ["오목판", "흑 \(black)개", "백 \(white)개"]
        parts.append(match.lastMove.map { "마지막 수 \($0.notation)" } ?? "아직 둔 돌이 없어요")
        if match.isFinished {
            parts.append("대국이 끝났어요")
        } else {
            parts.append(match.turn == match.myColor ? myTurn : opponentTurn)
        }
        if forbiddenCount > 0 { parts.append("금수 자리 \(forbiddenCount)곳") }
        return parts.joined(separator: ", ")
    }

    /// 보이스오버: 차례 링.
    static func clockAccessibility(_ seconds: Double) -> String { "남은 시간 \(remaining(seconds))" }

    static func stoneName(_ color: GomokuColor) -> String { color == .black ? "흑 · 먼저 둬요" : "백" }

    static func remaining(_ seconds: Double) -> String { "\(Int(max(0, seconds).rounded(.up)))초" }

    static func outcomeTitle(_ outcome: GomokuOutcome?) -> String {
        switch outcome {
        case .won?: return "이겼어요!"
        case .lost?: return "졌어요"
        case .draw?: return "무승부"
        case nil: return "대국이 끝났어요"
        }
    }

    static func endReason(_ reason: GomokuEndReason?, outcome: GomokuOutcome?) -> String {
        switch (reason, outcome) {
        case (.five?, .won?): return "5목을 완성했어요"
        case (.five?, _): return "상대가 5목을 완성했어요"
        case (.timeout?, .won?): return "상대의 시간이 다 됐어요"
        case (.timeout?, _): return "시간이 다 됐어요"
        case (.resign?, .won?): return "상대가 기권했어요"
        case (.resign?, _): return "기권했어요"
        case (.boardFull?, _): return "판이 가득 찼어요 · 건 루비는 돌려받아요"
        // 자리 비움(v0.3.28 — 자동 착수 3연속). 문구는 `GomokuNoticeText` 에 단일 출처로 있다.
        case (.abandoned?, .won?): return GomokuNoticeText.abandoned(outcome: .won)
        case (.abandoned?, _): return GomokuNoticeText.abandoned(outcome: outcome)
        case (nil, _): return ""
        }
    }

    /// 루비 변화(+10 / −10 / ±0).
    static func rubyDelta(_ delta: Int) -> String {
        if delta > 0 { return "+\(delta)" }
        if delta < 0 { return "−\(-delta)" }
        return "±0"
    }

    static func inviteTitle(name: String) -> String { "\(name)님이 오목 대결을 신청했어요" }
    static func outgoingTitle(name: String) -> String { "\(name)님에게 신청했어요" }
    static func incomingTitle(name: String) -> String { "\(name)님의 신청" }
    static let inviteBannerSubtitle = "수락하면 대결 창이 열려요"
    /// 팝오버 배너 [보기](v0.3.30) — 응답하지 않고 대결 창의 받은 신청 카드로 간다.
    static let viewInvite = "보기"
    static let viewInviteHelp = "대결 창에서 이 신청을 봐요"

    // MARK: 세 번째 열 — 채팅(v0.3.28)

    static let chatTitle = "대화"
    /// 음소거 토글의 글자. 지금 상태가 아니라 **누르면 무슨 일이 생기는지**를 말한다.
    static let chatMute = "끄기"
    static let chatUnmute = "켜기"
    static let chatMuteHelp = "상대 말을 꺼요 · 상대에게도 표시돼요"
    static let chatUnmuteHelp = "상대 말을 다시 받아요"
    static let chatEmpty = "아직 나눈 말이 없어요"
    static let chatPlaceholder = "메시지 입력 · ↩ 전송"
    static let chatSend = "보내기"
    /// placeholder 는 비어 있을 때만 보이므로 **줄바꿈 방법을 말하는 자리는 여기뿐이다**(메시지 칸과 같은 규약).
    static let chatSendHelp = "보내기 (↩) · 줄바꿈은 ⇧↩"

    // MARK: 관전 안내 카드 — 흐른 시간(v0.3.28)

    /// 대결이 시작된 뒤 흐른 시간(m:ss). 초 단위 값이라 **잎 뷰 안에서만** 부른다.
    static func elapsed(_ seconds: Double) -> String {
        let total = Int(max(0, seconds))
        return "\(total / 60):\(String(format: "%02d", total % 60))"
    }

    /// 상태줄: 판에 자동으로 놓인 돌이 몇 개인가. 툴팁과 **같은 사실**을 글자로 말한다
    /// (툴팁은 픽셀을 안 만들어 렌더 검증이 못 본다 — 이 파일 머리 주석의 규칙).
    static func autoPlacedCount(_ count: Int) -> String { "\(GomokuNoticeText.autoPlacedStone) \(count)개" }

    /// 상한을 넘은 만큼은 "외 N건"으로 접는다(받은 신청 카드와 같은 수법).
    static func more(_ count: Int) -> String { "외 \(count)건" }

    // MARK: AI 대국 (docs/plan/gomoku-ai.md §5)

    /// 연습 카드 제목(0.4.7 — 머리글 [AI와 두기] 단추와 가운데 고르기 창이 왼쪽 칸 연습 카드 하나가 됐다).
    static let aiButton = DuelLobbyText.practiceAI
    /// 사용자 결정 둘(루비 안 걸기 · 기록 안 남기기)을 **시작 전에** 한 번, 대국 중 안내 카드에서 한 번 더 말한다.
    static let aiNoRecord = "루비·전적·순위에 남지 않아요"
    /// 돌 색 작은 고르기 '흑 · 먼저 둬요 │ 백 · 나중에 둬요'(옛 고르기 창의 두 단추 글 그대로 — 이름과 설명을 나눠 둔다).
    static let aiSides: [(name: String, detail: String)] = [("흑", "먼저 둬요"), ("백", "나중에 둬요")]
    static let aiOpponentName = "AI"
    static let aiThinking = "AI가 생각 중이에요"
    static let aiThinkingShort = "생각 중"
    static let aiStakeChip = "AI 대국 · 기록 없음"
    /// 판 머리 칩: 난이도까지(예 "AI 대국 · 보통 · 기록 없음").
    static func aiStakeChip(_ difficulty: GomokuAIDifficulty) -> String { "AI 대국 · \(aiDifficultyName(difficulty)) · 기록 없음" }
    static func aiDifficultyName(_ difficulty: GomokuAIDifficulty) -> String {
        switch difficulty {
        case .easy: return "쉬움"
        case .normal: return "보통"
        case .hard: return "어려움"
        }
    }
    /// "2수 앞" · "4수 앞" · "끝까지"(어려움은 생각 시간이 허락하는 데까지).
    static func aiDifficultyDepth(_ difficulty: GomokuAIDifficulty) -> String {
        if let plies = difficulty.lookahead { return "\(plies)수 앞까지" }
        return "끝까지 계산"
    }
    static let aiInfoTitle = "AI 대국"
    /// 창을 닫거나 가리면 내 시계가 멈춘다(기다리는 상대가 없다) — 1:1 과 달라 글자로 말한다.
    static let aiInfoClock = "창을 닫거나 가리면 내 시계가 멈춰요 · 한 수 30초가 지나면 자동으로 놓여요"
    static let aiResignConfirm = "기권하면 이 판은 AI가 이겨요"
    static let aiRematch = "같은 색으로 다시 두기"
    static let aiRematchHelp = "같은 돌 색으로 AI와 새 판을 시작해요"
    static let aiOpponentLine = "상대 · AI"

    /// AI 판 결과 이유. 1:1 문구는 루비("건 루비는 돌려받아요")·"상대"를 말해서 AI 판에는 쓰지 않는다.
    static func aiEndReason(_ reason: GomokuEndReason?, outcome: GomokuOutcome?) -> String {
        switch (reason, outcome) {
        case (.five?, .won?): return "5목을 완성했어요"
        case (.five?, _): return "AI가 5목을 완성했어요"
        case (.resign?, _): return "기권했어요"
        case (.boardFull?, _): return "판이 가득 찼어요"
        case (.abandoned?, _): return GomokuNoticeText.abandoned(outcome: outcome)
        case (.timeout?, _): return "시간이 다 됐어요"
        case (nil, _): return ""
        }
    }

    // MARK: 순위표 (0.3.41)

    static let rankTitle = "오목 순위"
    /// 정렬 기준을 한 줄로. 같은 승점·승수면 더 많이 둔 쪽이 위(무승부 desc)라는 서열까지는 규칙 보기가 말한다.
    static let rankCaption = "승점 = 승 − 패"
    /// 전적 기준 시각(컷)이 있으면 캡션 뒤에 붙는 달력 캡션 — "10월 6일부터". 서버 순간 그대로(기기 시계 보정 없음, 카운트다운이 아니다).
    static func rankSince(_ date: Date) -> String {
        // ko_KR 의 FormatStyle 은 "10. 6." 을 낸다(실측) — 달력 성분으로 직접 조립한다(기기 시간대 · 그레고리력).
        let parts = Calendar(identifier: .gregorian).dateComponents([.month, .day], from: date)
        return "\(parts.month ?? 0)월 \(parts.day ?? 0)일부터"
    }
    /// 승점의 부호 있는 짧은 꼴("+9" · "−3" · "0"). 음수 기호는 루비 변화와 같은 '−'(U+2212) 다.
    static func signedPoints(_ points: Int) -> String {
        if points > 0 { return "+\(points)" }
        if points < 0 { return "−\(-points)" }
        return "0"
    }
    static func points(_ points: Int) -> String { "승점 \(signedPoints(points))" }
    /// 머리글 캡슐의 내 순위 꼬리 — "12위 · 승점 +4".
    static func myRank(rank: Int, points: Int) -> String { "\(rank)위 · \(Self.points(points))" }
    /// 판을 둔 사람이 아무도 없다(초기화 직후 화면 전체가 이 문장이다 — 의도된 신호).
    static let noRanking = "아직 전적이 없어요"
    static let rankingLoading = "순위를 불러오고 있어요"
    /// 서버에 순위가 아직 없다(앱이 먼저 나간 창). 실패가 아니라 '곧' 이다.
    static let rankingUnavailable = "순위는 곧 열려요"
    static let rankingLoadFailed = GomokuNoticeText.checkConnection
    static let reloadRanking = "다시 불러오기"
    static let rankHelp = "내 오목 전적과 순위"

    // MARK: 관전 (0.3.41)

    static let watch = "관전"
    static let watchHelp = "이 판을 지켜봐요"
    static let watching = "관전 중"
    /// 내 판 카드(로비에 잠깐 보이는 틈) — [관전] 칩 대신 서는 캡션.
    static let myMatch = "내 판"
    /// 첫 응답 전(두 얼굴만, 색 없음 — C15).
    static let watchLoading = "판을 불러오고 있어요"
    static func watchTurn(_ color: GomokuColor) -> String { "\(watching) · \(color == .black ? "흑" : "백") 차례" }
    /// 마감이 지났다. **"졌다"고 말하지 않는다**(C19) — 따라잡기는 대국자 조회·매분 정리 몫이고 관전자는 아무것도 쓰지 못한다.
    static let watchAutoPending = "\(watching) · 시간이 지나 곧 자동으로 놓여요"
    /// 자동 착수 연속이 한 번 남은 사람. 대국자 본인이 보는 `GomokuNoticeText.autoStreakWarning` 과 같은 사실을 이름으로 말한다.
    static func watchStreakWarning(name: String) -> String { "\(name)님이 한 번 더 놓치면 져요" }
    static let watchEndedTitle = "대국이 끝났어요"
    /// 끝난 판 한 줄. 이긴 사람이 없으면 무승부다.
    static func watchEnded(winnerName: String?, reason: GomokuEndReason?) -> String {
        guard let winnerName else { return "무승부 · \(watchReason(reason))" }
        return "\(watchEndedTitle) · \(winnerName) 승 (\(watchReason(reason)))"
    }
    /// 끝난 이유의 짧은 이름(관전자는 승패 당사자가 아니라 "상대가"·"내가" 없이 사실만).
    static func watchReason(_ reason: GomokuEndReason?) -> String {
        switch reason {
        case .five?: return "오목"
        case .resign?: return "기권"
        case .abandoned?: return "자리 비움"
        case .timeout?: return "시간이 다 됐어요"
        case .boardFull?: return "판이 가득 찼어요"
        case nil: return "끝"
        }
    }
    static let watchNoChat = "대국자 채팅은 보이지 않아요"
    static func watchMoves(_ count: Int) -> String { "\(count)수" }
    static let leaveWatch = "나가기"
    static let leaveWatchHelp = "로비로 돌아가요"

    /// 보이스오버: 관전 판 전체를 한 요소로(돌 수 · 마지막 수 · 누구 차례). 금수 자리는 세지 않는다(관전은 입력이 없다).
    static func watchBoardAccessibility(_ watch: GomokuSpectateState) -> String {
        var black = 0
        var white = 0
        for y in 0..<GomokuBoard.size {
            for x in 0..<GomokuBoard.size {
                guard let point = GomokuPoint(x: x, y: y) else { continue }
                switch watch.board[point] {
                case .black?: black += 1
                case .white?: white += 1
                case nil: break
                }
            }
        }
        var parts = ["오목판", "흑 \(black)개", "백 \(white)개"]
        parts.append(watch.lastMove.map { "마지막 수 \($0.notation)" } ?? "아직 둔 돌이 없어요")
        if watch.isFinished {
            parts.append(watchEndedTitle)
        } else if let turn = watch.turn {
            parts.append(watchTurn(turn))
        } else {
            parts.append(watchLoading)
        }
        return parts.joined(separator: ", ")
    }
}

// MARK: - 판 좌표

/// 판(또는 판의 일부) 그림의 좌표계. 순수 값 — 클릭 위치 ↔ 교차점 변환을 결정적으로 잰다.
///
/// 행은 **아래가 1** 이다(렌주 표기 · 서버 인덱스 y). 화면 y 는 위가 0 이라 뒤집는다.
struct GomokuBoardGeometry: Equatable {
    /// 그림 한 변(pt).
    let side: CGFloat
    /// 그리는 줄 수(전체 판 15, 규칙 예시 9).
    var lines: Int = GomokuBoard.size
    /// 가장 왼쪽 열의 x · 가장 아래 행의 y(규칙 예시는 판의 가운데만 잘라 그린다).
    var originX: Int = 0
    var originY: Int = 0
    /// 바깥 여백 비율(좌표 글자와 가장자리 돌이 들어갈 자리).
    var insetRatio: CGFloat = 0.06

    var inset: CGFloat { side * insetRatio }
    var cell: CGFloat { (side - inset * 2) / CGFloat(lines - 1) }

    func contains(_ point: GomokuPoint) -> Bool {
        point.x >= originX && point.x < originX + lines && point.y >= originY && point.y < originY + lines
    }

    func location(of point: GomokuPoint) -> CGPoint {
        CGPoint(
            x: inset + CGFloat(point.x - originX) * cell,
            y: inset + CGFloat(originY + lines - 1 - point.y) * cell
        )
    }

    /// 화면 위치에서 가장 가까운 교차점(반 칸 밖이면 nil).
    func point(at location: CGPoint) -> GomokuPoint? {
        let column = (location.x - inset) / cell
        let row = (location.y - inset) / cell
        let ix = Int(column.rounded())
        let iy = Int(row.rounded())
        guard (0..<lines).contains(ix), (0..<lines).contains(iy),
              abs(column - CGFloat(ix)) <= 0.5, abs(row - CGFloat(iy)) <= 0.5 else { return nil }
        return GomokuPoint(x: originX + ix, y: originY + lines - 1 - iy)
    }

    /// 화점(D4·L4·H8·D12·L12).
    static let starPoints: [GomokuPoint] = [(3, 3), (11, 3), (7, 7), (3, 11), (11, 11)].compactMap {
        GomokuPoint(x: $0.0, y: $0.1)
    }
}

// MARK: - 판 그림

/// 규칙 예시 판에 얹는 표시.
enum GomokuBoardMark: Equatable {
    /// 금수 자리(빨간 X).
    case forbidden
    /// 두면 이기는 자리(반투명 흑 + 초록 고리).
    case win
    /// 둘 수 있는 자리(반투명 흑 + 파란 고리).
    case legal
    /// 설명용 보조 자리(주황 X — 거짓 3 의 전환점).
    case pivot
}

/// 호버 미리보기 돌.
struct GomokuPreviewStone: Equatable {
    let point: GomokuPoint
    let color: GomokuColor
}

/// 15×15 판(또는 그 일부)을 Canvas 한 장으로 그린다. 입력을 받지 않는 순수 그림이다 — 클릭·호버는 감싸는 쪽이 한다.
struct GomokuBoardView: View {
    let board: GomokuBoard
    let geometry: GomokuBoardGeometry
    var lastMove: GomokuPoint? = nil
    var forbidden: [GomokuPoint: GomokuForbiddenReason] = [:]
    /// 시간이 지나 **서버가 대신 놓은** 자리들(v0.3.28). 작은 회색 점으로 구분해 그린다.
    var autoPoints: Set<GomokuPoint> = []
    var marks: [GomokuPoint: GomokuBoardMark] = [:]
    var preview: GomokuPreviewStone? = nil
    var showsCoordinates: Bool = true
    /// 0.3.81 — 흑 · 백 오목알 스킨(서버 match.black_skin · white_skin — 상대에게도 보임). 기본 일반 돌(규칙 예시 판 · 옛 서버).
    var stoneSkins: OmokStoneSkins = .plain

    static let woodLight = BoardGameDrawing.woodLight
    static let woodDark = BoardGameDrawing.woodDark
    static let lineColor = BoardGameDrawing.lineColor
    /// 금수 X 색(렌더 테스트가 이 색을 픽셀로 찾는다).
    static let forbiddenColor = Color(red: 0.87, green: 0.16, blue: 0.18)
    static let lastMoveColor = Color(red: 0.95, green: 0.30, blue: 0.26)
    /// 자동으로 놓인 돌의 표시색(회색). 흑돌(0.05~0.45) 위에서는 밝고 백돌(0.80~1.0) 위에서는 어둡다 —
    /// 어느 쪽 돌에 얹혀도 픽셀로 분간된다(렌더 검증이 이 색을 찾는다).
    static let autoStoneColor = Color(white: 0.62)

    var body: some View {
        Canvas { context, _ in
            drawBoard(in: &context)
        }
        .frame(width: geometry.side, height: geometry.side)
    }

    private func drawBoard(in context: inout GraphicsContext) {
        let g = geometry
        let side = g.side
        BoardGameDrawing.drawBoard(&context, side: side, inset: g.inset, lines: g.lines,
                                   stars: GomokuBoardGeometry.starPoints.filter { g.contains($0) }.map { g.location(of: $0) })

        // 좌표(A..O 아래 · 1..15 왼쪽)
        if showsCoordinates {
            let letters = Array("ABCDEFGHIJKLMNO")
            let size = max(8, g.inset * 0.32)
            for i in 0..<g.lines {
                let offset = g.inset + CGFloat(i) * g.cell
                let column = g.originX + i
                if column < letters.count {
                    context.draw(
                        Text(String(letters[column])).font(.system(size: size, weight: .semibold))
                            .foregroundStyle(Self.lineColor.opacity(0.8)),
                        at: CGPoint(x: offset, y: side - g.inset * 0.3), anchor: .center)
                }
                let row = g.originY + g.lines - i
                context.draw(
                    Text("\(row)").font(.system(size: size, weight: .semibold))
                        .foregroundStyle(Self.lineColor.opacity(0.8)),
                    at: CGPoint(x: g.inset * 0.3, y: offset), anchor: .center)
            }
        }

        // 돌
        let radius = g.cell * 0.46
        for y in g.originY..<(g.originY + g.lines) {
            for x in g.originX..<(g.originX + g.lines) {
                guard let point = GomokuPoint(x: x, y: y), let color = board[point] else { continue }
                Self.drawStone(&context, at: g.location(of: point), radius: radius, color: color, opacity: 1,
                               skin: stoneSkins.skin(black: color == .black), seed: OmokStoneSkins.seed(x: x, y: y))
            }
        }

        // 자동으로 놓인 돌 — 사람이 둔 수와 섞이면 판이 거짓말을 한다(v0.3.28).
        // **마지막 수 표시보다 먼저** 그리고 반지름을 더 크게 잡는다: 마지막 수가 자동으로 놓인 경우에도
        // 빨간 점 둘레로 회색 고리가 남아 둘 다 보인다.
        for point in autoPoints where g.contains(point) && board[point] != nil {
            let c = g.location(of: point)
            let r = max(3, g.cell * 0.17)
            context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                         with: .color(Self.autoStoneColor))
        }

        // 마지막 수
        if let lastMove, g.contains(lastMove), board[lastMove] != nil {
            let c = g.location(of: lastMove)
            let r = max(2.5, g.cell * 0.13)
            context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                         with: .color(Self.lastMoveColor))
        }

        // 호버 미리보기
        if let preview, g.contains(preview.point), board[preview.point] == nil {
            Self.drawStone(&context, at: g.location(of: preview.point), radius: radius, color: preview.color, opacity: 0.45,
                           skin: stoneSkins.skin(black: preview.color == .black),
                           seed: OmokStoneSkins.seed(x: preview.point.x, y: preview.point.y))
        }

        // 금수 X
        for (point, reason) in forbidden where g.contains(point) && board[point] == nil {
            Self.drawCross(&context, at: g.location(of: point), half: g.cell * 0.22,
                           width: max(2, g.cell * 0.08),
                           color: reason == .budget ? CheckTheme.pending : Self.forbiddenColor)
        }

        // 예시 표시
        for (point, mark) in marks where g.contains(point) {
            let c = g.location(of: point)
            switch mark {
            case .forbidden:
                Self.drawCross(&context, at: c, half: g.cell * 0.26, width: max(2, g.cell * 0.1), color: Self.forbiddenColor)
            case .pivot:
                Self.drawCross(&context, at: c, half: g.cell * 0.2, width: max(1.6, g.cell * 0.08), color: CheckTheme.pending)
            case .win, .legal:
                Self.drawStone(&context, at: c, radius: radius, color: .black, opacity: 0.5)
                let ring = Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2))
                context.stroke(ring, with: .color(mark == .win ? CheckTheme.working : CheckTheme.accent),
                               lineWidth: max(2, g.cell * 0.1))
            }
        }
    }

    /// 돌 하나. 스킨이 없으면 일반 돌(`BoardGameDrawing.drawStone`), 있으면 그 스킨의 CoreGraphics 식(코어 `OmokStoneSkin.draw` —
    /// 시안 도구와 같은 식)을 같은 자리 · 같은 반지름에 그린다. 반투명(미리보기 0.45)은 투명 층 하나로 묶어 그림자 · 몸이 겹쳐
    /// 진해지지 않게 한다.
    static func drawStone(_ context: inout GraphicsContext, at c: CGPoint, radius r: CGFloat, color: GomokuColor, opacity: Double,
                          skin: OmokStoneSkin? = nil, seed: Int = 0) {
        guard let skin else {
            BoardGameDrawing.drawStone(&context, at: c, radius: r,
                                       color: color == .black ? .black : .white, opacity: opacity)
            return
        }
        context.withCGContext { cg in
            cg.saveGState()
            cg.setAlpha(CGFloat(opacity))
            cg.beginTransparencyLayer(auxiliaryInfo: nil)
            skin.draw(in: cg, center: c, radius: r, black: color == .black, seed: seed)
            cg.endTransparencyLayer()
            cg.restoreGState()
        }
    }

    static func drawCross(_ context: inout GraphicsContext, at c: CGPoint, half: CGFloat, width: CGFloat, color: Color) {
        var cross = Path()
        cross.move(to: CGPoint(x: c.x - half, y: c.y - half))
        cross.addLine(to: CGPoint(x: c.x + half, y: c.y + half))
        cross.move(to: CGPoint(x: c.x + half, y: c.y - half))
        cross.addLine(to: CGPoint(x: c.x - half, y: c.y + half))
        context.stroke(cross, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

/// 흑 차례 X 표시 계산을 판이 바뀔 때만 한다. 호버마다 225칸을 다시 판정하지 않기 위해서다.
@MainActor
final class GomokuForbiddenMemo {
    private var board: GomokuBoard?
    private var cached: [GomokuPoint: GomokuForbiddenReason] = [:]

    func points(for board: GomokuBoard) -> [GomokuPoint: GomokuForbiddenReason] {
        if self.board != board {
            cached = GomokuRules.forbiddenPoints(board: board)
            self.board = board
        }
        return cached
    }
}

// MARK: - 창 루트

struct GomokuPanel: View {
    let store: GomokuStore
    /// 내 얼굴을 읽는 문(앱 배선이 WorkTimerStore 에서 읽는다). 기본은 "나" + 기본 캐릭터.
    var me: @MainActor () -> GomokuPlayerFace = { GomokuPlayerFace.fallback }
    /// 스냅샷 전용: 대기창 칸 · 시트 본문을 ScrollView 대신 클립으로 그리고(ImageRenderer 는 ScrollView 안을 못 그린다) 창 단계 알림을
    /// 끈다(AppKit 뷰는 노란 상자로 그려진다). 앱은 false.
    var clipsOverflowInsteadOfScroll: Bool = false
    /// 스냅샷 전용: 판돈 시트(0.4.7 — 옛 판돈 창)를 이 상대에게 띄운 채로 그린다. `@State` 는 밖에서 못 채우기 때문에 두는 문이고
    /// (`CheckMenuView(previewGomokuInvite:)` 와 같은 수법), **앱은 언제나 nil** 이다.
    var previewStakeTarget: GomokuUser? = nil
    /// 스냅샷 전용: 판돈 시트에서 이 판돈을 **고른 상태**로 그린다(앱은 nil — 시트는 언제나 미선택으로 열린다).
    var previewStakeSelection: GomokuStake? = nil
    /// 스냅샷 전용: [기권] 자리를 확인 상태(기권하기 · 계속 두기)로 그린다. 앱은 false.
    var previewConfirmResign: Bool = false
    /// 스냅샷 전용: 카드 말풍선이 읽는 시계. ImageRenderer 는 `.task` 를 안 돌리므로 "지금"을 넘겨 그 순간의
    /// 말풍선을 그린다. **앱은 nil** — 말풍선 잎 뷰가 스스로 켜고 끈다.
    var previewBubbleNow: Date? = nil
    /// 신고·차단(v0.3.34)을 보내는 곳 — 앱 배선이 `WorkTimerStore` 를 넘긴다(`CheckGomokuWindowController.configure(safety:)`).
    /// **nil 이면 채팅 머리의 ··· 가 서지 않는다**(오목 스토어만으로 그리는 렌더 테스트·미리보기). 오목 스토어는 차단을 모른다 —
    /// 차단은 메시지·찌르기·오목을 함께 막는 관계라, 그 사실을 한 스토어가 쥔다(폰도 메시지 스토어가 쥔다).
    var safety: WorkTimerStore? = nil

    @State private var hovered: GomokuPoint?
    @State private var confirmResign = false
    @State private var forbiddenMemo = GomokuForbiddenMemo()
    /// [도전]을 누른 상대 — 판돈 시트가 이 값으로 열린다. nil 이면 닫혀 있다.
    @State private var stakeTarget: GomokuUser?
    /// 기다리는 방 칸의 '+ 방 만들기' — 방 만들기 시트가 뜬다.
    @State private var creatingRoom = false
    /// 연습 카드의 돌 색(0 = 흑 · 먼저 둬요, 1 = 백 · 나중에 둬요). 옛 고르기 창처럼 고른 색을 기억하지 않는다.
    @State private var aiSide = 0

    /// 지금 판돈 시트가 서야 하는 상대(앱은 `stakeTarget`, 스냅샷은 주입값).
    private var activeStakeTarget: GomokuUser? { stakeTarget ?? previewStakeTarget }

    /// 대기창 단계인가 — 판(대국 · 결과 · 관전)이 아니면 로비다. 판 단계 갈래는 `content` 와 같은 조건이다.
    private var isLobby: Bool {
        switch store.phase {
        case .playing, .result: return store.match == nil
        case .lobby: return store.spectating == nil
        }
    }

    var body: some View {
        Group {
            if isLobby {
                lobby
            } else {
                board
            }
        }
        // 창 크기 · 머리를 단계에 맞춘다(로비 820×600 ↔ 판 1240×700). 렌더 시험은 AppKit 뷰를 못 그려 끈다.
        .duelWindowStage(isLobby ? .lobby : .board(GomokuWindowLayout.contentSize), isActive: !clipsOverflowInsteadOfScroll)
        // 툴팁 말풍선 레이어 — 창 루트 하나. 판·목록 클리핑 바깥이다(두 단계 모두 이 안쪽).
        .checkTooltipLayer()
        // 사람 아바타의 캐릭터 한 표(2026-09-20) — 오목 창 루트(로비 · 받은 신청 · 대국 머리의 아바타가 이 아래다). 표는 앱 스토어가
        // 쥐고, 이 창에 들어오는 앱 스토어는 `safety`(신고·차단 문) 하나다 — 같은 `WorkTimerStore` 다. nil(오목 스토어만으로 그리는
        // 렌더 테스트)이면 빈 표 = 표를 모르는 사람은 행이 실은 착용값(`characterHint`) · 그마저 없으면 이니셜.
        .appUserAvatarCharacters(from: safety)
        .onChange(of: store.match?.id) { _, _ in
            confirmResign = false
            hovered = nil
            // 판이 시작되면 로비가 사라진다 — 열려 있던 판돈 · 방 만들기 시트를 들고 있으면 로비로 돌아올 때 되살아난다.
            stakeTarget = nil
            creatingRoom = false
            // 앞 판 채팅에서 선 신고·차단 결과 한 줄과 시트는 새 판의 것이 아니다(v0.3.34). 시트는 읽는 자리도 판 id 를 대조해
            // 앞 판의 덮개가 다음 판을 가리지 않지만(`blockReportSheet(on:)`), 상태까지 여기서 걷어 둔다.
            safety?.clearBlockReportNotice(on: .gomoku)
            safety?.dismissBlockReportSheet(on: .gomoku)
        }
        // 기권 확인은 **그 판 그 화면에서 연 것**만 산다(v0.3.30). 화면이 바뀌거나(대국 → 결과 → 로비) 창이
        // 내려갔다 다시 뜨면 접는다 — 돌아온 사용자가 자기가 열지 않은 확인을 보게 두지 않는다.
        .onChange(of: store.phase) { _, _ in confirmResign = false }
        .onChange(of: store.isWindowVisible) { _, _ in confirmResign = false }
    }

    // MARK: 로비(0.4.7 — 공용 틀)

    /// 대기창 — 820×600 · 머리 52(가운데 '1:1 오목' · 오른쪽 책 = 규칙 시트) · 두 칸. 시트는 한 번에 하나다:
    /// 규칙이 먼저인 이유는 판돈 시트가 떠 있는 동안에는 뒤(책 단추 포함)를 못 누르기 때문에 뒤집히는 조합이 없어서다.
    private var lobby: some View {
        GomokuLobby(
            store: store,
            scrolls: !clipsOverflowInsteadOfScroll,
            sheet: lobbySheet,
            aiSide: $aiSide,
            onDismissSheet: {
                store.isRulesVisible = false
                stakeTarget = nil
                creatingRoom = false
            },
            onChallenge: { stakeTarget = $0 },
            onCreateRoom: { creatingRoom = true }
        )
    }

    private var lobbySheet: AnyView? {
        let scrolls = !clipsOverflowInsteadOfScroll
        if store.isRulesVisible {
            return AnyView(GomokuRulesSheet(scrolls: scrolls, onClose: { store.isRulesVisible = false }))
        }
        if let target = activeStakeTarget {
            return AnyView(GomokuStakeSheet(store: store, target: target, initialSelection: previewStakeSelection,
                                            scrolls: scrolls, onClose: { stakeTarget = nil }))
        }
        if creatingRoom, let rooms = DuelRoomsHub.store {
            return AnyView(DuelCreateRoomSheet(store: rooms, game: .gomoku, scrolls: scrolls, onClose: { creatingRoom = false }))
        }
        return nil
    }

    // MARK: 판(대국 · 결과 · 관전 — 0.4.6 화면 그대로)

    private var board: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: GomokuWindowLayout.headerSpacing) {
                GomokuHeader(store: store)
                    .frame(height: GomokuWindowLayout.headerHeight)
                content
                    .frame(width: GomokuWindowLayout.innerSize.width, height: GomokuWindowLayout.bodyHeight, alignment: .topLeading)
            }
            .padding(GomokuWindowLayout.contentPadding)
            // 덮개는 **한 번에 하나**다. 신고·차단 시트(v0.3.34)가 맨 앞이다 — 채팅 머리의 ··· 에서만 열리고, 그때는 다른 덮개가
            // 설 수 없다(판 중이다).
            if let safety, let sheet = safety.blockReportSheet(on: .gomoku) {
                GomokuBlockReportOverlay(safety: safety, sheet: sheet, rendersPlainText: clipsOverflowInsteadOfScroll)
            } else if store.isRulesVisible {
                GomokuRulesOverlay(onClose: { store.isRulesVisible = false })
            }
        }
        .frame(width: GomokuWindowLayout.contentSize.width, height: GomokuWindowLayout.contentSize.height, alignment: .topLeading)
        .background(CheckTheme.background)
        .foregroundStyle(CheckTheme.primaryText)
    }

    /// 판 단계의 본문(`isLobby` 가 거짓일 때만 선다 — 갈래 조건이 같다).
    @ViewBuilder
    private var content: some View {
        switch store.phase {
        case .playing:
            if let match = store.match { playing(match) }
        case .result:
            if let match = store.match { result(match) }
        case .lobby:
            // 관전(0.3.41)은 판 단계에 선다 — `phase` 는 `.lobby` 그대로이고 `spectating` 하나가 화면을 가른다.
            if let watch = store.spectating { spectate(watch) }
        }
    }

    // MARK: 관전 (0.3.41)

    /// 관전은 대국과 같은 **두 열**이다: [판 608 | 오른쪽 열 572]. 판은 `GomokuBoardView` 그대로다 — 입력이 없다
    /// (탭·호버·미리보기 돌·금수 X 가 하나도 없다: 관전자는 아무것도 쓰지 못한다). 마감 시각은 여기서 읽지 않는다 — 링과
    /// 상태 상자의 시각 판정은 오른쪽 열의 잎 뷰(`GomokuWatchClock` · `GomokuWatchStatusBox`)가 한다(창 루트 시계 금지).
    private func spectate(_ watch: GomokuSpectateState) -> some View {
        HStack(alignment: .top, spacing: GomokuWindowLayout.columnSpacing) {
            GomokuBoardView(
                board: watch.board,
                geometry: GomokuBoardGeometry(side: GomokuWindowLayout.boardSide),
                lastMove: watch.lastMove,
                autoPoints: watch.autoPoints,
                stoneSkins: watch.stoneSkins
            )
            .frame(width: GomokuWindowLayout.boardSide, height: GomokuWindowLayout.boardSide)
            // 보이스오버: 대국 판과 같은 한 요소(돌 수 · 마지막 수 · 누구 차례).
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(GomokuText.watchBoardAccessibility(watch))
            GomokuSpectateSide(store: store, watch: watch)
                .frame(width: GomokuWindowLayout.sideColumnWidth, height: GomokuWindowLayout.bodyHeight, alignment: .top)
                // 안쪽 칸이 예산을 넘겨도 창 아래 여백을 칠하지 않는 보험(대국 오른쪽 열과 같다).
                .clipped()
        }
    }

    // MARK: 대국

    /// 대국은 **두 열**이다(v0.3.30): [판 | 오른쪽 열 572]. 채팅은 오른쪽 열 안(카드와 [기권] 사이)에 선다.
    private func playing(_ match: GomokuMatchState) -> some View {
        let showsForbidden = !match.isFinished && match.myColor == .black && match.turn == .black
        let forbidden = showsForbidden ? forbiddenMemo.points(for: match.board) : [:]
        return BoardGameMatchLayout {
            GomokuPlayBoard(store: store, match: match, forbidden: forbidden, hovered: $hovered)
        } sidebar: {
            GomokuMatchSide(
                store: store, match: match, me: me(),
                hoveredReason: hovered.flatMap { forbidden[$0] },
                confirmResign: $confirmResign,
                showsConfirmPreview: previewConfirmResign,
                rendersPlainText: clipsOverflowInsteadOfScroll,
                bubbleNow: previewBubbleNow,
                safety: safety
            )
        }
    }

    // MARK: 결과

    /// 결과도 **두 열**이다: [판 | 결과 카드 · 채팅 카드]. 판이 끝난 뒤 120초 동안 인사할 수 있다(설계서 A-6).
    private func result(_ match: GomokuMatchState) -> some View {
        HStack(alignment: .top, spacing: GomokuWindowLayout.columnSpacing) {
            GomokuBoardView(
                board: match.board,
                geometry: GomokuBoardGeometry(side: GomokuWindowLayout.boardSide),
                lastMove: match.lastMove,
                stoneSkins: match.stoneSkins
            )
            VStack(alignment: .leading, spacing: GomokuWindowLayout.matchSideSpacing) {
                GomokuResultCard(store: store, match: match)
                    .fixedSize(horizontal: false, vertical: true)
                // AI 판에는 대화 상대가 없다 — 채팅 자리에 기록이 안 남는다는 안내 카드가 선다.
                if store.isAIMatch {
                    GomokuAIInfoCard()
                        .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                } else {
                    GomokuChatCard(store: store, rendersPlainText: clipsOverflowInsteadOfScroll, safety: safety)
                        .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                }
            }
            .frame(width: GomokuWindowLayout.sideColumnWidth, height: GomokuWindowLayout.bodyHeight, alignment: .top)
            .clipped()
        }
    }
}

// MARK: - 머리글

/// 판 단계(대국 · 결과 · 관전)의 머리글 — 0.4.6 그대로다. 로비 머리는 공용 틀(`DuelLobbyHeader`)이 그린다.
/// ([AI와 두기] 단추는 로비에서만 서던 것이라 0.4.7 에 왼쪽 칸 연습 카드로 옮겼다.)
private struct GomokuHeader: View {
    let store: GomokuStore

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(CheckTheme.accent.opacity(0.18))
                Image(systemName: "circle.grid.3x3.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(GomokuText.title)
                    .font(.title3.weight(.bold))
                Text(GomokuText.subtitle)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
            }
            Spacer(minLength: 12)
            HStack(spacing: 5) {
                Image(systemName: "flag.checkered")
                Text(recordLine).monospacedDigit()
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            .overlay(Capsule().stroke(CheckTheme.border, lineWidth: 1))
            .checkTooltip(GomokuText.rankHelp)
            RubyBalanceChip(balance: store.rubyBalance, large: true)
                .checkTooltip("내 루비")
            GomokuActionButton(title: GomokuText.rulesButton, icon: "book.fill", style: .outline, height: 30) {
                store.isRulesVisible = true
            }
            .checkTooltip("렌주 규칙과 금수 예시를 봐요")
        }
    }

    /// 전적 캡슐 글자 — 대기창 그림 띠 딱지와 **한 출처**(`GomokuText.recordLine` — C16).
    private var recordLine: String { GomokuText.recordLine(store) }
}

// MARK: - 로비(0.4.7 — 1:1 대기창 공용 틀)

/// 대기창 한 장 — 공용 틀(`DuelLobbyFrame` 820×600)에 오목 칸을 세운다(인계 §3 · §10 오목 줄).
///   · 왼쪽 칸 = 나: ① 그림 띠(내 전적 · 내 루비) → ② 받은 신청(있을 때만) → ③ 보낸 신청(있을 때만) → ④ 연습(AI 카드)
///   · 오른쪽 칸 = 상대: ⑤ 기다리는 방(서버가 방 문을 열었을 때만) → ⑥ 상대 고르기 → ⑦ 지금 대결 중(있을 때만) → ⑧ 오목 순위
/// 안내(`store.notice`)는 창 아래 알림 알약 하나다 — 그룹 게임 잠그기 거절은 경고(.warning), 나머지는 안내. 방 칸 안내는
/// 오목 안내가 없을 때만(게임 것 먼저).
///
/// 초 단위 값(받은 · 보낸 신청 남은 초, 대결 흐른 시간)은 **잎**(`GomokuIncomingRow` · `GomokuOutgoingRow` · `GomokuLiveRow` 의
/// TimelineView)만 읽는다 — 이 뷰와 창 루트는 시계를 읽지 않는다.
private struct GomokuLobby: View {
    let store: GomokuStore
    /// 앱은 true(칸마다 따로 스크롤). 렌더 시험은 false — ImageRenderer 는 ScrollView 안을 못 그린다.
    let scrolls: Bool
    let sheet: AnyView?
    @Binding var aiSide: Int
    let onDismissSheet: () -> Void
    let onChallenge: (GomokuUser) -> Void
    let onCreateRoom: () -> Void

    var body: some View {
        DuelLobbyFrame(
            title: GomokuText.title,
            onRules: { store.isRulesVisible = true },
            notice: GomokuLobbyNotice.from(store.notice) ?? DuelRoomsSection.notice(),
            sheet: sheet,
            onDismissSheet: onDismissSheet,
            scrolls: scrolls,
            drawsWindowDots: !scrolls,
            noticeStays: !scrolls
        ) {
            left
        } right: {
            right
        }
    }

    @ViewBuilder
    private var left: some View {
        DuelLobbyHeroBand(art: .gomoku, record: GomokuText.bandLine(store), trailing: .ruby(store.rubyBalance),
                          recordHelp: GomokuText.rankHelp)
        // 차단해 걷어낸 사람의 신청은 **곧바로** 빠진다(`visibleIncoming` — v0.3.34). 배너·메뉴바 점도 같은 값을 읽는다.
        let incoming = store.visibleIncoming
        if !incoming.isEmpty {
            DuelLobbySectionHeader(title: DuelLobbyText.received,
                                   trailing: incoming.count > 1 ? .caption(DuelLobbyText.count(items: incoming.count)) : .none)
            DuelLobbyCard {
                ForEach(Array(incoming.enumerated()), id: \.element.id) { index, invite in
                    if index > 0 { DuelLobbyRowDivider() }
                    GomokuIncomingRow(store: store, invite: invite)
                }
            }
        }
        if let outgoing = store.outgoing {
            DuelLobbySectionHeader(title: DuelLobbyText.sent)
            DuelLobbyCard {
                GomokuOutgoingRow(store: store, invite: outgoing)
            }
        }
        DuelLobbySectionHeader(title: DuelLobbyText.practice)
        GomokuPracticeCard(store: store, side: $aiSide)
    }

    @ViewBuilder
    private var right: some View {
        DuelRoomsSection(game: .gomoku, onCreate: onCreateRoom, loadsRooms: scrolls, isFirst: true)
        GomokuOpponentSection(store: store, isFirst: !DuelRoomsSection.isAvailable(), onChallenge: onChallenge)
        if !store.liveMatches.isEmpty {
            GomokuLiveSection(store: store)
        }
        GomokuRankSection(store: store)
    }
}

/// 오목 안내 한 줄 → 대기창 알림 알약(순수 — 값으로 검증한다). 그룹 게임 잠그기 거절(이름 붙은 까닭 · 이름 없는 글)은 경고,
/// 나머지는 안내다(인계 §6 '내 신청이 막히면 아래 알림(경고)').
enum GomokuLobbyNotice {
    static func from(_ text: String?) -> DuelLobbyNotice? {
        guard let text else { return nil }
        let blocked = text.contains(GameBlockText.blockedFallback) || text.hasSuffix("사람끼리는 할 수 없는 게임이에요")
        return DuelLobbyNotice(text: text, kind: blocked ? .warning : .info)
    }
}

/// 대기창 줄의 얼굴 40(사진 → 캐릭터 → 머리글자) — 행이 이미 받은 착용값(`characterHint`)도 함께 넘긴다.
private struct GomokuLobbyFace: View {
    let user: GomokuUser
    var size: CGFloat = DuelLobbyLayout.faceSize
    var showsWorking = false

    var body: some View {
        DuelLobbyFace(name: user.displayName, userID: user.id, avatarURL: user.avatarURL.flatMap(URL.init(string:)),
                      characterHint: user.characterID, size: size, isWorking: showsWorking && user.isWorking)
    }
}

/// ② 받은 신청 줄 — '민수' · '💎5 · 이기면 +5 · 48초' · [거절][수락]. 남은 초를 읽는 **잎**이다(창이 안 보이면 멈춘다).
private struct GomokuIncomingRow: View {
    let store: GomokuStore
    let invite: GomokuInvite

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { context in
            DuelLobbyRow(
                title: invite.peer.displayName,
                tag: invite.peer.center,
                line: .ruby(stake: invite.stake,
                            text: GomokuText.incomingLine(stake: invite.stake, remaining: invite.expiresAt.timeIntervalSince(context.date))),
                face: { GomokuLobbyFace(user: invite.peer) }
            ) {
                HStack(spacing: 6) {
                    DuelLobbyButton(title: GomokuText.decline, kind: .secondary, isEnabled: !store.isBusy) {
                        Task { await store.respond(inviteID: invite.id, accept: false) }
                    }
                    DuelLobbyButton(title: GomokuText.accept, kind: .primary, isEnabled: !store.isBusy) {
                        Task { await store.respond(inviteID: invite.id, accept: true) }
                    }
                }
            }
        }
    }
}

/// ③ 보낸 신청 줄 — '서연' · '💎10 · 답을 기다려요 · 31초' · [취소]. 남은 초를 읽는 **잎**이다.
private struct GomokuOutgoingRow: View {
    let store: GomokuStore
    let invite: GomokuInvite

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { context in
            DuelLobbyRow(
                title: invite.peer.displayName,
                tag: invite.peer.center,
                line: .ruby(stake: invite.stake,
                            text: GomokuText.outgoingLine(stake: invite.stake, remaining: invite.expiresAt.timeIntervalSince(context.date))),
                face: { GomokuLobbyFace(user: invite.peer) }
            ) {
                DuelLobbyButton(title: GomokuText.cancel, kind: .secondary, isEnabled: !store.isBusy) {
                    Task { await store.cancelChallenge() }
                }
                .checkTooltip("보낸 신청을 거둬요")
            }
        }
    }
}

/// ④ 연습 카드 — 'AI와 두기' · 난이도 세 칸(쉬움 '2수 앞까지' · 보통 '6수 앞까지' · 어려움 '끝까지 계산') · 돌 색 작은 고르기 ·
/// [연습 시작]. 따로 뜨던 고르기 창(0.3.32)을 카드 하나로(인계 §5-3). 난이도는 지금처럼 고르는 즉시 스토어에 적고(기억된다),
/// 시작 조건은 지금 그대로 `canStartAIMatch`(로비 · 판 없음 · 보낸 신청 없음 · 왕복 없음).
private struct GomokuPracticeCard: View {
    let store: GomokuStore
    @Binding var side: Int

    private static let levels = GomokuAIDifficulty.allCases

    var body: some View {
        DuelLobbyPracticeCard(
            title: GomokuText.aiButton,
            line: GomokuText.aiNoRecord,
            levels: Self.levels.map { DuelLobbyChoice(title: GomokuText.aiDifficultyName($0), detail: GomokuText.aiDifficultyDepth($0)) },
            level: Binding(
                get: { Self.levels.firstIndex(of: store.aiDifficulty) ?? 0 },
                set: { index in
                    guard Self.levels.indices.contains(index) else { return }
                    store.setAIDifficulty(Self.levels[index])
                }
            ),
            sides: GomokuText.aiSides.map { DuelLobbyChoice(title: $0.name, detail: $0.detail) },
            side: $side,
            isStartEnabled: store.canStartAIMatch,
            face: { DuelLobbyPracticeFace() },
            onStart: { store.startAIMatch(humanColor: side == 0 ? .black : .white) }
        )
    }
}

/// ⑥ 상대 고르기 — 머리 '상대 고르기' · 'N명' + 카드(사람 줄 60). 정렬은 지금 그대로(근무 중·가능 → 대국 중 → 가능 → 옛 앱 →
/// 같이 못 하는 사람 맨 뒤 · 서버 순서는 그 안에서 유지). 같이 못 하는 사람이 하나라도 있으면 목록 아래 풀이 한 줄(인계 §6).
struct GomokuOpponentSection: View {
    let store: GomokuStore
    var isFirst = false
    /// [도전]을 누른 상대를 창 루트로 올린다 — 판돈 시트는 창 머리 아래에 서야 해서 줄이 직접 못 띄운다.
    let onChallenge: (GomokuUser) -> Void

    /// 근무 중·가능한 사람 먼저(서버 순서는 그 안에서 유지). 차단해 걷어낸 사람은 **곧바로** 빠진다(`visibleUsers` — v0.3.34).
    private var sortedUsers: [GomokuUser] {
        store.visibleUsers.enumerated().sorted { lhs, rhs in
            let a = Self.rank(lhs.element), b = Self.rank(rhs.element)
            return a == b ? lhs.offset < rhs.offset : a < b
        }.map(\.element)
    }

    static func rank(_ user: GomokuUser) -> Int {
        if user.gameBlocked { return 4 }   // 〔GGL〕 못 하는 사람은 빼지 않고 맨 뒤
        if user.isCapable && user.isWorking && !user.inMatch { return 0 }
        if user.inMatch { return 1 }
        if user.isCapable { return 2 }
        return 3
    }

    var body: some View {
        let users = sortedUsers
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: DuelLobbyText.opponents,
                                   trailing: users.isEmpty ? .none : .caption(DuelLobbyText.count(people: users.count)),
                                   isFirst: isFirst)
            DuelLobbyCard {
                if store.lobbyLoadFailed {
                    // 목록을 못 받았다 — 빈 목록을 "상대가 없다"로 말하지 않는다. 전에 받은 목록은 그대로 두고 낡았을 수 있다는 것만 알린다.
                    GomokuLobbyReloadRow(text: GomokuText.usersLoadFailed, title: GomokuText.reloadUsers,
                                         help: "상대 목록을 다시 불러와요") {
                        Task { await store.refreshLobby() }
                    }
                    if !users.isEmpty { DuelLobbyRowDivider() }
                } else if users.isEmpty {
                    DuelLobbyEmptyRow(text: store.hasLoadedLobby ? GomokuText.emptyUsers : GomokuText.loadingUsers)
                }
                ForEach(Array(users.enumerated()), id: \.element.id) { index, user in
                    if index > 0 { DuelLobbyRowDivider() }
                    GomokuOpponentRow(store: store, user: user, onChallenge: onChallenge)
                }
            }
            if users.contains(where: \.gameBlocked) {
                DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
            }
        }
    }
}

/// 사람 줄 60 — 얼굴 40 + 근무 점 · 이름 + 지역 꼬리표 · 상태 글 · [도전] 틴트. 못 거는 줄은 같은 단추가 꺼진 꼴이다
/// (대국 중인 사람은 '대국 중', 나머지는 '도전' — 같이 못 하는 사람도 글을 '이 게임 못 함'으로 바꾸지 않는다, 인계 §6).
private struct GomokuOpponentRow: View {
    let store: GomokuStore
    let user: GomokuUser
    let onChallenge: (GomokuUser) -> Void

    private var canChallenge: Bool {
        GomokuChallengeGate.isEnabled(user: user, store: store)
    }

    /// 둘째 줄 꼴 — 글은 `GomokuText.status` 하나에서 온다(꼴만 여기서 고른다).
    private var line: DuelLobbyRowLine {
        let text = GomokuText.status(for: user)
        if user.gameBlocked { return .muted(text) }
        if !user.inMatch, user.isCapable, user.isWorking { return .working(text) }
        return .plain(text)
    }

    var body: some View {
        DuelLobbyRow(title: user.displayName, tag: user.center, line: line, dimmed: user.gameBlocked,
                     face: { GomokuLobbyFace(user: user, showsWorking: true) }) {
            DuelLobbyButton(
                title: user.inMatch && !user.gameBlocked ? GomokuText.inMatch : GomokuText.challenge,
                kind: .tint, isEnabled: canChallenge,
                accessibilityLabel: "\(user.displayName)님에게 \(GomokuText.challenge)"
            ) {
                // 여기서 바로 신청하지 않는다 — 판돈을 고르는 시트가 먼저 뜨고, 신청은 그 시트가 보낸다(v0.3.29).
                onChallenge(user)
            }
            .checkTooltip(GomokuText.challengeHelp)
        }
    }
}

/// 목록을 못 받았을 때 카드 맨 위 한 줄 — 연결 안내 + [다시 불러오기](상대 목록 · 순위가 같은 꼴을 쓴다).
private struct GomokuLobbyReloadRow: View {
    let text: String
    let title: String
    let help: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(CheckTheme.pending)
                .frame(width: 20)
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DuelLobbyTheme.label2)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            DuelLobbyButton(title: title, systemImage: "arrow.clockwise", kind: .secondary, action: action)
                .checkTooltip(help)
        }
        .padding(.horizontal, DuelLobbyLayout.rowInset)
        .frame(minHeight: DuelLobbyLayout.rowHeight)
    }
}

/// ⑦ 지금 대결 중 — 대결 중인 판이 있을 때만 선다(빈 카드는 없앴다 · 인계 §3). 줄 순서는 **서버 순서 그대로**(accepted_at desc) —
/// 여기서 다시 정렬하지 마라(스토어 `liveMatches` 주석과 같은 규약). 판 내용은 싣지 않는다(서버도 board·turn 을 안 준다).
struct GomokuLiveSection: View {
    let store: GomokuStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: DuelLobbyText.liveMatches,
                                   trailing: .caption(DuelLobbyText.count(matches: store.liveMatches.count)))
            DuelLobbyCard {
                ForEach(Array(store.liveMatches.enumerated()), id: \.element.id) { index, live in
                    if index > 0 { DuelLobbyRowDivider() }
                    // [관전](0.3.41): 내 판이면 단추 대신 '내 판' 딱지. 서버에 관전이 아직 없으면 단추를 끈다.
                    // ★ 게이트는 `watchUnavailable` 이다 — `rankingUnavailable` 이 아니다(관전 404 가 멀쩡한 순위표를 접던 깃발과
                    //   갈라 둔 것 · 2026-10-01). 순위 칸과 관전 입구는 서로 다른 사실을 본다.
                    GomokuLiveRow(live: live, isLive: store.isWindowVisible, isMine: store.isMine(live),
                                  canWatch: !store.watchUnavailable,
                                  onWatch: { store.startWatching(matchID: live.id) })
                }
            }
        }
    }
}

/// 관전 줄 64 — 겹친 얼굴 32 둘 · 'A vs B' · '10 · 1분 35초째 · 관전 3' · [관전](내 판이면 '내 판' 딱지).
/// 흐른 시간을 읽는 **잎**이다(창이 안 보이면 멈춘다).
private struct GomokuLiveRow: View {
    let live: GomokuLiveMatch
    let isLive: Bool
    let isMine: Bool
    let canWatch: Bool
    let onWatch: () -> Void

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !isLive)) { context in
            let title = DuelLobbyText.versus(live.a.displayName, live.b.displayName)
            let line = DuelLobbyRowLine.ruby(
                stake: live.stake.rawValue,
                text: GomokuText.liveLine(stake: live.stake.rawValue, elapsed: context.date.timeIntervalSince(live.startedAt),
                                          watchers: live.watchers)
            )
            if isMine {
                GomokuMyLiveRow(title: title, line: line,
                                faceA: { GomokuLobbyFace(user: live.a, size: 32) },
                                faceB: { GomokuLobbyFace(user: live.b, size: 32) })
            } else {
                DuelLobbyWatchRow(title: title, line: line, isWatchEnabled: canWatch,
                                  faceA: { GomokuLobbyFace(user: live.a, size: 32) },
                                  faceB: { GomokuLobbyFace(user: live.b, size: 32) },
                                  onWatch: onWatch)
                    .checkTooltip(canWatch ? GomokuText.watchHelp : GomokuNoticeText.watchUnavailable)
            }
        }
    }
}

/// 내 판 관전 줄 — `DuelLobbyWatchRow` 와 같은 자리 · 같은 값에 오른쪽만 '내 판' 딱지(로비에 잠깐 보이는 틈 — 내 판은 관전하지 않는다).
private struct GomokuMyLiveRow<FaceA: View, FaceB: View>: View {
    let title: String
    let line: DuelLobbyRowLine
    @ViewBuilder let faceA: () -> FaceA
    @ViewBuilder let faceB: () -> FaceB

    var body: some View {
        HStack(spacing: DuelLobbyLayout.rowGap) {
            HStack(spacing: -10) {
                faceA().frame(width: 32, height: 32)
                faceB().frame(width: 32, height: 32)
                    .overlay(Circle().stroke(DuelLobbyTheme.surface, lineWidth: 2))
            }
            .frame(width: 54, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                DuelLobbyRowLineView(line: line, fontSize: 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            DuelLobbyBadge(text: GomokuText.myMatch)
        }
        .padding(.horizontal, DuelLobbyLayout.rowInset)
        .frame(height: DuelLobbyLayout.watchRowHeight)
    }
}

/// ⑧ 오목 순위 — 머리 '오목 순위' · '승점 = 승 − 패'(+ 컷이 있으면 ' · M월 d일부터'). **행 순서는 스토어(= 서버) 그대로**다 —
/// 여기서 다시 정렬하지 않는다. 내 행은 `store.myUserID` 로 고른다(순위 응답의 `me` 와 무관하게 행 자체가 나인가).
///
/// 갈래 **순서가 곧 우선순위**다(0.4.6 순위 열 그대로):
/// ★ 행을 들고 있으면 **행이 이긴다** — `rankingUnavailable` 은 관전 조회의 404 하나로도 섰고(GomokuStoreWatch 의 C17 경로),
///   그 깃발이 맨 앞에 있어서 멀쩡한 5행이 "곧 열려요"로 통째로 덮였다(2026-10-01).
/// ★ 그렇다고 `rankingUnavailable` 을 0행 갈래 **아래로** 내리지 마라: 서버에 함수가 없는 차가운 창은
///   `hasLoadedRanking = true`·`ranking = nil`·`rankingLoadFailed = false` 라서, 아래로 내리면 "곧 열려요" 대신
///   "아직 전적이 없어요"가 떠 사용자는 제 전적이 사라진 줄 안다.
/// ★ 조회 실패 줄은 **0행 갈래에도** 선다 — 빈 순위표를 받은 뒤 실패하면 실패 줄도 [다시 불러오기]도 없던 결함(2026-10-01).
struct GomokuRankSection: View {
    let store: GomokuStore

    /// 캡션: 정렬 기준 + (컷이 있으면) "M월 d일부터". 컷은 서버 순간 그대로의 달력 값이다.
    private var caption: String {
        guard let since = store.ranking?.recordSince else { return GomokuText.rankCaption }
        return "\(GomokuText.rankCaption) · \(GomokuText.rankSince(since))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: GomokuText.rankTitle, trailing: .caption(caption))
            DuelLobbyCard {
                content
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let ranking = store.ranking, !ranking.entries.isEmpty {
            if store.rankingLoadFailed {
                reloadRow
                DuelLobbyRowDivider()
            }
            let mine = store.myUserID
            ForEach(Array(ranking.entries.enumerated()), id: \.element.id) { index, entry in
                if index > 0 { DuelLobbyRowDivider() }
                DuelLobbyRankRow(rank: entry.rank, name: entry.user.displayName, isMe: entry.id == mine,
                                 line: GomokuText.record(wins: entry.wins, losses: entry.losses, draws: entry.draws),
                                 value: GomokuText.signedPoints(entry.points)) {
                    GomokuLobbyFace(user: entry.user)
                }
                // 보이스오버: 한 줄이 한 문장("3 민수 +4 6승 2패 1무").
                .accessibilityElement(children: .combine)
            }
        } else if store.rankingUnavailable {
            DuelLobbyEmptyRow(text: GomokuText.rankingUnavailable)
        } else if store.hasLoadedRanking {
            // 받았는데 0행 — 전적을 컷으로 초기화한 직후가 그렇다.
            if store.rankingLoadFailed {
                reloadRow
                DuelLobbyRowDivider()
            }
            DuelLobbyEmptyRow(text: GomokuText.noRanking)
        } else if store.rankingLoadFailed {
            reloadRow
        } else {
            DuelLobbyEmptyRow(text: GomokuText.rankingLoading)
        }
    }

    private var reloadRow: some View {
        GomokuLobbyReloadRow(text: GomokuText.rankingLoadFailed, title: GomokuText.reloadRanking, help: "순위를 다시 불러와요") {
            Task { await store.loadRanking() }
        }
    }
}

// MARK: - 로비 시트(0.4.7)

/// 판돈 시트 — [도전]을 누르면 창 머리 바로 아래로 내려온다(인계 §5-1 · 옛 가운데 작은 창 `GomokuStakePrompt` 자리).
///
/// v0.3.30 흐름 그대로: 시트는 **아무 판돈도 안 골라진 채** 열린다(지난번 판돈 `store.selectedStake` 로 강조하지 않는다) ·
/// 판돈 칸은 **고르기만** 한다(한 번 더 누르면 해제 — `GomokuStakeSelection.toggled`) · 고른 뒤의 확인 단추 '[N 걸고 도전하기]'를
/// 눌러야 신청이 나간다. Esc · 바깥 클릭 · [취소]가 같은 문이고, 고른 뒤의 ↩ 는 확인이다. 판돈 칸은 서버 `stakes` 그대로
/// (0 이 있을 때만 맨 앞 '판돈 없이'). 루비가 모자란 칸은 흐리고 못 누르며 까닭 한 줄('루비가 모자라요')이 선다 — 잔액을 모르면(nil)
/// 막지 않는다(서버가 거절하면 그때 안내가 뜬다). 신청할 때 고른 값을 `store.selectedStake` 에 적는다(결과 화면 [다시 신청]이 쓴다).
/// **`Menu`·`Picker` 를 쓰지 않는다** — ImageRenderer 가 그 자리를 노란 상자로 그려 픽셀 검증이 눈이 먼다.
private struct GomokuStakeSheet: View {
    let store: GomokuStore
    let target: GomokuUser
    let scrolls: Bool
    let onClose: () -> Void

    /// 이 시트에서 고른 판돈. **시트가 뜰 때마다 새로 만들어진다**(`stakeTarget` 이 nil → 값으로 바뀌며 뷰가 새로 선다).
    @State private var selected: GomokuStake?

    init(store: GomokuStore, target: GomokuUser, initialSelection: GomokuStake?, scrolls: Bool, onClose: @escaping () -> Void) {
        self.store = store
        self.target = target
        self.scrolls = scrolls
        self.onClose = onClose
        _selected = State(initialValue: initialSelection)
    }

    /// 이 판돈을 걸 수 있는가. **잔액을 모르면(nil) 막지 않는다**.
    private func affordable(_ stake: GomokuStake) -> Bool {
        guard let balance = store.rubyBalance else { return true }
        return balance >= stake.rawValue
    }

    var body: some View {
        // 서버 stakes 그대로(0 = 판돈 없이, 그룹 개편 DU-04).
        let offered = store.offeredStakes
        DuelStakeSheet(
            title: DuelLobbyText.challengeTitle(target.displayName),
            options: offered.map { DuelStakeOption(stake: $0.rawValue, isAffordable: affordable($0)) },
            selection: Binding(
                // 루비가 모자란 칸은 **골라 둔 값이어도** 골라진 꼴로 안 그린다(시트가 떠 있는 동안 잔액이 줄 수 있다 — v0.3.30 그대로).
                get: { selected.flatMap { affordable($0) ? $0.rawValue : nil } },
                set: { tapped in
                    // 고르기만 한다 — 신청은 확인 단추가 보낸다. 같은 칸을 다시 누르면 해제.
                    guard let tapped, let stake = GomokuStake(rawValue: tapped) else { return }
                    withAnimation(.easeOut(duration: 0.15)) {
                        selected = GomokuStakeSelection.toggled(current: selected, tapped: stake)
                    }
                }
            ),
            // 판돈 없이를 골랐으면 '걸고 · 더 받아요'가 틀린 말이다(그룹 개편 DU-04).
            help: selected?.rawValue == 0 ? GomokuText.stakeFreeCaption : GomokuText.stakeCaption,
            summary: { GomokuText.stakePromptChosen($0) },
            confirmTitle: { stake in stake.map(GomokuText.challengeWithStake) ?? GomokuText.challenge },
            isConfirmEnabled: !store.isBusy,
            // 왜 못 누르는지를 **글자로도** 말한다 — 흐린 칸만으로는 이유를 알 수 없다.
            warning: offered.contains(where: { !affordable($0) }) ? GomokuText.stakeShortfall : nil,
            scrolls: scrolls,
            onCancel: onClose,
            onConfirm: { raw in
                guard let stake = GomokuStake(rawValue: raw), affordable(stake), !store.isBusy else { return }
                store.selectedStake = stake
                onClose()
                Task { await store.challenge(userID: target.id) }
            }
        )
    }
}

/// 규칙 시트 — 머리 책 단추에서(인계 §5-2). 0.4.6 규칙 덮개(`GomokuRulesOverlay`)의 내용 그대로에 로비에서 뺀 글
/// (머리 부제 '렌주룰 · 흑 선공 · 한 수 30초' · 상대 칸 안내 '근무 중이 아니어도 신청하고 받을 수 있어요')을 모았다.
/// 판 단계의 [규칙]은 판 화면 그대로 덮개다(판 화면은 0.4.7 범위 밖).
private struct GomokuRulesSheet: View {
    let scrolls: Bool
    let onClose: () -> Void

    /// 예시 판 한 변 — 시트 본문 폭 384 에 세 칸(116 × 3 + 18 × 2).
    static let exampleSide: CGFloat = 116

    var body: some View {
        DuelRulesSheet(title: GomokuText.rulesTitle, scrolls: scrolls, content: {
            DuelRulesHeading(text: GomokuText.subtitle)
            DuelRulesParagraph(text: GomokuText.lobbyCaption)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(GomokuRuleExample.ruleLines.enumerated()), id: \.offset) { index, line in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(index + 1)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(DuelLobbyTheme.accent)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(DuelLobbyTheme.accentTint))
                        Text(line)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DuelLobbyTheme.label2)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.bottom, 14)
            let rows = stride(from: 0, to: GomokuRuleExample.all.count, by: 3).map {
                Array(GomokuRuleExample.all[$0..<min($0 + 3, GomokuRuleExample.all.count)])
            }
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: 18) {
                        ForEach(row) { example in
                            GomokuRuleExampleTile(example: example, side: Self.exampleSide)
                        }
                    }
                }
            }
        }, onClose: onClose)
    }
}

/// 로비 [도전] 버튼의 활성 조건(순수 — 결정적 검증 지점).
///
/// **근무 여부를 보지 않는다**(v0.3.30). 서버 `gomoku_challenge`·`gomoku_respond` 가 근무 조건을 지웠으므로, 여기서
/// `user.isWorking` 을 요구하면 서버가 허락하는 신청을 화면이 막는다 — 서버만 풀고 이 줄이 남으면 초록인 채로 아무것도
/// 안 바뀌는 "두 겹 게이트"의 뷰 쪽 짝이다. 남는 조건은 **지금 신청이 성립할 수 없는 사정**뿐이다:
/// 상대가 오목을 아는 버전인가 · 상대가 대국 중이 아닌가 · 내가 보낸 신청이 이미 떠 있지 않은가 · 내가 대국 중이 아닌가 ·
/// 왕복이 진행 중이 아닌가. 근무 중인 사람을 목록 위로 올리는 **정렬**(`GomokuOpponentSection.rank`)은 보기 좋게 두는 용도로 남는다.
enum GomokuChallengeGate {
    @MainActor
    static func isEnabled(user: GomokuUser, store: GomokuStore) -> Bool {
        user.isCapable && !user.inMatch && store.outgoing == nil && store.match == nil && !store.isBusy
            // 〔GGL v2〕 같은 그룹이라 함께 못 하는 상대(서버 로비 `game_blocked` — 보는 사람 기준)에게는 신청하지 않는다.
            && !user.gameBlocked
    }
}

/// 관전 오른쪽 열의 받은 신청 칸 맨 아래 한 줄 — 내가 보낸 신청과 [취소](v0.3.29 · 0.4.7 부터 관전 화면만 쓴다).
private struct GomokuOutgoingLine: View {
    let store: GomokuStore
    let invite: GomokuInvite

    var body: some View {
        HStack(spacing: 7) {
            // 얼굴을 남긴다 — 센터 배지가 설 자리는 언제나 얼굴 모서리다(CheckAvatarView 규약).
            CheckAvatarView(name: invite.peer.displayName, userID: invite.peer.id,
                            avatarURL: invite.peer.avatarURL.flatMap(URL.init(string:)),
                            size: 20, center: invite.peer.center, characterHint: invite.peer.characterID)
            Text(GomokuText.outgoingTitle(name: invite.peer.displayName))
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 4)
            if DuelGroupText.showsRuby(stake: invite.stake) { RubyIcon(size: 11) }  // 판돈 없는 판(0)은 루비 그림 · 머리말 없이 이름만(그룹 개편 DU-04)
            Text(DuelGroupText.stakeAmount(invite.stake))
                .font(.caption2.weight(.bold))
                .monospacedDigit()
            GomokuCountdownText(expiresAt: invite.expiresAt, isLive: store.isWindowVisible)
            GomokuActionButton(title: GomokuText.cancel, style: .outline, height: 26,
                               isEnabled: !store.isBusy) {
                Task { await store.cancelChallenge() }
            }
            .checkTooltip("보낸 신청을 거둬요")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 관전 오른쪽 열의 받은 신청 카드 한 장(0.4.7 부터 관전 화면만 쓴다 — 로비는 `GomokuIncomingRow`). **받은 것만** 그린다 —
/// 내가 보낸 신청은 카드가 아니라 이 칸 맨 아래 한 줄(`GomokuOutgoingLine`)이다.
private struct GomokuInviteCard: View {
    let store: GomokuStore
    let invite: GomokuInvite

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                CheckAvatarView(name: invite.peer.displayName, userID: invite.peer.id,
                                avatarURL: invite.peer.avatarURL.flatMap(URL.init(string:)),
                                size: 32, center: invite.peer.center, characterHint: invite.peer.characterID)
                VStack(alignment: .leading, spacing: 3) {
                    Text(GomokuText.incomingTitle(name: invite.peer.displayName))
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    HStack(spacing: 4) {
                        if DuelGroupText.showsRuby(stake: invite.stake) {  // 판돈 없는 판(0)은 루비 그림 · 머리말 없이 이름만(그룹 개편 DU-04)
                            Text("판돈")
                            RubyIcon(size: 12)
                        }
                        Text(DuelGroupText.stakeAmount(invite.stake)).monospacedDigit()
                    }
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                }
                Spacer(minLength: 6)
                GomokuCountdownText(expiresAt: invite.expiresAt, isLive: store.isWindowVisible)
            }
            HStack(spacing: 8) {
                GomokuActionButton(title: GomokuText.accept, icon: "checkmark", height: 30, fullWidth: true,
                                   isEnabled: !store.isBusy) {
                    Task { await store.respond(inviteID: invite.id, accept: true) }
                }
                GomokuActionButton(title: GomokuText.decline, style: .outline, height: 30, fullWidth: true,
                                   isEnabled: !store.isBusy) {
                    Task { await store.respond(inviteID: invite.id, accept: false) }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(CheckTheme.accent.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(CheckTheme.accent.opacity(0.5), lineWidth: 1)
        )
    }
}

/// 신청 만료까지 남은 초 — **잎 뷰**. 창이 안 보이면 멈춘다.
struct GomokuCountdownText: View {
    let expiresAt: Date
    let isLive: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !isLive)) { context in
            Text(GomokuText.remaining(expiresAt.timeIntervalSince(context.date)))
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(CheckTheme.pending)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Capsule().fill(CheckTheme.pending.opacity(0.14)))
        }
    }
}

/// 팝오버 배너의 남은 초(v0.3.30) — **잎**이다. 초를 읽는 것은 이 뷰 안의 `GomokuCountdownText`(TimelineView)뿐이라
/// 매초 다시 그려지는 것은 이 캡슐 하나다(배너·팝오버 루트는 안 돈다).
///
/// 팝오버의 다른 초 단위 잎(`MenuClockLeaf`)은 스토어 시계(`menuClockNow`)를 읽는데, 그 시계를 미는 티커는 **근무 중이거나
/// 근무 중인 팀원이 있을 때만** 돈다(`stopTimerIfIdle`). 이 배너의 주인공은 근무 밖 사용자라 그 시계로는 초가 멈춘다 —
/// 그래서 창 시계(TimelineView)를 쓰고, 멈춤은 창의 활성 상태로 건다: 팝오버가 닫혀 창이 비활성이면 멈추고, 다시 열려
/// 키를 얻으면 이 환경값이 바뀌어 곧바로 다시 돈다(MenuClockLeaf 가 재오픈을 아는 것과 같은 창 사건).
struct GomokuInviteBannerCountdown: View {
    let invite: GomokuInvite
    @Environment(\.controlActiveState) private var controlActiveState

    var body: some View {
        GomokuCountdownText(expiresAt: invite.expiresAt, isLive: controlActiveState != .inactive)
    }
}

private struct GomokuNoticeLine: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(CheckTheme.pending)
            Text(text)
                .font(.caption.weight(.semibold))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CheckTheme.pending.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CheckTheme.pending.opacity(0.35), lineWidth: 1))
    }
}

// MARK: - 대국: 판

private struct GomokuPlayBoard: View {
    let store: GomokuStore
    let match: GomokuMatchState
    let forbidden: [GomokuPoint: GomokuForbiddenReason]
    @Binding var hovered: GomokuPoint?

    private var geometry: GomokuBoardGeometry { GomokuBoardGeometry(side: GomokuWindowLayout.boardSide) }

    private var canPlace: Bool {
        !match.isFinished && match.turn == match.myColor && !store.isBusy
    }

    private var preview: GomokuPreviewStone? {
        guard canPlace, let hovered, match.board[hovered] == nil, forbidden[hovered] == nil else { return nil }
        return GomokuPreviewStone(point: hovered, color: match.myColor)
    }

    var body: some View {
        let g = geometry
        GomokuBoardView(board: match.board, geometry: g, lastMove: match.lastMove, forbidden: forbidden,
                        autoPoints: match.autoPoints, preview: preview, stoneSkins: match.stoneSkins)
            // 내 차례 마지막 3초 — 판 안쪽 가장자리가 빨갛게 빛난다(0.3.51). 시계는 이 잎만 읽는다(판 그림·이 판 뷰는 5Hz 로 안 다시 그려진다).
            // 툴팁 자리들보다 **먼저**(아래 겹에) 깐다. 입력을 안 받고(allowsHitTesting false) 보이스오버에도 없다 — 호버·탭·툴팁은 그대로다.
            .overlay { GomokuBoardTimeWarning(store: store) }
            .overlay(alignment: .topLeading) {
                // 금수 X 마다 투명한 호버 자리 + 이유 툴팁. 이유는 오른쪽 상태줄에도 글자로 뜬다.
                ForEach(forbidden.keys.sorted(by: { ($0.y, $0.x) < ($1.y, $1.x) }), id: \.self) { point in
                    Color.clear
                        .frame(width: g.cell, height: g.cell)
                        .contentShape(Rectangle())
                        .checkTooltip(GomokuText.forbiddenTooltip(forbidden[point] ?? .doubleThree))
                        .position(g.location(of: point))
                }
            }
            .overlay(alignment: .topLeading) {
                // 자동으로 놓인 돌마다 투명한 호버 자리 + 설명 툴팁(금수 X 와 같은 수법).
                // **툴팁에만 두지 않는다** — 같은 사실이 오른쪽 상태줄에도 글자로 선다(렌더 검증은 툴팁을 못 본다).
                ForEach(match.autoPoints.sorted(by: { ($0.y, $0.x) < ($1.y, $1.x) }), id: \.self) { point in
                    Color.clear
                        .frame(width: g.cell, height: g.cell)
                        .contentShape(Rectangle())
                        .checkTooltip(GomokuNoticeText.autoPlacedStone)
                        .position(g.location(of: point))
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location): hovered = g.point(at: location)
                case .ended: hovered = nil
                }
            }
            .gesture(
                SpatialTapGesture().onEnded { value in
                    // **조용해도 되는 길은 이 하나뿐이다** — 격자 바깥은 거절이 아니라 빈 곳을 누른 것이다.
                    guard let point = g.point(at: value.location) else { return }
                    // 금수 자리는 호버 이유가 1순위로 서도록 그 자리를 짚어 둔다(상태줄이 danger 색으로 말한다).
                    // 되돌아가지는 않는다 — 스토어가 같은 사유를 진단 줄로도 남기고, 서버에는 안 보낸다.
                    if forbidden[point] != nil { hovered = point }
                    // 나머지 거절(내 차례 아님 · 보내는 중 · 이미 놓인 자리 · 끝난 판 · 로그인 풀림)은
                    // **스토어 한 곳**이 문구와 진단 줄을 남긴다. 여기서 미리 걸러 조용히 삼키지 않는다 —
                    // 뭉쳐 둔 무음 guard 하나가 "눌렀는데 아무 반응이 없다"의 원인이었다(0.3.27).
                    // 가드를 푼 것이 아니다: `place(_:)` 가 같은 조건을 **먼저** 보고 서버로는 안 나간다.
                    // 누른 순간 **이 화면이 그린 판**을 함께 넘긴다 — 스토어 판과 다르면 로그 한 줄(`tap diverged`)만 남는다.
                    let seen = GomokuSeenTurn(match)
                    Task { await store.place(point, seen: seen) }
                }
            )
            // 보이스오버: 판 전체를 한 요소로 읽는다(교차점별 요소·착수 동작은 아직 없다 — 둘 곳은 마우스로 고른다).
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(GomokuText.boardAccessibility(match, forbiddenCount: forbidden.count))
    }
}

/// 내 차례 마지막 3초의 판 테두리 빛(0.3.51) — **잎 뷰**. 판정·세기·그림은 코어 `GomokuTurnWarning` 한 곳이고(폰과 한 벌),
/// 여기는 시계를 읽어 넘기기만 한다. 남은 초는 차례 링과 같은 `remainingSeconds(now:)` 다(서버 마감 · 기기 시계 보정).
///
/// 상대 차례·AI 차례·멈춘 AI 시계·끝난 판에서는 꺼진다(`watchesMyClock` — 마감이 없거나 내 것이 아니다). 그때와 창이 안 보일 때는
/// TimelineView 도 멈춘다. **멈춘 TimelineView 는 마지막 그림을 들고 있으므로** 켜짐 판정을 본문에서 한 번 더 한다 — 내 차례 0초에
/// 빛나던 판이 상대 차례로 넘어가 시계가 멈춰도 빛이 남지 않는다.
private struct GomokuBoardTimeWarning: View {
    let store: GomokuStore

    var body: some View {
        let watches = GomokuTurnWarning.watchesMyClock(store.match)
        TimelineView(.animation(minimumInterval: 0.2, paused: !store.isWindowVisible || !watches)) { context in
            let remaining = GomokuTurnWarning.watchesMyClock(store.match) ? store.remainingSeconds(now: context.date) : nil
            if GomokuTurnWarning.isActive(remaining: remaining) {
                let intensity = GomokuTurnWarning.intensity(remaining: remaining)
                Canvas { canvas, size in
                    GomokuTurnWarning.drawEdgeGlow(into: &canvas, side: min(size.width, size.height), intensity: intensity)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - 대국: 오른쪽 열

/// [기권] 누름을 받을지 가르는 규칙(순수 — 결정적 검증 지점, v0.3.30).
///
/// **왜 있나(2026-09-17 재현):** 로비 받은 신청의 [수락] 아래쪽 가장자리(창 위 기준 y 648~652)와 대국 화면 [기권]
/// (y 646~680)이 같은 자리였다. [수락]을 두 번 누르면(더블클릭의 두 번째 누름) 그 사이 판이 열려 **두 번째 누름이
/// [기권]에 떨어졌다** — 사용자는 판에 들어오자마자 "기권하기 · 계속 두기"가 떠 있는 것으로 보았다. 실제 창
/// 하네스에서 같은 좌표 두 번 누름으로 재현했다. 오른쪽 열이 572pt 로 넓어진 뒤로는 겹치는 폭이 더 넓다.
/// 그래서 **화면이 나타난 직후의 누름은 사용자가 이 화면을 보고 누른 것이 아니다**로 본다.
enum GomokuResignGuard {
    /// 대국 화면이 나타난 뒤(판이 바뀐 뒤) 이 시간 안의 [기권] 누름은 무시한다. 더블클릭 간격(시스템 기본 0.5초)을
    /// 넉넉히 덮고, 판을 보고 기권을 결심하는 사람에게는 느껴지지 않는 값이다.
    static let armDelay: TimeInterval = 1.0
    /// 확인이 이 시간 동안 아무 선택 없이 서 있으면 스스로 접는다 — 확인이 판 내내 남아 있으면 다음 누름 하나가 곧 기권이다.
    static let confirmTimeout: TimeInterval = 6

    /// 이 누름을 받는가. `shownAt` 을 모르면(화면이 아직 나타났다고 기록되지 않았으면) 받는다 — 버튼이 영영 죽는 쪽이 더 나쁘다.
    static func acceptsTap(shownAt: Date?, now: Date) -> Bool {
        guard let shownAt else { return true }
        return now.timeIntervalSince(shownAt) >= armDelay
    }

    /// 누름 판정이 읽는 시계. 앱은 언제나 실제 시각이고, 창 하네스 시험만 시각을 밀어 1초를 기다리지 않는다.
    @MainActor static var clock: () -> Date = { Date() }

    #if DEBUG
    /// 창 하네스 시험 전용: [기권] 누름이 확인을 **실제로 연** 횟수. 확인은 뷰의 `@State` 라 밖에서 못 읽는다.
    @MainActor static var confirmOpensForTesting = 0
    #endif
}

/// 카드 말풍선 규칙(순수, v0.3.30). 그 사람의 **가장 최근 말 한 줄**을 보낸 시각부터 `visibleSeconds` 동안 띄운다.
enum GomokuSpeechBubbleRule {
    static let visibleSeconds: TimeInterval = 5

    /// 남은 표시 시간(초). 0 이하면 띄우지 않는다 — 창을 열었을 때 이미 지난 옛 말이 튀어나오지 않는다.
    /// 기기 시계 보정 오차로 보낸 시각이 "지금"보다 살짝 뒤면 전체 시간으로 자른다(더 오래 떠 있지 않게).
    static func remaining(sentAt: Date, now: Date) -> TimeInterval {
        min(visibleSeconds, visibleSeconds - now.timeIntervalSince(sentAt))
    }

    /// 카드에 띄울 후보. **내가 채팅을 껐으면 상대 말은 없다**(로그에도 안 보이는 말을 카드로 흘리지 않는다). 내 말은 띄운다.
    static func latest(in chat: [GomokuChatMessage], mine: Bool, isMuted: Bool) -> GomokuChatMessage? {
        if !mine && isMuted { return nil }
        return chat.last { $0.isMine == mine }
    }
}

private struct GomokuMatchSide: View {
    let store: GomokuStore
    let match: GomokuMatchState
    let me: GomokuPlayerFace
    let hoveredReason: GomokuForbiddenReason?
    @Binding var confirmResign: Bool
    /// 스냅샷 전용 확인 상태(부모의 `previewConfirmResign`). 앱은 false.
    let showsConfirmPreview: Bool
    /// 스냅샷 전용(부모의 `clipsOverflowInsteadOfScroll`) — 채팅 카드에 그대로 넘긴다.
    let rendersPlainText: Bool
    /// 스냅샷 전용 말풍선 시계(부모의 `previewBubbleNow`). 앱은 nil.
    let bubbleNow: Date?
    /// 신고·차단을 보내는 곳(창 루트의 `safety` — 채팅 카드에 그대로 넘긴다).
    let safety: WorkTimerStore?

    /// 이 화면(이 판)이 나타난 시각 — [기권] 누름 판정의 기준(`GomokuResignGuard`). 매초 읽지 않는다: 나타날 때 한 번 적는다.
    @State private var shownAt: Date?

    private var statusLine: (text: String, tint: Color) {
        if let hoveredReason { return (GomokuText.forbiddenStatus(hoveredReason), CheckTheme.danger) }
        if let notice = store.notice { return (notice, CheckTheme.pending) }
        if match.turn == match.myColor { return (GomokuText.myTurn, CheckTheme.working) }
        if isAI { return (GomokuText.aiThinking, CheckTheme.secondaryText) }
        return (GomokuText.opponentTurn, CheckTheme.secondaryText)
    }

    private var isConfirming: Bool { confirmResign || showsConfirmPreview }

    /// 이 판이 AI 판인가(docs/plan/gomoku-ai.md §5) — 판돈 칩·채팅 카드·기권 확인 문구·상대 카드가 갈린다.
    private var isAI: Bool { store.isAIMatch }

    var body: some View {
        BoardGameMatchSidebar {
            VStack(spacing: GomokuWindowLayout.matchSideSpacing) {
                GomokuPlayerCard(store: store, face: .of(match.opponent), color: match.myColor.opponent,
                                 isTurn: match.turn == match.myColor.opponent, isMe: false,
                                 bubble: GomokuSpeechBubbleRule.latest(in: store.chat, mine: false, isMuted: store.isMuted),
                                 bubbleNow: bubbleNow, isAI: isAI)
                    .frame(height: GomokuWindowLayout.playerCardHeight)
                GomokuPlayerCard(store: store, face: me, color: match.myColor,
                                 isTurn: match.turn == match.myColor, isMe: true,
                                 bubble: GomokuSpeechBubbleRule.latest(in: store.chat, mine: true, isMuted: store.isMuted),
                                 bubbleNow: bubbleNow)
                    .frame(height: GomokuWindowLayout.playerCardHeight)
            }
        } status: {
            // 판돈 칩 | 상태 상자 — 한 줄. 상태 상자에 줄이 붙으면(흑 패스 · 자동 착수 · 연속 경고) 이 줄만 아래로 자란다.
            HStack(alignment: .top, spacing: GomokuWindowLayout.matchSideSpacing) {
                Group {
                    if isAI { aiChip } else { stakeChip }
                }
                .frame(width: GomokuWindowLayout.stakeChipWidth)
                statusBox
            }
        } chat: {
            // 채팅 — 카드들과 [기권] 사이의 남는 높이 전부(v0.3.30 사용자 요구). AI 판은 그 자리에 안내 카드.
            if isAI {
                GomokuAIInfoCard(showsNoRecord: false)
            } else {
                GomokuChatCard(store: store, rendersPlainText: rendersPlainText, safety: safety)
            }
        } actions: {
            resignArea
        }
        .onAppear { shownAt = GomokuResignGuard.clock() }
        .onChange(of: match.id) { _, _ in
            shownAt = GomokuResignGuard.clock()
            confirmResign = false
        }
        // 창이 다시 떴다 — 다른 곳을 누르다 창이 앞으로 온 순간의 누름도 이 화면을 보고 누른 것이 아니다.
        .onChange(of: store.isWindowVisible) { _, visible in
            if visible { shownAt = GomokuResignGuard.clock() }
        }
        // 확인이 아무 선택 없이 오래 서 있으면 스스로 접는다.
        .task(id: confirmResign) {
            guard confirmResign else { return }
            try? await Task.sleep(for: .seconds(GomokuResignGuard.confirmTimeout))
            guard !Task.isCancelled else { return }
            confirmResign = false
        }
    }

    /// 판돈 칩 — 관전 화면과 **같은 뷰**(`GomokuStakeChip`)다(0.3.41). 모양을 두 벌 두면 한쪽이 언젠가 갈린다.
    private var stakeChip: some View { GomokuStakeChip(stake: match.stake) }

    /// AI 판의 판돈 칩 자리 — 걸린 루비가 없다는 것을 같은 모양의 칩으로 말한다.
    private var aiChip: some View {
        HStack(spacing: 6) {
            Image(systemName: "cpu")
                .foregroundStyle(CheckTheme.accent)
            Text(GomokuText.aiStakeChip(store.aiGame?.difficulty ?? store.aiDifficulty))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .font(.callout.weight(.semibold))
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }

    private var statusBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 6) {
                Text(statusLine.text)
                    .font(.headline)
                    .foregroundStyle(statusLine.tint)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                // 내 판을 보고 있는 사람 수(v0.3.65 — `gomoku__state` 의 한 칸). 0 이면 아무것도 안 그린다.
                WatcherCountChip(count: store.spectatorCount, height: 18)
            }
            if match.blackPassed {
                Text(GomokuText.blackPassed)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // 자동 착수(v0.3.28). 판 위 회색 점과 그 툴팁이 말하는 것을 **글자로도** 말한다 —
            // 툴팁은 픽셀을 안 만들어 렌더 검증이 못 보고, 사용자도 호버하기 전에는 모른다.
            if !match.autoPoints.isEmpty {
                Text(GomokuText.autoPlacedCount(match.autoPoints.count))
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // 한 번 더 놓치면 지는 순간에만 뜬다(문구가 임계값을 안다 — `autoStreakWarning`).
            if let warning = GomokuNoticeText.autoStreakWarning(store.myAutoStreak) {
                Text(warning)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(CheckTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        // 보이스오버: 상태줄(내 차례 · 금수 이유 · 안내)은 한 문장으로 읽힌다 — 금수 X 의 이유는 여기서 들린다.
        .accessibilityElement(children: .combine)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(statusLine.tint.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(statusLine.tint.opacity(0.35), lineWidth: 1))
    }

    @ViewBuilder
    private var resignArea: some View {
        if isConfirming {
            VStack(alignment: .leading, spacing: 6) {
                Text(isAI ? GomokuText.aiResignConfirm : GomokuText.resignConfirm)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.danger)
                HStack(spacing: 8) {
                    GomokuActionButton(title: GomokuText.resignNow, icon: "flag.fill", tint: CheckTheme.danger,
                                       height: 34, fullWidth: true, isEnabled: !store.isBusy) {
                        confirmResign = false
                        Task { await store.resign() }
                    }
                    // 스페이스·↩ 로 눌리지 않는다 — 키보드 탐색이 켜진 맥에서 채팅을 치려던 키가 기권이 되면 안 된다.
                    .focusable(false)
                    GomokuActionButton(title: GomokuText.keepPlaying, style: .outline, height: 34, fullWidth: true) {
                        confirmResign = false
                    }
                }
            }
        } else {
            GomokuActionButton(title: GomokuText.resign, icon: "flag", tint: CheckTheme.danger, style: .outline,
                               height: 34, fullWidth: true, isEnabled: !match.isFinished && !store.isBusy) {
                // 화면이 막 나타난 직후의 누름(로비 [수락] 더블클릭의 두 번째 누름)은 이 화면을 보고 누른 것이 아니다.
                guard GomokuResignGuard.acceptsTap(shownAt: shownAt, now: GomokuResignGuard.clock()) else { return }
                confirmResign = true
                #if DEBUG
                GomokuResignGuard.confirmOpensForTesting += 1
                #endif
            }
            .focusable(false)
            .checkTooltip("한 번 더 확인한 뒤 기권해요")
        }
    }
}

/// 두 사람 카드 한 장. **높이는 부모가 못 박는다**(`playerCardHeight`) — 말풍선이 떠도 열이 흔들리지 않는다.
///
/// 가로 자리는 언제나 같다: 초상 | 이름·돌(고정 폭) | 말풍선 자리(남는 폭) | 차례 링 자리(고정 폭, 차례가 아니면 비어 있다).
/// 링 자리를 비워 두는 이유 — 차례가 넘어갈 때마다 말풍선 폭이 바뀌면 떠 있던 말이 줄바꿈을 다시 해 출렁인다.
private struct GomokuPlayerCard: View {
    let store: GomokuStore
    let face: GomokuPlayerFace
    let color: GomokuColor
    let isTurn: Bool
    let isMe: Bool
    /// 이 사람의 가장 최근 말(없으면 nil). 띄울지 말지는 말풍선 잎 뷰가 시각으로 정한다.
    let bubble: GomokuChatMessage?
    /// 스냅샷 전용 시계. 앱은 nil.
    let bubbleNow: Date?
    /// AI 상대 카드(docs/plan/gomoku-ai.md §5) — 캐릭터 대신 `cpu` 기호, 차례 링 대신 "생각 중". **맨 끝 · 기본값** 이라
    /// 1:1 호출부는 그대로다.
    var isAI: Bool = false
    /// 관전 카드(0.3.41)의 차례 마감. 있으면 링이 스토어의 내 판 마감(`remainingSeconds`) 대신 **이 시각**을 센다 —
    /// 관전 중 `store.match` 는 nil 이라 스토어 링은 0초에 빨갛게 선다. 대국 호출부는 nil(기본값)이라 그대로다.
    var deadline: Date? = nil

    static let portraitSize = BoardGameLayout.portraitSize
    static let nameColumnWidth = BoardGameLayout.nameColumnWidth
    static let clockSize = BoardGameLayout.clockSize

    var body: some View {
        BoardGamePlayerCard(name: face.name, stoneColor: color == .black ? .black : .white,
                            stoneText: GomokuText.stoneName(color), isTurn: isTurn, isMe: isMe) {
            Group {
                if isAI {
                    GomokuAIPortrait()
                } else {
                    CharacterPortrait(characterID: face.characterID)
                }
            }
                .frame(width: Self.portraitSize, height: Self.portraitSize)
                // 이 카드에서 '얼굴'은 아바타가 아니라 캐릭터 초상이다 — 센터 배지는 아바타와 **같은 자리**
                // (오른쪽 아래 모서리)에 얹는다. overlay 라 카드 폭·높이는 1pt 도 안 움직인다.
                .overlay(alignment: .bottomTrailing) {
                    if let center = face.center { CenterCornerBadge(label: center, avatarSize: Self.portraitSize) }
                }
        } message: {
            GomokuSpeechBubbleSlot(message: bubble, isMine: isMe, previewNow: bubbleNow)
        } clock: {
            // AI 차례에는 시계가 없다(마감이 없어 링이 0초로 빨갛게 선다) — "생각 중" 표시가 그 자리에 선다.
            if isAI {
                GomokuAIThinkingMark()
            } else if let deadline {
                GomokuWatchClock(deadline: deadline, isLive: store.isWindowVisible)
            } else {
                GomokuTurnClock(store: store)
            }
        }
    }
}

/// 카드 안 말풍선 자리 — **잎 뷰**(v0.3.30). 부모는 시계를 읽지 않는다: 켜고 끄는 일은 이 뷰의 `.task` 가
/// 메시지 하나당 한 번 잠들었다 깨는 것으로 한다(초마다 다시 그리지 않는다).
///
/// 앱 갈래: 새 말(seq)이 오면 남은 표시 시간을 계산해 켜고, 그만큼 잔 뒤 끈다. 새 말이 또 오면 `.task(id:)` 가
/// 앞 잠을 취소하고 다시 잰다. 창이 내려가 있어도 뷰는 살아 있어 제시간에 꺼진다.
/// 스냅샷 갈래(`previewNow`): ImageRenderer 는 `.task` 를 안 돌리므로 주어진 시각으로 그 자리에서 판정한다.
private struct GomokuSpeechBubbleSlot: View {
    let message: GomokuChatMessage?
    let isMine: Bool
    let previewNow: Date?

    /// 지금 떠 있는 말의 seq(앱 갈래).
    @State private var shownSeq: Int?

    private var visibleMessage: GomokuChatMessage? {
        guard let message else { return nil }
        if let previewNow {
            return GomokuSpeechBubbleRule.remaining(sentAt: message.sentAt, now: previewNow) > 0 ? message : nil
        }
        return shownSeq == message.seq ? message : nil
    }

    var body: some View {
        ZStack(alignment: .leading) {
            if let visible = visibleMessage {
                GomokuSpeechBubble(text: visible.body, isMine: isMine)
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .leading)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .task(id: message?.seq) {
            guard previewNow == nil else { return }
            guard let message else {
                if shownSeq != nil { withAnimation(.easeOut(duration: 0.18)) { shownSeq = nil } }
                return
            }
            let remaining = GomokuSpeechBubbleRule.remaining(sentAt: message.sentAt, now: Date())
            guard remaining > 0 else {
                if shownSeq != nil { withAnimation(.easeOut(duration: 0.18)) { shownSeq = nil } }
                return
            }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { shownSeq = message.seq }
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { shownSeq = nil }
        }
    }
}

/// 말풍선 그림 한 장. 꼬리는 **왼쪽**(이름·초상 쪽)을 가리킨다. 색은 대화 로그의 내 말/상대 말과 같다
/// (`GomokuChatBubble` — 내 것 accent, 받은 것 흰색 10%). 받은 말은 카드 바탕 위에서 너무 흐려 테두리를 한 겹 더한다.
private struct GomokuSpeechBubble: View {
    let text: String
    let isMine: Bool

    static let tailSize = CGSize(width: 7, height: 12)

    private var fill: Color { isMine ? CheckTheme.accent.opacity(0.85) : Color.white.opacity(0.10) }

    var body: some View {
        Text(text)
            .font(.callout.weight(.medium))
            .foregroundStyle(isMine ? Color.white : CheckTheme.primaryText)
            .lineLimit(2)
            .truncationMode(.tail)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(GomokuSpeechBubbleShape(tail: Self.tailSize).fill(fill))
            .overlay(
                GomokuSpeechBubbleShape(tail: Self.tailSize)
                    .stroke(isMine ? Color.clear : CheckTheme.border, lineWidth: 1)
            )
            .padding(.leading, Self.tailSize.width)
            .accessibilityElement(children: .combine)
    }
}

/// 왼쪽 가운데에 꼬리가 달린 둥근 사각형. 꼬리는 틀 **밖**(왼쪽 `tail.width`)으로 나간다 — 부모가 그만큼 비워 둔다.
private struct GomokuSpeechBubbleShape: Shape {
    let tail: CGSize
    var cornerRadius: CGFloat = 10

    func path(in rect: CGRect) -> Path {
        var path = Path(roundedRect: rect, cornerRadius: min(cornerRadius, rect.height / 2), style: .continuous)
        let midY = rect.midY
        var tailPath = Path()
        tailPath.move(to: CGPoint(x: rect.minX + 1, y: midY - tail.height / 2))
        tailPath.addLine(to: CGPoint(x: rect.minX - tail.width, y: midY))
        tailPath.addLine(to: CGPoint(x: rect.minX + 1, y: midY + tail.height / 2))
        tailPath.closeSubpath()
        path.addPath(tailPath)
        return path
    }
}

/// 차례인 사람의 30초 링 — **잎 뷰**. 남은 시간은 스토어가 서버 마감으로 계산한다(`remainingSeconds(now:)`).
struct GomokuTurnClock: View {
    let store: GomokuStore

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.2, paused: !store.isWindowVisible)) { context in
            let remaining = store.remainingSeconds(now: context.date) ?? 0
            GomokuClockRing(remaining: remaining)
        }
    }
}

/// 링 그림 한 장(남은 초 → 호 + 숫자 + 보이스오버). 대국 링(`GomokuTurnClock`)과 관전 링(`GomokuWatchClock`)이 **같은 그림**을
/// 쓴다(0.3.41) — 초를 읽는 일은 두 잎 뷰가 하고, 이 뷰는 받은 숫자만 그린다(시계를 읽지 않는다).
struct GomokuClockRing: View {
    let remaining: Double
    /// 0초에 쓸 색. 대국 링은 nil(≤5초 빨강 그대로 — 내 시간이 다 됐다는 신호가 맞다). 관전 링은 `CheckTheme.pending` — 마감이 지난 남의 판은
    /// 자동 착수 **대기**지 패배가 아닌데, 빨간 0초는 색만으로 "졌다"로 읽혔다(2026-09-30 반증: 상태 상자는 주황 "곧 자동으로 놓여요"였다).
    var overdueTint: Color? = nil

    var body: some View {
        let tint = (remaining <= 0 ? overdueTint : nil)
            ?? (remaining <= 5 ? CheckTheme.danger : (remaining <= 10 ? CheckTheme.pending : CheckTheme.working))
        BoardGameClockRing(remaining: remaining, duration: GomokuText.turnSeconds, tint: tint)
            .accessibilityLabel(GomokuText.clockAccessibility(remaining))
    }
}

// MARK: - 결과

/// 결과 카드(v0.3.30 — 오른쪽 열 위쪽, 아래는 채팅 카드). 결과를 **가로 한 장**으로 접었다: 아이콘 | 승패·이유·상대 | 루비 변화,
/// 그 아래 안내 한 줄과 두 버튼 한 줄. 세로로 쌓던 옛 카드(약 430pt)는 채팅 자리를 170pt 로 줄여 인사 한두 줄도 못 봤다.
private struct GomokuResultCard: View {
    let store: GomokuStore
    let match: GomokuMatchState

    /// AI 판 결과(docs/plan/gomoku-ai.md §5) — 루비 줄이 없고 [다시 두기]는 새 로컬 판이다.
    private var isAI: Bool { store.isAIMatch }

    private var delta: Int {
        if let rubyDelta = match.rubyDelta { return rubyDelta }
        switch match.outcome {
        // 서버 값이 없을 때의 대체값도 순이익이다(v0.3.54 수수료 — 스토어의 rubyDelta 와 같은 `DuelFee.winnerNet`).
        case .won?: return DuelFee.winnerNet(stake: match.stake)
        case .lost?: return -match.stake
        default: return 0
        }
    }

    private var tint: Color {
        switch match.outcome {
        case .won?: return CheckTheme.working
        case .lost?: return CheckTheme.danger
        default: return CheckTheme.offWork
        }
    }

    private var icon: String {
        switch match.outcome {
        case .won?: return "trophy.fill"
        case .lost?: return "flag.fill"
        default: return "equal.circle.fill"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: GomokuWindowLayout.matchSideSpacing) {
            HStack(alignment: .center, spacing: 16) {
                Image(systemName: icon)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 68, height: 68)
                    .background(Circle().fill(tint.opacity(0.16)))
                    .overlay(Circle().stroke(tint.opacity(0.45), lineWidth: 1))
                VStack(alignment: .leading, spacing: 6) {
                    Text(GomokuText.outcomeTitle(match.outcome))
                        .font(.system(size: 26, weight: .bold))
                    Text(isAI ? GomokuText.aiEndReason(match.endReason, outcome: match.outcome)
                              : GomokuText.endReason(match.endReason, outcome: match.outcome))
                        .font(.callout)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    if isAI {
                        // AI 판: 얼굴 대신 기호. 기록이 없다는 말은 아래 안내 카드가 한다(같은 화면에 두 번 쓰지 않는다).
                        HStack(spacing: 8) {
                            Image(systemName: "cpu")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(CheckTheme.accent)
                                .frame(width: 22, height: 22)
                            Text(GomokuText.aiOpponentLine)
                                .font(.caption)
                                .foregroundStyle(CheckTheme.secondaryText)
                                .lineLimit(1)
                        }
                    } else {
                        // 상대 아바타를 함께 그린다 — 이 줄이 결과 화면에서 상대를 말하는 유일한 자리라,
                        // 센터 배지가 설 얼굴이 여기 없으면 끝난 판에서만 소속이 사라진다.
                        HStack(spacing: 8) {
                            CheckAvatarView(name: match.opponent.displayName, userID: match.opponent.id,
                                            avatarURL: match.opponent.avatarURL.flatMap(URL.init(string:)),
                                            size: 22, center: match.opponent.center,
                                            characterHint: match.opponent.characterID)
                            Text("상대 · \(match.opponent.displayName)")
                                .font(.caption)
                                .foregroundStyle(CheckTheme.secondaryText)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 8)
                // AI 판은 루비가 걸리지 않는다(사용자 결정) — ±0 을 그리면 걸었다가 돌려받은 것처럼 읽힌다.
                // 판돈 없는 판(0, 그룹 개편 DU-04)도 같다.
                if !isAI, match.stake > 0 {
                    HStack(spacing: 8) {
                        RubyIcon(size: 26)
                        Text(GomokuText.rubyDelta(delta))
                            .font(.system(size: 28, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(delta > 0 ? CheckTheme.working : (delta < 0 ? CheckTheme.danger : CheckTheme.primaryText))
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(tint.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(tint.opacity(0.35), lineWidth: 1))

            if let notice = store.notice {
                GomokuNoticeLine(text: notice)
            }
            HStack(spacing: 10) {
                // 〔게임 스위치〕 서버가 끈 게임이면 '다시'(사람 · 컴퓨터 상대 모두)를 숨긴다(계약 §5 — 하던 판은 끝까지, 새 판은 없음).
                if store.isSwitchedOff {
                    EmptyView()
                } else if isAI {
                    GomokuActionButton(title: GomokuText.aiRematch, icon: "arrow.clockwise", height: 40, fullWidth: true) {
                        store.restartAIMatch()
                    }
                    .checkTooltip(GomokuText.aiRematchHelp)
                } else {
                    GomokuActionButton(title: GomokuText.rematch, icon: "arrow.clockwise", height: 40, fullWidth: true,
                                       isEnabled: !store.isBusy && store.outgoing == nil) {
                        Task { await store.rematch() }
                    }
                    .checkTooltip("같은 상대에게 \(match.stake)루비로 다시 신청해요")
                }
                GomokuActionButton(title: GomokuText.backToLobby, style: .outline, height: 40, fullWidth: true) {
                    store.backToLobby()
                }
            }
        }
    }
}

// MARK: - 대국 채팅 카드 (v0.3.28 · v0.3.30 오른쪽 열 안으로)

/// 대국·결과 화면 오른쪽 열의 채팅 카드. 위에서부터 **머리글 · 대화 로그 · 빠른 문구 여덟 · 입력 줄**이다.
/// v0.3.30 에 세 번째 열(220pt)에서 오른쪽 열 안(카드와 [기권] 사이, 572pt)으로 옮겼다 — 넓어진 폭에 맞춰
/// 빠른 문구는 4열 × 2줄, 입력칸과 [보내기]는 가로 한 줄이다. 높이는 부모가 준 남는 높이 전부를 쓴다.
///
/// 음소거는 내 화면 설정이 아니라 **서버가 아는 판 상태**라, 내가 끄면 상대 화면에도 그 사실이 뜬다
/// (사용자 요구: "끄면 상대에게 티가 나게"). 그래서 토글은 머리글에 있고, 세 가지 사정을
/// **조건이 참인 동안 계속** 말한다: 내가 껐다 / 상대가 껐다 / 상대가 옛 버전이라 못 받는다.
private struct GomokuChatCard: View {
    let store: GomokuStore
    /// 스냅샷 전용(부모의 `clipsOverflowInsteadOfScroll`): 로그를 ScrollView 대신 클립으로, 입력칸을
    /// AppKit 뷰 대신 글자로 그린다. **앱은 언제나 false** — 진짜 `CheckTextEditor` 가 선다.
    let rendersPlainText: Bool
    /// 신고·차단을 보내는 곳(v0.3.34). nil 이면 ··· 가 서지 않는다(오목 스토어만으로 그리는 렌더 테스트).
    var safety: WorkTimerStore? = nil

    /// 카드 안 칸 사이 간격. 좁은 세로 예산(가장 꽉 찬 대국 화면 245pt)에서 로그 두 줄을 지키는 값이다.
    static let spacing: CGFloat = 8

    /// ··· 가 신고·차단할 상대. **사람과 두는 판**일 때만 있다(`GomokuChatSafetyRule` — AI 판에는 신고할 사람이 없다).
    private var safetyTarget: BlockReportTarget? {
        guard safety != nil else { return nil }
        return GomokuChatSafetyRule.target(for: store)
    }

    var body: some View {
        BoardGameChatCard {
            header
            log
            GomokuQuickPhraseGrid(store: store)
            // 신고·차단 결과 한 줄(되돌림 실패 · 신고 접수) — 이 창에서 연 것만. **성공만 초록**(메시지 결과 줄과 같은 규약).
            if let notice = safety?.blockReportNotice(on: .gomoku) {
                Text(notice.text)
                    .font(.system(size: 9.5))
                    .foregroundStyle(notice.isError ? CheckTheme.pending : CheckTheme.working)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // 신고·차단 덮개가 이 창을 덮고 있으면 입력칸과 [보내기](⌘↩ 포함)를 막는다(v0.3.34 수리 — 그 뷰의 `isCovered` 주석).
            GomokuChatComposer(store: store, rendersPlainText: rendersPlainText,
                               isCovered: safety?.blockReportSheet(on: .gomoku) != nil)
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Text(GomokuText.chatTitle)
                .font(.subheadline.weight(.bold))
            Spacer(minLength: 4)
            GomokuActionButton(
                title: store.isMuted ? GomokuText.chatUnmute : GomokuText.chatMute,
                icon: store.isMuted ? "bell.slash.fill" : "bell.fill",
                style: store.isMuted ? .filled : .outline,
                height: 24,
                isEnabled: !store.isSendingChat
            ) {
                store.setChatMuted(!store.isMuted)
            }
            .checkTooltip(store.isMuted ? GomokuText.chatUnmuteHelp : GomokuText.chatMuteHelp)
            // ··· → [신고하기] · [차단하기](v0.3.34). 음소거가 ①거르기라면 이 둘은 ②신고 · ③차단이다(폰 서랍과 같은 차림).
            // 신고 대상은 **사람**이다 — 대국 채팅 줄은 1:1 메시지와 다른 표라 그 id 를 싣지 않는다. 시트를 열 뿐이다.
            if let safety, let target = safetyTarget {
                BlockReportMoreButton { item in
                    switch item {
                    case .report: safety.openReport(target, surface: .gomoku)
                    case .block: safety.openBlockConfirm(target, surface: .gomoku)
                    }
                }
            }
        }
    }

    /// 대화 로그(오래된 것 → 최신, 아래로 쌓인다). **두 갈래가 같은 끝을 그린다 — 맨 아래(최신)다.**
    ///
    /// 정본은 `MessageConversationView`(CheckMessageView.swift) 이고 규칙을 그대로 가져왔다: 클립 갈래는
    /// `overlay(alignment: .bottom)`, 스크롤 갈래는 `ScrollViewReader` + 바닥 앵커 + `.defaultScrollAnchor(.bottom)`.
    /// **두 그림이 다르면 스냅샷으로 아무것도 확인할 수 없다** — 실제로 스냅샷은 최신을 보여 주는데 앱만
    /// 맨 위에 멈춰 있어서(앵커가 하나도 없었다) 사용자가 매번 손으로 내려야 했고, 렌더 검증은 전부 초록이었다.
    ///
    /// 맨 아래로 보내는 계기 셋(처음 열 때 · 판이 바뀔 때 · 새 말이 올 때)을 **한 함수로 모은** 이유도 정본과 같다:
    /// 세 자리가 갈리면 그중 하나만 고쳐지는 날이 온다.
    ///
    /// **`minHeight: 0` 을 빠뜨리지 마라** — 없으면 이 틀이 말풍선들의 자연 높이를 그대로 보고해
    /// 카드가 608pt 본문을 뚫고 창 밖으로 자란다(상대 목록이 겪은 그것). 스냅샷 경로가 `ScrollView` 를
    /// 안 쓰는 이유도 같다: ImageRenderer 는 ScrollView 안을 못 그린다.
    private var log: some View {
        Group {
            if store.isMuted {
                // 내가 껐다 — 대화 자리에 그 사실만 선다(껐다는 걸 잊고 "왜 조용하지"가 되지 않게).
                centered(GomokuNoticeText.chatMutedByMe)
            } else if store.chat.isEmpty {
                centered(GomokuText.chatEmpty)
            } else if rendersPlainText {
                // 스냅샷 전용. **아래쪽이 최신이므로 위를 자른다** — 틀 크기가 말풍선 높이에 끌려가지 않게
                // 빈 색을 깔고 그 위에 얹는다(정본과 같은 수법).
                Color.clear
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .bottom) { bubbles.fixedSize(horizontal: false, vertical: true) }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        bubbles
                        // 마지막 말풍선 id 를 앵커로 쓰지 않는 이유는 그 뒤의 아래 여백까지 보이게 하기 위해서다.
                        Color.clear.frame(height: 1).id(Self.bottomAnchorID)
                    }
                    .scrollIndicators(.automatic)
                    // 내용이 틀보다 짧아도 **아래에 붙인다** — 메신저의 기본 감각이고, 클립 갈래와 같은 그림이 되는 값이다.
                    .defaultScrollAnchor(.bottom)
                    .onAppear { scrollToBottom(proxy, animated: false) }
                    .onChange(of: store.match?.id) { _, _ in scrollToBottom(proxy, animated: false) }
                    .onChange(of: store.chat.last?.seq) { _, _ in scrollToBottom(proxy, animated: true) }
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .bottom)
        .clipped()
    }

    /// 맨 아래로 보낼 앵커. 판이 바뀌어도 같은 id 를 쓴다(앵커는 자리이지 내용이 아니다).
    private static let bottomAnchorID = "gomoku-chat-bottom"

    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool) {
        guard animated else {
            proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
            return
        }
        withAnimation(.easeOut(duration: 0.18)) {
            proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
        }
    }

    private func centered(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(CheckTheme.secondaryText)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private var bubbles: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(store.chat) { message in
                GomokuChatBubble(message: message)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 말풍선 하나. 내 것은 accent 배경·오른쪽, 받은 것은 흰색 10% 배경·왼쪽(`CheckMessageView` 와 같은 관례).
private struct GomokuChatBubble: View {
    let message: GomokuChatMessage

    /// 말풍선 **반대쪽** 최소 여백(pt). 폭은 프레임으로 못 박지 않는다 — 프레임을 박으면 짧은 말도 칸을 다 차지해
    /// 누가 한 말인지가 한눈에 안 보인다(`MessagePanelLayout.bubbleOppositeInset` 과 같은 수법).
    /// v0.3.30 에 칸이 220 → 548pt 로 넓어져 34 → 140 으로 키웠다: 긴 말도 칸의 3/4 을 안 넘어 좌우가 갈린다.
    static let oppositeInset: CGFloat = 140

    var body: some View {
        BoardGameChatBubble(body: message.body, isMine: message.isMine, oppositeInset: Self.oppositeInset,
                            accent: CheckTheme.accent, primaryText: CheckTheme.primaryText)
    }
}

/// 빠른 문구 여덟(4열 × 2줄 — v0.3.30, 넓어진 칸에서 세로를 아낀다). 누르면 곧바로 나간다 —
/// **쓰다 만 초안은 건드리지 않는다**(`sendQuick`).
private struct GomokuQuickPhraseGrid: View {
    let store: GomokuStore

    static let columns = 4
    static let chipHeight: CGFloat = 24
    static let gap: CGFloat = 5

    var body: some View {
        let groupMode = store.duelGroup.isGroupMode
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Self.gap), count: Self.columns),
                  spacing: Self.gap) {
            if groupMode {
                // 그룹 개편 DU-06: 서버 정본 문구(`duel_quick_phrases()` — 받기 전 · 함수 없음이면 여덟 문구 그대로). 코드 자리에 id.
                ForEach(store.duelGroup.quickPhrases) { phrase in
                    chip(phrase.text) { store.sendQuickPhrase(phrase) }
                }
            } else {
                // legacy: 지금 그대로(앱의 여덟 코드).
                ForEach(GomokuQuickPhrase.allCases, id: \.rawValue) { phrase in
                    chip(phrase.text) { store.sendQuick(phrase) }
                }
            }
        }
        // group 모드에 들어서면 문구 목록을 한 번 받는다(세션마다 한 번 — 받았으면 스토어가 다시 안 부른다).
        // id 는 Bool 하나라 그리기마다 바뀌지 않는다(.task·.id 고리 없음).
        .task(id: groupMode) {
            guard groupMode else { return }
            await store.refreshQuickPhrases()
        }
    }

    private func chip(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(CheckTheme.primaryText)
                .frame(maxWidth: .infinity)
                .frame(height: Self.chipHeight)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.white.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(store.isSendingChat)
    }
}

/// 입력칸 + 보내기. **정본은 `MessageComposerView`** 다 — 여기서 규칙을 새로 만들지 않는다:
///   · 위젯은 `CheckTextEditor`(`TextEditor`/`TextField` 는 ImageRenderer 가 노란 상자로 그린다),
///   · 전송 세 갈래(버튼 · ↩ · ⌘↩)가 전부 `CheckEditorSend.commitThenSend` 를 지나고(IME 마지막 음절 유실 방지),
///   · ⇧↩ 는 줄바꿈이다(`CheckEditorReturnKey.action`),
///   · placeholder 는 스토어 값이 아니라 **뷰에 그려진 것**으로 판정한다(`onRenderedEmptyChange` — 조합 중 겹침),
///   · 입력 시점 문자 필터를 만들지 않는다(조합 중인 한글이 씹힌다).
///
/// 커서를 가져오지 않는다(`focusesWhenShown` 기본 false) — 판을 보러 연 창에서 입력칸이 포커스를 훔치면
/// 사용자가 친 키가 돌 놓기 대신 채팅으로 간다.
private struct GomokuChatComposer: View {
    @Bindable var store: GomokuStore
    let rendersPlainText: Bool
    /// 신고·차단 덮개가 이 창을 덮고 있는가(v0.3.34 수리). 참인 동안 입력칸은 키를 받지 않고(쥐고 있던 포커스는 조합을 확정한 뒤
    /// 내려놓는다 — `CheckEditorTextView.acceptsInput`), 전송 세 갈래(버튼 · ↩ · ⌘↩)가 모두 닫힌다. **초안은 건드리지 않는다.**
    ///
    /// 왜: 덮개는 판 위에 얹힐 뿐이라 막지 않으면 가려진 이 칸이 첫 응답자로 남는다. 신고 설명인 줄 알고 친 글이 보이지 않는
    /// 채팅 초안에 쌓이고, ↩ · ⌘↩ 가 그 글(또는 써 두던 초안)을 **신고하려던 바로 그 사람에게** 채팅으로 보냈다(적대적 검토 2026-09-20).
    /// 덮개 위의 ↩ 는 채팅과 무관하다 — 자세히 칸을 누르고 있으면 그 칸의 줄바꿈이고, 아무 칸도 안 잡았으면 아무 일도 안 한다
    /// (덮개에는 기본 버튼이 없다: 차단은 파괴적 동작이라 ↩ 에 걸지 않는 것이 맥 관례이고, 신고는 사유를 고른 뒤 버튼으로 보낸다).
    var isCovered: Bool = false

    /// 지금 보낼 수 있는가 — 스토어의 판정에 **덮개**를 더한다. 버튼 · ↩ · ⌘↩ 가 모두 이 값 하나를 본다.
    private var canSendNow: Bool { !isCovered && store.canSendChatNow }

    /// 입력칸 높이(pt). 캡션 한 줄 13pt × 2줄 + 세로 여백 7×2 = 40(v0.3.30 가로 한 줄로 옮기며 44 → 40).
    static let editorHeight: CGFloat = 40
    /// [보내기] 폭 — 입력 줄 오른쪽 끝.
    static let sendWidth: CGFloat = 68
    /// 글자 수는 **상한 근처에서만** 보인다(할 일 목록 관례) — 100자 중 80자를 넘겨야 뜬다.
    static let counterFromRatio = 0.8

    /// 텍스트 뷰가 마지막으로 알린 "그려진 것이 비었나". nil = 아직 못 들었다(첫 그림 · 스냅샷 경로).
    @State private var editorRenderedEmpty: Bool?

    private var length: Int { store.chatDraftLength }
    private var isOverflowing: Bool { length > store.chatMaxLength }
    private var showsCounter: Bool { Double(length) >= Double(store.chatMaxLength) * Self.counterFromRatio }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            // 실패 한 줄(성공은 nil — 성공은 말이 뜨는 것으로 답한다).
            if let notice = store.chatNotice, !notice.isEmpty {
                statusLine(notice, tint: CheckTheme.pending)
            }
            // 아래 둘은 안내가 아니라 **상태 표시**다 — 조건이 참인 동안 계속 서 있다.
            if store.isOpponentMuted {
                statusLine(GomokuNoticeText.chatMutedByOpponent, tint: CheckTheme.pending)
            }
            if !store.opponentChatCapable {
                statusLine(GomokuNoticeText.chatOpponentOutdated, tint: CheckTheme.secondaryText)
            }
            // 그룹 개편 DU-06: group 모드는 빠른 문구만 — 입력 줄을 세우지 않고 안내 한 줄만 둔다(서버도 자유 본문을 거절한다).
            // 입력칸이 없으니 ↩ · ⌘↩ 전송 길도 함께 사라진다. 쓰다 만 초안은 건드리지 않는다.
            if store.duelGroup.isGroupMode {
                if store.chatNotice != DuelGroupText.quickPhrasesOnly {
                    statusLine(DuelGroupText.quickPhrasesOnly, tint: CheckTheme.secondaryText)
                }
            } else {
                inputRow
            }
        }
    }

    /// 입력 줄: 입력칸 | (상한 근처면) 글자 수 | [보내기] — **가로 한 줄**(v0.3.30). 줄 높이는 입력칸 높이 그대로라
    /// 글자 수가 떠도 카드가 자라지 않는다. legacy 만(group 모드는 위에서 안내 한 줄).
    private var inputRow: some View {
        HStack(alignment: .center, spacing: 8) {
            editor
            if showsCounter {
                Text("\(length)/\(store.chatMaxLength)")
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isOverflowing ? CheckTheme.danger : CheckTheme.secondaryText)
                    .fixedSize()
            }
            Button(action: send) {
                HStack(spacing: 4) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 10, weight: .bold))
                    Text(GomokuText.chatSend)
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(.white)
                .frame(width: Self.sendWidth, height: 32)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(CheckTheme.accent.opacity(canSendNow ? 1 : 0.35)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // 막힌 버튼은 ⌘↩ 지름길도 받지 않는다 — 덮개 위의 ⌘↩ 가 이 버튼을 누르던 길이 여기서 닫힌다.
            .disabled(!canSendNow)
            .keyboardShortcut(.return, modifiers: .command)
            .checkTooltip(GomokuText.chatSendHelp)
        }
    }

    private func statusLine(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5))
            .foregroundStyle(tint)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var editor: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(CheckTheme.fieldFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(isOverflowing ? CheckTheme.danger : CheckTheme.border, lineWidth: 1)
                )
            // placeholder 는 **뷰에 그려진 것**이 없을 때만(스토어 값으로 되돌리지 마라 — 조합 중 글자와 겹친다).
            if CheckEditorPlaceholder.isVisible(storeText: store.chatDraft, editorRenderedEmpty: editorRenderedEmpty) {
                Text(GomokuText.chatPlaceholder)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, CheckEditorMetrics.inset.width)
                    .padding(.vertical, CheckEditorMetrics.inset.height)
                    .allowsHitTesting(false)
            }
            if rendersPlainText {
                // 대체 경로의 padding 은 실물과 **같은 상수**여야 한다(숫자를 따로 적으면 스냅샷이 "맞다"고
                // 말하는 자리와 사용자가 보는 자리가 갈린다).
                Text(store.chatDraft)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.primaryText)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(.horizontal, CheckEditorMetrics.inset.width)
                    .padding(.vertical, CheckEditorMetrics.inset.height)
            } else {
                CheckTextEditor(
                    text: $store.chatDraft,
                    sendsOnReturn: true,
                    canSendNow: { canSendNow },
                    onSend: send,
                    onRenderedEmptyChange: { editorRenderedEmpty = $0 },
                    acceptsInput: !isCovered
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(height: Self.editorHeight, alignment: .topLeading)
    }

    /// 전송 문 — **세 갈래(버튼 · ⌘↩ · ↩)가 전부 이 하나를 지난다.** 확정이 먼저다(그 함수 주석).
    @MainActor
    private func send() {
        // 덮개가 덮고 있으면 어느 갈래로 와도 나가지 않는다(`isCovered` 주석 — 막는 곳을 이 문 하나에도 둔다).
        guard !isCovered else { return }
        CheckEditorSend.commitThenSend { store.sendChatDraft() }
    }
}

/// 대결이 시작된 뒤 흐른 시간(m:ss) — **잎 뷰**. 창이 안 보이면 멈춘다(`GomokuCountdownText` 와 같은 관례).
struct GomokuElapsedText: View {
    let startedAt: Date
    let isLive: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !isLive)) { context in
            Text(GomokuText.elapsed(context.date.timeIntervalSince(startedAt)))
                .font(.caption2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(CheckTheme.secondaryText)
        }
    }
}

// MARK: - 관전 (0.3.41)

/// 관전 오른쪽 열(572pt). 위에서부터 흑 카드 84 · 백 카드 84 · [판돈 칩 176 | 상태 상자] 44 · **남는 자리 322**(받은 신청 카드 ·
/// 보낸 신청 [취소] · 안내줄이 먼저, 관전 안내 카드가 나머지) · [나가기] 34. 항등식은 `GomokuWindowLayout.spectateInfoHeight`.
///
/// **첫 응답 전에는 색을 모른다(C15).** 로비 카드의 a/b 는 uuid 순서라 흑/백이 아니다 — `hasServerState` 전에는 얼굴 카드만
/// (돌 색 배지·차례 링 없이) 그리고, 색은 서버 `black`/`white` 로만 확정한다. 씨앗이 없는 판(목록에서 이미 빠진 판을 눌렀다)은 빈 얼굴 카드다.
/// **받은 신청·보낸 신청·안내줄은 관전 중에도 산다(C12).** 이 열이 로비 오른쪽 열을 덮으므로, 여기 없으면 60초 동안 신청을 거둘 길이 없다.
/// 수락하면 `applyState` → `match` 대입 → 관전이 내려가고 대국으로 간다.
/// 채팅 카드는 없다 — 관전은 판만이다(서버 응답에 채팅 키 자체가 없다).
private struct GomokuSpectateSide: View {
    let store: GomokuStore
    let watch: GomokuSpectateState

    /// 관전 쪽 받은 신청 카드 상한 — **보낸 신청 줄이 있으면 1, 없으면 로비와 같은 2**. 세로 예산(`spectateInfoHeight` 322)이 로비보다 좁아서
    /// 2장 + 보낸 줄 + 안내줄(≈370)이면 [취소]가 잘려 보낸 신청을 못 거둔다(C12 가 막으려던 바로 그것); 보낸 줄이 없으면 2장 + 안내줄(≈310)이 든다.
    /// 상수 1 로 두었더니 보낸 신청이 없을 때도 둘째 신청의 60초가 "외 1건" 뒤에서 거둘 길 없이 흘렀다(2026-09-30 반증, 스냅숏 spectate-crowded).
    /// 나머지는 "외 N건" — 전부 보려면 [나가기] 한 번이다.
    private var maxIncomingCards: Int { store.outgoing == nil ? 2 : 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: GomokuWindowLayout.matchSideSpacing) {
            playerSlot(.black, index: 0)
                .frame(height: GomokuWindowLayout.playerCardHeight)
            playerSlot(.white, index: 1)
                .frame(height: GomokuWindowLayout.playerCardHeight)

            // 판돈 칩 | 상태 상자 — 한 줄. 경고 줄(자동 착수 한 번 남음)이 붙으면 이 줄만 아래로 자란다(대국 화면과 같다).
            HStack(alignment: .top, spacing: GomokuWindowLayout.matchSideSpacing) {
                // 관전 칩은 접미사를 뗀다 — "이기면 +5" 는 대국자의 문장이다(관전자는 이겨도 얻는 것이 없다).
                GomokuStakeChip(stake: watch.stake, showsReward: false)
                    .frame(width: GomokuWindowLayout.stakeChipWidth)
                GomokuWatchStatusBox(watch: watch, lossStreak: store.autoAbandonStreak, isLive: store.isWindowVisible,
                                     watchers: store.spectatorCount)
            }
            .fixedSize(horizontal: false, vertical: true)

            // 남는 높이. 신청·안내가 **먼저**(내용만큼), 관전 안내 카드가 나머지(minHeight 0) — 순서가 뒤집히면 [취소]가 잘린다.
            VStack(alignment: .leading, spacing: GomokuWindowLayout.matchSideSpacing) {
                if let notice = store.notice {
                    GomokuNoticeLine(text: notice)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !store.visibleIncoming.isEmpty || store.outgoing != nil {
                    invites
                        .fixedSize(horizontal: false, vertical: true)
                }
                GomokuWatchInfoCard(watch: watch, isLive: store.isWindowVisible)
                    .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    // 자기 프레임 안에서만 그린다 — 신청 카드 두 장 + 안내줄이면 이 카드의 자리가 0 인데, 프레임은 0 이어도 본문은 제 크기로
                    // 그려져 위로 넘쳐 "외 N건" 줄을 덮었다(2026-09-30 스냅숏 spectate-crowded-free). 자리가 모자라면 윗부분만 보이고 없으면 안 보인다.
                    .clipped()
            }
            .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
            .clipped()

            // [나가기]는 `leaveWatch`(관전 해제 + 로비·받은함·순위 재조회)다. `stopWatching` 을 물리면 돌아온 로비가 낡은 목록이고,
            // 관전 중 막아 둔 받은함의 끝난 내 판 결과도 영영 안 선다.
            GomokuActionButton(title: GomokuText.leaveWatch, icon: "arrow.uturn.backward", style: .outline,
                               height: GomokuWindowLayout.spectateLeaveHeight, fullWidth: true) {
                store.leaveWatch()
            }
            .focusable(false)
            .checkTooltip(GomokuText.leaveWatchHelp)
        }
    }

    /// 카드 한 자리. 서버가 색을 말한 뒤에는 대국 화면과 같은 카드(차례 링은 관전 마감을 센다), 그 전에는 얼굴만.
    @ViewBuilder
    private func playerSlot(_ color: GomokuColor, index: Int) -> some View {
        if watch.hasServerState, let user = color == .black ? watch.black : watch.white {
            GomokuPlayerCard(store: store, face: .of(user), color: color,
                             isTurn: !watch.isFinished && watch.turn == color, isMe: false,
                             bubble: nil, bubbleNow: nil, deadline: watch.deadline)
        } else {
            let face = watch.faces.indices.contains(index) ? GomokuPlayerFace.of(watch.faces[index]) : nil
            GomokuSpectateFaceCard(face: face, caption: index == 0 ? GomokuText.watchLoading : nil)
        }
    }

    /// 로비 오른쪽 열의 받은·보낸 신청 칸과 **같은 부품**(`GomokuInviteCard` · `GomokuOutgoingLine`)이다 — 수락·거절·취소 문이 두 벌이 되지 않는다.
    private var invites: some View {
        let incoming = store.visibleIncoming
        return VStack(alignment: .leading, spacing: 8) {
            if !incoming.isEmpty {
                Text(GomokuText.incomingTitle).font(.subheadline.weight(.bold))
                ForEach(incoming.prefix(maxIncomingCards)) { invite in
                    GomokuInviteCard(store: store, invite: invite)
                }
                if incoming.count > maxIncomingCards {
                    Text(GomokuText.more(incoming.count - maxIncomingCards))
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                }
            }
            if let outgoing = store.outgoing {
                if !incoming.isEmpty { Divider().overlay(CheckTheme.border) }
                GomokuOutgoingLine(store: store, invite: outgoing)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .gomokuCard(padding: 12)
    }
}

/// 첫 응답 전의 얼굴 카드(C15) — 돌 색 배지도 차례 링도 없다(흑·백은 서버만 안다). 얼굴이 없으면(씨앗 없음) 빈 초상 자리.
/// 높이는 부모가 못 박는다(`playerCardHeight`) — 응답이 오면 같은 자리에 `GomokuPlayerCard` 가 선다.
private struct GomokuSpectateFaceCard: View {
    let face: GomokuPlayerFace?
    /// 초상 옆 둘째 줄(첫 카드에만 "판을 불러오고 있어요").
    let caption: String?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let face {
                    CharacterPortrait(characterID: face.characterID)
                } else {
                    Color.clear
                }
            }
            .frame(width: GomokuPlayerCard.portraitSize, height: GomokuPlayerCard.portraitSize)
            .overlay(alignment: .bottomTrailing) {
                if let center = face?.center { CenterCornerBadge(label: center, avatarSize: GomokuPlayerCard.portraitSize) }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.06)))
            VStack(alignment: .leading, spacing: 6) {
                Text(face?.name ?? "—")
                    .font(.callout.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let caption {
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
            }
            .frame(width: GomokuPlayerCard.nameColumnWidth, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(CheckTheme.panel.opacity(0.9)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }
}

/// 관전 상태 상자의 문구 판정(순수 — 결정적 검증 지점). 시각은 **잎 뷰가 TimelineView 의 `context.date` 로 넘긴다**(C19) —
/// 창 루트나 이 열의 본문이 `Date()` 를 읽으면 5Hz 로 창 전체가 다시 그려지고, 스토어 값에 기대면 마감이 지나도 문구가 영영 안 바뀐다
/// (관전자의 2초 폴은 같은 상태를 받아 "값이 바뀔 때만 대입"에 걸린다).
///
/// **마감이 지나도 "졌다"가 아니다.** 따라잡기(자동 착수)는 대국자 조회·매분 정리가 하고 관전자는 아무것도 쓰지 못한다 — 화면은
/// "곧 자동으로 놓여요"만 말하고 결과는 서버가 finished 를 준 뒤에만 말한다.
enum GomokuWatchStatusRule {
    enum Kind: Equatable {
        /// 첫 응답 전(색·차례를 모른다).
        case loading
        case turn(GomokuColor)
        /// 마감이 지났는데 아직 active — 자동 착수 대기.
        case overdue
        case ended
    }

    static func kind(for watch: GomokuSpectateState, now: Date) -> Kind {
        if watch.isFinished { return .ended }
        guard watch.hasServerState, let turn = watch.turn else { return .loading }
        if let deadline = watch.deadline, deadline <= now { return .overdue }
        return .turn(turn)
    }

    static func text(for watch: GomokuSpectateState, now: Date) -> String {
        switch kind(for: watch, now: now) {
        case .loading: return GomokuText.watchLoading
        case .turn(let color): return GomokuText.watchTurn(color)
        case .overdue: return GomokuText.watchAutoPending
        case .ended: return GomokuText.watchEnded(winnerName: winnerName(of: watch), reason: watch.endReason)
        }
    }

    /// 이긴 사람의 이름. 이긴 색은 있는데 사람 행이 없으면(프로필 삭제 등) 색 이름으로 — 무승부로 읽히면 안 된다.
    static func winnerName(of watch: GomokuSpectateState) -> String? {
        switch watch.winner {
        case .black?: return watch.black?.displayName ?? "흑"
        case .white?: return watch.white?.displayName ?? "백"
        case nil: return nil
        }
    }

    /// 자동 착수 연속이 **한 번 남은** 사람의 경고(끝난 판·첫 응답 전에는 없다). 둘 다면 흑부터 — 한 줄만 둔다.
    static func streakWarning(for watch: GomokuSpectateState, lossStreak: Int) -> String? {
        guard !watch.isFinished, watch.hasServerState else { return nil }
        if watch.blackAutoStreak == lossStreak - 1, let name = watch.black?.displayName {
            return GomokuText.watchStreakWarning(name: name)
        }
        if watch.whiteAutoStreak == lossStreak - 1, let name = watch.white?.displayName {
            return GomokuText.watchStreakWarning(name: name)
        }
        return nil
    }
}

/// 관전 상태 상자 — **잎 뷰**(TimelineView 1초). 문구·색을 `context.date` 로 고른다(`GomokuWatchStatusRule`). 마감이 있는 진행 중 판에서만
/// 초를 센다 — 끝난 판·첫 응답 전에는 시각이 문구를 바꾸지 않으므로 멈춘다. 창이 안 보이면 멈춘다(`isLive`).
private struct GomokuWatchStatusBox: View {
    let watch: GomokuSpectateState
    /// 자동 착수 패배 임계(스토어 `autoAbandonStreak`) — 경고는 임계 − 1 에서만 뜬다.
    let lossStreak: Int
    let isLive: Bool
    /// 나까지 포함해 이 판을 보고 있는 사람 수(v0.3.65 — `gomoku_watch_live` 의 한 칸). 0 이면 칩이 안 선다.
    var watchers: Int = 0

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !isLive || watch.isFinished || watch.deadline == nil)) { context in
            let kind = GomokuWatchStatusRule.kind(for: watch, now: context.date)
            let tint = Self.tint(kind)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 6) {
                    Text(GomokuWatchStatusRule.text(for: watch, now: context.date))
                        .font(.headline)
                        .foregroundStyle(tint)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    WatcherCountChip(count: watchers, height: 18)
                }
                if let warning = GomokuWatchStatusRule.streakWarning(for: watch, lossStreak: lossStreak) {
                    Text(warning)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: GomokuWindowLayout.spectateStatusMinHeight, alignment: .leading)
            // 보이스오버: 상태 상자는 한 문장으로 읽힌다(대국 상태줄과 같다).
            .accessibilityElement(children: .combine)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.10)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(tint.opacity(0.35), lineWidth: 1))
        }
    }

    /// 진행 중은 초록(대국의 "내 차례"와 같은 결), 마감 지남은 주황(대기), 끝은 청회색, 모름은 회색.
    private static func tint(_ kind: GomokuWatchStatusRule.Kind) -> Color {
        switch kind {
        case .loading: return CheckTheme.secondaryText
        case .turn: return CheckTheme.working
        case .overdue: return CheckTheme.pending
        case .ended: return CheckTheme.offWork
        }
    }
}

/// 관전 안내 카드(남는 자리). "관전 중" · 수 · 경과 · 대국자 채팅은 보이지 않는다는 말 · 자동 착수 개수.
/// ★ **관전자 수는 여기가 아니다**(v0.3.65). 그 숫자는 위 상태 상자의 `WatcherCountChip` 한 자리에만 선다 —
///   두 자리에 그리면 폴링마다 같은 숫자가 두 번 튀고, 한쪽만 고치는 날이 온다.
/// 경과는 잎(`GomokuElapsedText`)이 센다. 끝난 판은 경과를 멈춘 채 숨긴다(끝난 뒤 흐르는 시간은 아무 뜻도 없다).
private struct GomokuWatchInfoCard: View {
    let watch: GomokuSpectateState
    let isLive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "eye")
                    .foregroundStyle(CheckTheme.accent)
                Text(GomokuText.watching)
                    .font(.subheadline.weight(.bold))
                Spacer(minLength: 4)
                Text(GomokuText.watchMoves(watch.moveCount))
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(CheckTheme.secondaryText)
                if let startedAt = watch.startedAt, !watch.isFinished {
                    GomokuElapsedText(startedAt: startedAt, isLive: isLive)
                }
            }
            Text(GomokuText.watchNoChat)
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            // 판 위 회색 점이 말하는 것을 **글자로도**(툴팁은 픽셀을 안 만들고, 관전 판에는 호버 자리도 없다).
            if !watch.autoPoints.isEmpty {
                Text(GomokuText.autoPlacedCount(watch.autoPoints.count))
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .gomokuCard(padding: 12)
    }
}

/// 관전 카드의 차례 링 — **잎 뷰**. 마감 시각을 직접 받아 `context.date` 로 센다(스토어의 `remainingSeconds` 는 내 판만 안다 —
/// 관전 중 `match` 는 nil 이라 그 링은 0초에 빨갛게 선다). 그림은 대국 링과 같은 `GomokuClockRing`.
/// 마감이 지나면 0초에 멈춰 선다 — 패배가 아니다(상태 상자가 "곧 자동으로 놓여요"라고 말한다). 그래서 0초 색도 상태 상자와 같은 pending 이다 —
/// 대국 링의 ≤5초 빨강을 그대로 물려받으면 색만으로 패배로 읽힌다.
struct GomokuWatchClock: View {
    let deadline: Date
    let isLive: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.2, paused: !isLive)) { context in
            GomokuClockRing(remaining: max(0, deadline.timeIntervalSince(context.date)), overdueTint: CheckTheme.pending)
        }
    }
}

/// 판돈 칩(대국·관전 공용, 0.3.41). 판돈을 모르면(관전 첫 응답 전) "—".
/// `showsReward` 가 참일 때만 "이기면 +판돈"(순수익 — 결과 카드의 +판돈과 같은 눈금)을 붙인다. 기본이 참이라 대국 호출부는 그대로다.
struct GomokuStakeChip: View {
    let stake: Int?
    /// 접미사를 붙이는가. **관전만 false** — 관전자는 이겨도 한 푼도 얻지 못해 그 문장에 주어가 없다.
    var showsReward: Bool = true

    /// 칩이 그릴 글자(순수). 뷰에서 떼어 두어야 테스트가 값으로 되묻는다 — 픽셀로만 재면 감지기가 약하다.
    static func text(stake: Int?, showsReward: Bool) -> String {
        guard let stake else { return GomokuText.stakeUnknown }
        return showsReward ? GomokuText.stakeLine(stake) : GomokuText.watchStakeLine(stake)
    }

    var body: some View {
        HStack(spacing: 6) {
            if DuelGroupText.showsRuby(stake: stake) {  // 판돈 없는 판(0)은 루비 그림 · 머리말 없이 이름만(그룹 개편 DU-04)
                Text(GomokuText.stakeTitle)
                    .foregroundStyle(CheckTheme.secondaryText)
                RubyIcon(size: 16)
            }
            Text(Self.text(stake: stake, showsReward: showsReward))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .font(.callout.weight(.semibold))
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }
}

// MARK: - 규칙 보기

/// 규칙 보기의 예시 국면. **좌표는 조사 코퍼스(`cases.final.json`)에서 그대로 옮겼다** — 손으로 만든 모양이 아니라
/// 규범 판정으로 기대값이 확정된 국면이다(`id` 가 코퍼스 케이스 번호). 판정기와 어긋나는지는 테스트가 되묻는다.
struct GomokuRuleExample: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let black: [String]
    let white: [String]
    let point: String
    let expected: GomokuJudgement
    /// 설명용 보조 자리(거짓 3 의 전환점).
    var pivot: String? = nil

    var board: GomokuBoard {
        var board = GomokuBoard()
        for notation in black { if let p = GomokuPoint(notation: notation) { board[p] = .black } }
        for notation in white { if let p = GomokuPoint(notation: notation) { board[p] = .white } }
        return board
    }

    var marks: [GomokuPoint: GomokuBoardMark] {
        var marks: [GomokuPoint: GomokuBoardMark] = [:]
        if let p = GomokuPoint(notation: point) {
            switch expected {
            case .win: marks[p] = .win
            case .forbidden: marks[p] = .forbidden
            default: marks[p] = .legal
            }
        }
        if let pivot, let p = GomokuPoint(notation: pivot) { marks[p] = .pivot }
        return marks
    }

    /// 여섯 예시 모두 H8 을 가운데로 둔 9×9(D..L × 4..12) 안에 들어온다.
    static let cropGeometry = (originX: 3, originY: 3, lines: 9)

    static let all: [GomokuRuleExample] = [
        GomokuRuleExample(
            id: "K01", title: "3-3 금수", detail: "열린 3이 한꺼번에 두 개 생겨요",
            black: ["F8", "G8", "H6", "H7"], white: [], point: "H8",
            expected: .forbidden(.doubleThree)),
        GomokuRuleExample(
            id: "K12", title: "4-4 금수", detail: "막혀 있어도 4가 두 개면 금수예요",
            black: ["E8", "F8", "G8", "H9", "H10", "H11"], white: ["D8", "H12"], point: "H8",
            expected: .forbidden(.doubleFour)),
        GomokuRuleExample(
            id: "K19", title: "장목 금수", detail: "흑은 6개 이상 이을 수 없어요",
            black: ["E8", "F8", "G8", "I8", "J8"], white: [], point: "H8",
            expected: .forbidden(.overline)),
        GomokuRuleExample(
            id: "K24", title: "5목이 먼저", detail: "금수 모양이 함께 생겨도 5목이면 이겨요",
            black: ["D8", "E8", "F8", "G8", "H9", "H10", "I9", "J10"], white: [], point: "H8",
            expected: .win),
        GomokuRuleExample(
            id: "K28", title: "4-3은 괜찮아요", detail: "4 하나 + 3 하나는 둘 수 있어요",
            black: ["E8", "F8", "G8", "H9", "H10"], white: ["D8"], point: "H8",
            expected: .legal),
        GomokuRuleExample(
            id: "K34", title: "거짓 3", detail: "4로 만들 자리(주황)가 장목이라 가로는 3이 아니에요",
            black: ["G8", "J8", "I6", "I7", "I9", "I10", "I11", "H9", "H10"], white: [], point: "H8",
            expected: .legal, pivot: "I8")
    ]

    /// 왼쪽 설명 줄.
    static let ruleLines: [String] = [
        "흑이 먼저 둬요. 가로·세로·대각선으로 5개를 먼저 이으면 이겨요.",
        "흑만 금수가 있어요 — 3-3, 4-4, 장목(6개 이상). 흑 차례엔 금수 자리에 X가 떠요.",
        "흑은 정확히 5개여야 이기고, 백은 5개 이상이면 이겨요.",
        "5목이 되는 수는 금수 모양이 함께 생겨도 흑의 승리예요. 4-3은 금수가 아니에요.",
        "한 수에 30초. 30초를 넘기면 무작위로 놓입니다 · 3번 연속이면 집니다.",
        "흑이 둘 곳이 없으면 차례가 백으로 넘어가고, 판이 가득 차면 무승부예요.",
        "수락하는 순간 두 사람 모두 판돈을 걸어요. 이기면 판돈만큼 더 받고, 무승부면 건 판돈을 돌려받아요.",
        // 순위(0.3.41). 캡션 '승점 = 승 − 패' 만으로는 (1승 1패 1무) 가 (1승 1패 0무) 앞에 서는 이유를 못 읽는다 — 서버 정렬의
        // 뒤 두 축(승 desc → 무 desc)을 사용자 말로. **맨 끝에 둔다**: 앞 줄들은 테스트가 번호로 집는다.
        "순위는 승점(승 − 패)순이에요. 같은 승점이면 더 많이 이긴 쪽, 그다음엔 더 많이 둔 쪽이 위예요."
    ]
}

private struct GomokuRulesOverlay: View {
    let onClose: () -> Void

    static let exampleSide: CGFloat = 158

    var body: some View {
        ZStack {
            // 불투명에 가까운 스크림 — 판 위에서 규칙을 읽는 동안 뒤 화면이 비치면 글자가 안 읽힌다.
            Color.black.opacity(0.62)
                .contentShape(Rectangle())
                .onTapGesture { onClose() }
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Label(GomokuText.rulesTitle, systemImage: "book.fill")
                        .font(.title3.weight(.bold))
                    Spacer()
                    GomokuActionButton(title: GomokuText.close, icon: "xmark", style: .outline, height: 30, action: onClose)
                }
                HStack(alignment: .top, spacing: 26) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(GomokuRuleExample.ruleLines.enumerated()), id: \.offset) { index, line in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(index + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(CheckTheme.accent)
                                    .frame(width: 18, height: 18)
                                    .background(Circle().fill(CheckTheme.accent.opacity(0.18)))
                                Text(line)
                                    .font(.callout)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .frame(width: 300, alignment: .leading)
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.fixed(Self.exampleSide), spacing: 16), count: 3),
                        alignment: .leading, spacing: 16
                    ) {
                        ForEach(GomokuRuleExample.all) { example in
                            GomokuRuleExampleTile(example: example, side: Self.exampleSide)
                        }
                    }
                }
            }
            .padding(26)
            .frame(width: 890)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(CheckTheme.panel))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
            .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
        }
        .frame(width: GomokuWindowLayout.contentSize.width, height: GomokuWindowLayout.contentSize.height)
    }
}

/// 규칙 예시 한 칸(9×9 잘라 낸 판 · 제목 · 설명) — 판 단계 규칙 덮개(158)와 로비 규칙 시트(116)가 같은 칸을 쓴다.
/// 제목은 둘 수 있는 자리(5목 · 괜찮음)면 초록, 금수면 빨강(뜻 색).
private struct GomokuRuleExampleTile: View {
    let example: GomokuRuleExample
    let side: CGFloat

    var body: some View {
        let crop = GomokuRuleExample.cropGeometry
        // 좁은 칸(규칙 시트)은 설명이 세 줄까지 든다.
        let detailLines = side < 140 ? 3 : 2
        VStack(alignment: .leading, spacing: 6) {
            GomokuBoardView(
                board: example.board,
                geometry: GomokuBoardGeometry(side: side, lines: crop.lines,
                                              originX: crop.originX, originY: crop.originY, insetRatio: 0.07),
                marks: example.marks,
                showsCoordinates: false
            )
            Text(example.title)
                .font(.callout.weight(.bold))
                .foregroundStyle(example.expected == .win || example.expected == .legal ? CheckTheme.working : CheckTheme.danger)
            Text(example.detail)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .lineLimit(detailLines)
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: CGFloat(detailLines) * 14, alignment: .top)
        }
        .frame(width: side, alignment: .leading)
    }
}

// MARK: - 판돈 고르기 규칙(v0.3.30 · 0.4.7 부터 판돈 시트 `GomokuStakeSheet`)

/// 판돈 칸의 고르기 규칙(순수 — 결정적 검증 지점, v0.3.30). 누른 판돈이 이미 골라져 있으면 **해제**, 아니면 그것을 고른다.
enum GomokuStakeSelection {
    static func toggled(current: GomokuStake?, tapped: GomokuStake) -> GomokuStake? {
        current == tapped ? nil : tapped
    }
}

// MARK: - 신고·차단 덮개 (v0.3.34)

/// 채팅 머리 ··· 에서 연 신고·차단 시트. **판돈 창과 같은 가운데 덮개**다(바깥을 누르거나 Esc 면 닫힌다 — 보내는 중에는 안 닫힌다).
/// 본문은 팝오버와 **같은 뷰**(`BlockReportSheetView`)라 문구·사유·확인 절차가 두 벌이 되지 않는다.
/// 차단하면 이 판의 채팅이 꺼진다(스토어 `hideBlockedPeer` — 판 자체는 건드리지 않는다, 판돈이 걸려 있다).
/// 덮개가 서 있는 동안 아래 채팅칸은 키를 받지 않고 [보내기](⌘↩ 포함)도 닫힌다 — 덮개는 얹힐 뿐이라 막지 않으면 가려진 칸이
/// 첫 응답자로 남는다(`GomokuChatComposer.isCovered` 주석 — ↩ 를 어디에 쓰는지도 거기 있다).
private struct GomokuBlockReportOverlay: View {
    let safety: WorkTimerStore
    let sheet: BlockReportSheet
    /// 스냅샷 전용(창 루트의 `clipsOverflowInsteadOfScroll`) — 자유 입력 칸을 글자로 그린다. 앱은 false.
    let rendersPlainText: Bool

    static let width: CGFloat = 380

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .contentShape(Rectangle())
                .onTapGesture { safety.closeBlockReportSheet() }
            BlockReportSheetView(store: safety, sheet: sheet, rendersPlainTextEditor: rendersPlainText)
                .padding(20)
                .frame(width: Self.width)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(CheckTheme.panel))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
                .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
                // Esc 는 [취소]와 같은 문이다(판돈 창과 같은 수법 — 보이지 않는 버튼에 지름길만 단다).
                .background {
                    Button { safety.closeBlockReportSheet() } label: { Color.clear.frame(width: 1, height: 1) }
                        .buttonStyle(.plain)
                        .keyboardShortcut(.cancelAction)
                        .focusable(false)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
        }
        .frame(width: GomokuWindowLayout.contentSize.width, height: GomokuWindowLayout.contentSize.height)
    }
}

// MARK: - 팝오버 배너(받은 신청)

/// 팝오버 배너 — `LongSessionBanner` 와 **같은 모양**(두 줄 + 같은 폭 버튼 줄, 높이 28)이다.
/// 높이도 같아야 `CheckMenuView.gomokuInviteBannerHeight` 예산이 맞는다. **이 뷰 본체는 시계를 읽지 않는다** —
/// 팝오버 트리 안이라 여기서 시계를 읽으면 팝오버 전체가 매초 다시 그려진다(V0238 무효화 계약).
///
/// v0.3.30 에 둘을 더했다(근무 밖 신청 — 캐릭터 말풍선이 없는 사람에게 이 배너가 신청의 전부다):
///  · **남은 초** — 60초짜리 요청이라 "얼마나 남았나"가 곧 급한 정도다. 초는 **잎**(`GomokuInviteBannerCountdown`)이 읽는다.
///  · **[보기]** — 응답하지 않고 대결 창의 받은 신청 카드로 간다(`onOpen`). nil 이면 버튼이 없다(예전 두 버튼 모양).
/// 자리는 팝오버 최상단에서 **헤더 카드 아래**로 옮겼다(`CheckMenuView.gomokuInviteBanner`).
struct GomokuInviteBanner: View {
    let invite: GomokuInvite
    let onAccept: () -> Void
    let onDecline: () -> Void
    /// [보기] — 대결 창을 열어 이 신청을 보여 준다. **맨 끝 · 기본값 nil** 이라 기존 호출부(렌더 테스트)는 그대로 컴파일된다.
    var onOpen: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "circle.grid.3x3.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(GomokuText.inviteTitle(name: invite.peer.displayName))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    HStack(spacing: 3) {
                        if DuelGroupText.showsRuby(stake: invite.stake) {  // 판돈 없는 판(0)은 루비 그림 · 머리말 없이 이름만(그룹 개편 DU-04)
                            Text("판돈")
                            RubyIcon(size: 11)
                        }
                        Text("\(DuelGroupText.stakeAmount(invite.stake)) · \(GomokuText.inviteBannerSubtitle)")
                    }
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
                }
                Spacer(minLength: 6)
                GomokuInviteBannerCountdown(invite: invite)
            }
            HStack(spacing: 8) {
                Button(action: onAccept) {
                    Text(GomokuText.accept)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(RoundedRectangle(cornerRadius: 8).fill(CheckTheme.accent))
                }
                .buttonStyle(.plain)
                .checkTooltip("수락하고 대결 창을 열어요")
                Button(action: onDecline) {
                    Text(GomokuText.decline)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(CheckTheme.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(CheckTheme.accent.opacity(0.14))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.accent.opacity(0.45), lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
                if let onOpen {
                    Button(action: onOpen) {
                        Text(GomokuText.viewInvite)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(CheckTheme.accent)
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(CheckTheme.accent.opacity(0.14))
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.accent.opacity(0.45), lineWidth: 1))
                            )
                    }
                    .buttonStyle(.plain)
                    .checkTooltip(GomokuText.viewInviteHelp)
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CheckTheme.accent.opacity(0.16))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(CheckTheme.accent.opacity(0.55), lineWidth: 1)
                )
        )
    }
}

// MARK: - AI 대국 (docs/plan/gomoku-ai.md §5)

/// AI 판에서 채팅 카드 자리에 서는 안내 카드 — 기록이 안 남는다는 것과 시계가 멈추는 조건을 말한다.
/// 대국 화면에서는 "기록 없음" 칩이 이미 같은 말을 해서 첫 줄을 뺀다(`showsNoRecord: false`) — 한 화면에 같은 말을 두 번 하지 않는다.
private struct GomokuAIInfoCard: View {
    var showsNoRecord: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "cpu")
                    .foregroundStyle(CheckTheme.accent)
                Text(GomokuText.aiInfoTitle)
                    .font(.subheadline.weight(.bold))
            }
            if showsNoRecord {
                Text(GomokuText.aiNoRecord)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(GomokuText.aiInfoClock)
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .gomokuCard(padding: 12)
    }
}

/// AI 상대 카드의 초상(캐릭터 자리).
private struct GomokuAIPortrait: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(CheckTheme.accent.opacity(0.16))
            .overlay(
                Image(systemName: "cpu")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(CheckTheme.accent)
            )
    }
}

/// AI 차례에 차례 링 자리에 서는 표시. 시계를 읽지 않는다(AI 차례엔 마감이 없다).
private struct GomokuAIThinkingMark: View {
    var body: some View {
        ZStack {
            Circle().stroke(CheckTheme.accent.opacity(0.35), lineWidth: 5)
            VStack(spacing: 1) {
                Image(systemName: "ellipsis")
                    .font(.system(size: 13, weight: .bold))
                Text(GomokuText.aiThinkingShort)
                    .font(.system(size: 9, weight: .bold))
            }
            .foregroundStyle(CheckTheme.accent)
        }
        .padding(3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GomokuText.aiThinking)
    }
}

// MARK: - 공용 조각

/// 캡슐 대신 둥근 사각 버튼(채움/외곽선). Menu·Picker 대신 쓰는 유일한 버튼 모양이다.
private struct GomokuActionButton: View {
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

private extension View {
    /// 오목 창 카드 크롬. 기본 여백은 `GomokuWindowLayout.cardPadding` — 순위 열의 행수 산식이 같은 값을 뺀다.
    func gomokuCard(padding: CGFloat = GomokuWindowLayout.cardPadding) -> some View {
        self
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(CheckTheme.panel.opacity(0.85)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
    }
}
