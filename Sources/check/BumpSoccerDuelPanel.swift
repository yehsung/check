import AppKit
import CheckCore
import SwiftUI

// MARK: - 아잉 박치기 축구 1:1 화면 (지도 duel-1v1 §5.3 · 계약 CONTRACT-bump-soccer §6 · 언덕 맥 0e7a0174 꼴)
//
// 같은 창 안에서 연습과 자리를 나눈다(창 단계 — `BumpSoccerPanel` 의 `.duelWindowStage`):
//  · 대기창(맥 0.4.7 한 모양 · 820×600 · 공용 `DuelLobbyKit` 부품) — 1:1 몫은 서버 문 `BumpSoccerDuelSlot.isOpen` 이 열렸을 때만:
//    왼쪽 칸 받은 신청([거절][수락] · '판돈 없이 · 42초') · 보낸 신청([취소]) / 오른쪽 칸 기다리는 방(`DuelRoomsSection`) · 상대 고르기 [신청].
//    판돈은 서버가 둘 이상 줄 때만 [신청] 뒤 시트(`BumpSoccerStakeSheet`) — 아니면 지금처럼 바로 보낸다. 전적은 그림 띠 딱지(' · N등').
//  · 판(888×470 그대로) — 연습 판과 같은 세 열 [나 | 캔버스 | 상대]. 캔버스는 해질녘 · 밤(`BumpSoccerBackdrop.duel(seed:)` — 판 씨앗이라 두 기기 같다).
//    준비(핑 · 상대 준비) · 느린 연결 카드 · 3-2-1 · 판 · 가림막(두 화면 같이 멈춤 — 되감기 세션 `waitLevel`) · 결과 확인 중 · 결과 카드.
//    '골!' 은 확정된 골에서만(`BumpSoccerDuelPicture.goal`) · 점수판 · 옆 카드 골 숫자도 확정 값만.
// 얼굴 규칙(12-06): 목록 · 대기방 · 신청 줄은 **사진**(공용 `DuelLobbyFace` — 안에서 CheckAvatarView), 판 무대(옆 카드 · 판 위 아잉)는 **캐릭터**.

private struct BumpSoccerClipsListKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 스냅샷 전용: 대기창 칸 · 시트를 ScrollView 없이 잘라 그리고 창 단계를 알리지 않는다(오프스크린 그림은 ScrollView 안 · AppKit 뷰를
    /// 못 그린다 — 언덕 `clipsListInsteadOfScroll` 과 같은 사정). 앱은 언제나 false.
    var bumpSoccerClipsListInsteadOfScroll: Bool {
        get { self[BumpSoccerClipsListKey.self] }
        set { self[BumpSoccerClipsListKey.self] = newValue }
    }
}

/// 맥 대기창에만 있는 글 · 판정(코어 `BumpSoccerDuelText` 는 아이폰 · 안드로이드와 같은 글이라 그대로 둔다).
enum BumpSoccerPanelText {
    /// 보낸 신청 줄 가운데 글(인계 §4 ③ '💎10 · 답을 기다려요 · 31초' — 다른 1:1 대기창과 같은 글).
    static let outgoingWaiting = "답을 기다려요"

    /// 판돈 시트 확인 단추 — [신청] 게임의 같은 꼴('5 걸고 신청하기' · '판돈 없이 신청하기' — 언덕 · 테트리스 · 길건너와 같은 글, 인계 §5-1).
    static func challengeWithStake(_ stake: Int) -> String {
        stake <= 0 ? "\(BumpSoccerDuelText.noStake) 신청하기" : "\(stake) 걸고 신청하기"
    }

    /// 신청 만료까지 남은 초(서버 보정 시계 기준 · 올림 · 0 아래로 안 내려간다).
    static func secondsLeft(expiresAtMs: Double, serverNowMs: Double) -> Int {
        max(0, Int(((expiresAtMs - serverNowMs) / 1000).rounded(.up)))
    }

    /// 줄 둘째 글의 판돈 마디 — 루비 그림 옆 숫자('5'), 판돈 없으면 '판돈 없이'.
    private static func stakeMark(_ stake: Int) -> String { stake > 0 ? "\(stake)" : BumpSoccerDuelText.noStake }

    /// 받은 신청 줄 둘째 글(인계 §4 ② · §9) — '5 · 이기면 +5 · 48초', 판돈 없으면 '판돈 없이 · 42초'. 만료 시각을 모르면 판돈 마디만.
    static func incomingLine(stake: Int, secondsLeft: Int?) -> String {
        var parts = [stakeMark(stake)]
        if stake > 0 { parts.append("이기면 +\(stake)") }
        if let secondsLeft { parts.append(DuelLobbyText.remaining(seconds: secondsLeft)) }
        return parts.joined(separator: " · ")
    }

    /// 보낸 신청 줄 둘째 글(인계 §4 ③ · §9) — '5 · 답을 기다려요 · 38초', 판돈 없으면 '판돈 없이 · 답을 기다려요 · 38초'.
    static func outgoingLine(stake: Int, secondsLeft: Int?) -> String {
        var parts = [stakeMark(stake), outgoingWaiting]
        if let secondsLeft { parts.append(DuelLobbyText.remaining(seconds: secondsLeft)) }
        return parts.joined(separator: " · ")
    }

    /// 그림 띠 왼쪽 아래 '내 전적' 딱지 — 옛 1:1 칸 '내 전적' 줄 글 그대로('2승 1패 0무' + 순위를 알면 ' · 5등'). 전적이 아직 없으면 nil.
    static func bandRecord(me: BumpSoccerDuelLobbyMe?, rank: Int?) -> String? {
        guard let me, let wins = me.wins else { return nil }
        return BumpSoccerDuelText.record(wins: wins, losses: me.losses ?? 0, draws: me.draws ?? 0) + (rank.map { " · \($0)등" } ?? "")
    }

    /// 내 루비 — 앱 한 값(호스트 `rubyBalance` — 다른 창 · 상점과 같은 값), 아직 모르면 로비 응답 값.
    @MainActor
    static func rubyBalance(_ store: BumpSoccerDuelStore) -> Int? { store.host?.rubyBalance ?? store.lobby?.me?.rubyBalance }

    /// 규칙 시트 문단 — 대기창에서 뺀 규칙 한 줄(1:1 칸 머리 `tagline` · 연습 카드 `lobbyRules`). 두 값이 같으면(지금) 한 줄,
    /// 서버 · 엔진 값이 갈리면 어느 쪽 규칙인지 앞에 붙여 두 줄.
    static var rulesParagraphs: [String] {
        let duel = BumpSoccerDuelText.tagline, practice = BumpSoccerPracticeText.lobbyRules
        guard duel != practice else { return [duel] }
        return [BumpSoccerDuelText.duelHeading + " · " + duel, DuelLobbyText.practiceAI + " · " + practice]
    }

    /// 규칙 시트 키 줄 — 옛 미리보기 아래 조작 줄(`BumpSoccerKeyGuide(showsPause: true)`)과 같은 키 · 같은 글.
    static let controlKeys: [BumpSoccerControlKey] = [
        BumpSoccerControlKey(keys: "← →", meaning: BumpSoccerPracticeText.keyMove),
        BumpSoccerControlKey(keys: "↑", meaning: BumpSoccerPracticeText.keyJump),
        BumpSoccerControlKey(keys: BumpSoccerPracticeText.spaceKey, meaning: BumpSoccerPracticeText.keyKick),
        BumpSoccerControlKey(keys: "esc", meaning: BumpSoccerPracticeText.keyPause),
    ]

    /// 같은 그룹 막힘 거절 글인가(알림을 경고로 — 인계 §6). 그룹 이름 붙은 글 · 이름 없는 글 모두 같은 꼬리다.
    static func isGameBlockedNotice(_ text: String) -> Bool {
        text == GameBlockText.blockedFallback || text.hasSuffix("사람끼리는 할 수 없는 게임이에요")
    }
}

/// 규칙 시트 키 줄 하나('← →' · '이동').
struct BumpSoccerControlKey: Hashable {
    let keys: String
    let meaning: String
}

// MARK: - 대기창: 왼쪽 칸 ② ③(1:1)

/// ② 받은 신청 → ③ 보낸 신청 — 있을 때만 선다(§3). 받은 신청이 여러 건이면 한 카드에 줄로 · 머리 오른쪽 'N건'(인계 §4 ②).
struct BumpSoccerDuelRequests: View {
    let store: BumpSoccerDuelStore

    var body: some View {
        let invites = store.visibleInvites
        if !invites.isEmpty {
            DuelLobbySectionHeader(title: BumpSoccerDuelText.incomingHeading,
                                   trailing: invites.count > 1 ? .caption(DuelLobbyText.count(items: invites.count)) : .none)
            DuelLobbyCard {
                ForEach(Array(invites.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { DuelLobbyRowDivider() }
                    BumpSoccerIncomingRow(store: store, row: row, blockReason: store.inviteBlockReason(row.matchId))
                }
            }
        }
        if let out = store.outgoing {
            DuelLobbySectionHeader(title: BumpSoccerDuelText.outgoingHeading)
            DuelLobbyCard { BumpSoccerOutgoingRow(store: store, row: out) }
        }
    }
}

/// ② 받은 신청 줄 — 얼굴 · 이름 · '판돈 없이 · 42초' · [거절] [수락]. 남은 초는 잎 뷰에서만 흐른다(창이 안 보이면 멈춘다).
/// 〔GGL §6 · v2〕 수락이 `game_blocked`(같은 그룹 사람끼리)로 거절된 신청(`store.inviteBlockReason`)은 [거절]만 남기고 줄 아래
/// 자물쇠 + 까닭. 이 앱 엔진으로 받을 수 없는 신청(판 번호가 다름 — 옛 '업데이트 전' 글)도 [수락] 대신 같은 자리에 '앱 업데이트가 필요해요'.
struct BumpSoccerIncomingRow: View {
    let store: BumpSoccerDuelStore
    let row: BumpSoccerDuelInviteRow
    /// 서버가 거절한 받은 신청의 까닭(그룹 이름 — 지금 스토어 값). nil 이면 받을 수 있다.
    var blockReason: String? = nil

    var name: String { BumpSoccerDuelText.displayName(row.from?.displayName) }

    /// 둘째 글 — 판돈 마디 · 이기면 · 남은 초(인계 §9 '42초').
    func line(serverNowMs now: Double) -> String {
        BumpSoccerPanelText.incomingLine(
            stake: row.stake,
            secondsLeft: row.expiresAtMs.map { BumpSoccerPanelText.secondsLeft(expiresAtMs: $0, serverNowMs: now) })
    }

    /// [수락] 자리를 막는 까닭 — 서버가 거절한 신청(그룹) > 이 앱이 못 받는 판 번호. nil 이면 [수락]이 선다.
    var lockReason: String? {
        if let blockReason { return blockReason }
        return row.matchesThisApp ? nil : DuelLobbyText.updateRequired
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { _ in
            VStack(alignment: .leading, spacing: 0) {
                DuelLobbyRow(
                    title: name,
                    line: .ruby(stake: row.stake, text: line(serverNowMs: store.estimatedServerNowMs)),
                    face: {
                        DuelLobbyFace(name: name, userID: row.from?.id, avatarURL: row.from?.avatarUrl.flatMap(URL.init(string:)),
                                      characterHint: row.from?.character)
                    }
                ) {
                    HStack(spacing: 6) {
                        DuelLobbyButton(title: BumpSoccerDuelText.decline, kind: .secondary, isEnabled: !store.isWorking) {
                            Task { await store.respond(matchID: row.matchId, accept: false) }
                        }
                        // [수락] 없음 — 서버가 수락을 거절한다(신청은 만료로 사라진다) · 또는 이 앱 판 번호로는 못 받는다.
                        if lockReason == nil {
                            DuelLobbyButton(title: BumpSoccerDuelText.accept, kind: .primary,
                                            isEnabled: !store.isWorking && !store.updateRequired) {
                                Task { await store.respond(matchID: row.matchId, accept: true) }
                            }
                        }
                    }
                }
                if let lockReason {
                    DuelLobbyBlockedReasonLine(text: lockReason)
                }
            }
        }
    }
}

/// ③ 보낸 신청 줄 — 얼굴 · 이름 · '판돈 없이 · 답을 기다려요 · 38초' · [취소].
struct BumpSoccerOutgoingRow: View {
    let store: BumpSoccerDuelStore
    let row: BumpSoccerDuelInviteRow

    var name: String { BumpSoccerDuelText.displayName(row.to?.displayName) }

    func line(serverNowMs now: Double) -> String {
        BumpSoccerPanelText.outgoingLine(
            stake: row.stake,
            secondsLeft: row.expiresAtMs.map { BumpSoccerPanelText.secondsLeft(expiresAtMs: $0, serverNowMs: now) })
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { _ in
            DuelLobbyRow(
                title: name,
                line: .ruby(stake: row.stake, text: line(serverNowMs: store.estimatedServerNowMs)),
                face: {
                    DuelLobbyFace(name: name, userID: row.to?.id, avatarURL: row.to?.avatarUrl.flatMap(URL.init(string:)),
                                  characterHint: row.to?.character)
                }
            ) {
                DuelLobbyButton(title: BumpSoccerDuelText.cancel, kind: .secondary, isEnabled: !store.isWorking) {
                    Task { await store.cancelChallenge() }
                }
            }
        }
    }
}

// MARK: - 대기창: 오른쪽 칸(상대)

/// ⑤ 기다리는 방(문이 열렸을 때만) → ⑥ 상대 고르기. 지금 대결 중 · 순위 칸은 이 게임에 없다(인계 §3 · §10).
struct BumpSoccerLobbyOthers: View {
    let store: BumpSoccerDuelStore
    let loadsRooms: Bool
    /// [신청]을 누른 상대를 창 루트로 올린다 — 판돈 시트는 창 머리 아래에 서야 해서 줄이 직접 못 띄운다.
    let onChallenge: (BumpSoccerDuelUserRow) -> Void
    let onCreateRoom: () -> Void

    var body: some View {
        let roomsShown = DuelRoomsSection.isAvailable()
        VStack(alignment: .leading, spacing: 0) {
            DuelRoomsSection(game: .bumpSoccer, onCreate: onCreateRoom, loadsRooms: loadsRooms, isFirst: true)
            BumpSoccerOpponentList(store: store, isFirst: !roomsShown, onChallenge: onChallenge)
        }
    }
}

/// ⑥ 상대 고르기 — 줄 순서는 스토어 한 곳(`visibleUsers` — 차단한 사람 빼고 같이 못 하는 사람은 맨 뒤 · §6). 빈 글은 지금 글 두 갈래.
struct BumpSoccerOpponentList: View {
    let store: BumpSoccerDuelStore
    var isFirst = false
    let onChallenge: (BumpSoccerDuelUserRow) -> Void

    /// 칸이 빌 때의 한 줄 — 로비를 못 받았으면 '연결을 확인해 주세요', 아니면 '지금 신청할 수 있는 사람이 없어요'(지금 글 그대로).
    @MainActor
    static func emptyText(_ store: BumpSoccerDuelStore) -> String {
        store.lobbyLoadFailed ? BumpSoccerDuelText.checkConnection : BumpSoccerDuelText.noPeople
    }

    /// [신청]이 켜지는가 — 사람(`canBeChallenged` — 〔GGL v2〕 같은 그룹이라 '이 게임 못 함'이면 거짓) · 보낸 신청 없음 · 일 없음 · 판 맞음.
    @MainActor
    static func canChallenge(_ person: BumpSoccerDuelUserRow, store: BumpSoccerDuelStore) -> Bool {
        person.canBeChallenged && store.outgoing == nil && !store.isWorking && !store.updateRequired
    }

    var body: some View {
        let people = store.visibleUsers
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: DuelLobbyText.opponents,
                                   trailing: people.isEmpty ? .none : .caption(DuelLobbyText.count(people: people.count)),
                                   isFirst: isFirst)
            DuelLobbyCard {
                if people.isEmpty {
                    DuelLobbyEmptyRow(text: Self.emptyText(store))
                } else {
                    ForEach(Array(people.enumerated()), id: \.element.id) { index, person in
                        if index > 0 { DuelLobbyRowDivider() }
                        BumpSoccerOpponentRow(person: person, canChallenge: Self.canChallenge(person, store: store),
                                              onChallenge: { onChallenge(person) })
                    }
                }
            }
            // 〔GGL v2〕 같이 못 하는 사람이 하나라도 있으면 목록 아래 풀이 한 줄(§6).
            if people.contains(where: \.isGameBlocked) {
                DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
            }
        }
    }
}

/// 상대 줄 60 — 얼굴(+ 근무 점) · 이름 · 상태 글 · [신청] 틴트(못 거는 줄은 같은 단추 꺼진 꼴 — 글은 '신청' 그대로).
struct BumpSoccerOpponentRow: View {
    let person: BumpSoccerDuelUserRow
    let canChallenge: Bool
    let onChallenge: () -> Void

    /// 상태 글(옛 이름 옆 꼬리표 자리 — 첫 맞는 것 하나): 이 게임 못 함 > 앱 업데이트가 필요해요(`capable` 거짓 **또는 nil**) > 대결 중 >
    /// 집중 모드 > 근무 중 > 근무 안 함(0.4.6 #d_aDb0JFlIefFq — 옛 '없음'). 옛 '업데이트 전' · '집중 중'은 인계 §9 같은 글로.
    static func statusText(_ person: BumpSoccerDuelUserRow) -> String? {
        if person.isGameBlocked { return DuelLobbyText.blockedStatus }
        if !(person.capable ?? false) { return DuelLobbyText.updateRequired }
        if person.inMatch == true { return BumpSoccerDuelText.inMatch }
        if person.focusMode == true { return DuelLobbyText.focused }
        if person.isWorking == true { return BumpSoccerDuelText.working }
        return DuelLobbyText.notWorking
    }

    /// 상태 글의 꼴 — 같이 못 하는 사람은 흐린 글, 근무 중은 초록 점 + 글(뜻 색), 나머지는 글 2. 글이 없으면 줄도 없다(옛 줄과 같다).
    static func rowLine(_ person: BumpSoccerDuelUserRow) -> DuelLobbyRowLine? {
        guard let text = statusText(person) else { return nil }
        if person.isGameBlocked { return .muted(text) }
        if text == BumpSoccerDuelText.working { return .working(text) }
        return .plain(text)
    }

    /// 〔GGL §6〕 이 게임을 못 하는 사람 줄은 흐리게(`DuelLobbyRow` 의 `dimmed` — 다른 게임 · 아이폰과 같은 0.55). 바쁜 줄은 흐리지 않는다.
    static func isDimmed(_ person: BumpSoccerDuelUserRow) -> Bool { person.isGameBlocked }

    var body: some View {
        DuelLobbyRow(title: person.name, line: Self.rowLine(person), dimmed: Self.isDimmed(person),
                     face: {
                         DuelLobbyFace(name: person.name, userID: person.id, avatarURL: person.avatarUrl.flatMap(URL.init(string:)),
                                       characterHint: person.character, isWorking: person.isWorking == true)
                     }) {
            // 〔GGL v2〕 같이 못 하는 사람도 단추 글은 '신청' 그대로 꺼짐 — 까닭은 상태 글 자리에(인계 §6).
            DuelLobbyButton(title: BumpSoccerDuelText.challenge, kind: .tint, isEnabled: canChallenge,
                            accessibilityLabel: "\(person.name)님에게 \(BumpSoccerNoticeText.gameName) \(BumpSoccerDuelText.challenge)",
                            action: onChallenge)
        }
    }
}

// MARK: - 대기창: 판돈 시트

/// 판돈 시트(인계 §5-1 축구) — **서버가 판돈을 둘 이상 줄 때만**(옛 로비 판돈 줄이 서던 조건 그대로 · 아니면 [신청]이 바로 보낸다).
/// '<이름>님에게 신청' · '판돈을 고르세요' · 서버 판돈 그대로(0 이 오면 '판돈 없이') · 요약 '판돈 5 · 이기면 +5' · [취소] + ['5 걸고 신청하기'].
/// 옛 판돈 줄에는 도움 글이 없었다 — 시트에도 없다. 고른 값은 지금처럼 `store.selectedStake` 에 남고(다음 시트가 그 값을 골라 둔 채 열린다)
/// 신청은 확인 단추 한 곳에서만 나간다(`store.challenge` 가 그 값을 보낸다). 루비가 모자란지는 앞에서 막지 않는다(지금 그대로 — 서버가
/// `insufficient` '루비가 모자라요'로 거절하면 알림으로 보인다).
struct BumpSoccerStakeSheet: View {
    let store: BumpSoccerDuelStore
    let target: BumpSoccerDuelUserRow
    var scrolls = true
    let onClose: () -> Void

    @State private var selection: Int?

    /// [신청]이 시트를 여는가 — 서버 판돈이 둘 이상(옛 `BumpSoccerDuelStakeRow` 가 서던 조건 `store.stakes.count > 1`).
    @MainActor
    static func isNeeded(_ store: BumpSoccerDuelStore) -> Bool { store.stakes.count > 1 }

    /// 시트가 열릴 때 골라 둘 판돈 — 지난번 고른 값(`store.selectedStake`)이 서버 목록에 있을 때만, 아니면 고르지 않은 채.
    @MainActor
    static func initialStake(_ store: BumpSoccerDuelStore) -> Int? {
        store.stakes.contains(store.selectedStake) ? store.selectedStake : nil
    }

    private var chosen: Int? { selection ?? Self.initialStake(store) }

    /// 시트가 떠 있는 사이 바뀐 그 사람 줄(대결 중이 됨 등) — 목록에서 사라졌으면 누른 때의 줄.
    private var current: BumpSoccerDuelUserRow { store.visibleUsers.first { $0.id == target.id } ?? target }

    var body: some View {
        DuelStakeSheet(
            title: DuelLobbyText.challengeTitle(target.name),
            options: store.stakes.map { DuelStakeOption(stake: $0) },
            selection: Binding(get: { chosen }, set: { selection = $0 }),
            confirmTitle: { $0.map(BumpSoccerPanelText.challengeWithStake) ?? BumpSoccerDuelText.challenge },
            isConfirmEnabled: BumpSoccerOpponentList.canChallenge(current, store: store),
            scrolls: scrolls,
            onCancel: onClose,
            onConfirm: { stake in
                store.selectedStake = stake
                onClose()
                Task { await store.challenge(userID: target.id) }
            }
        )
    }
}

// MARK: - 판 화면

struct BumpSoccerDuelMatchView: View {
    @Bindable var store: BumpSoccerDuelStore
    let me: ChessPlayerFace
    let art: BumpSoccerArt
    let players: BumpSoccerPlayers
    var frameRateMonitor: MiniGameFrameRateMonitor?
    @State private var confirmsResign = false

    var body: some View {
        let layout = BumpSoccerWindowLayout.self
        let match = store.match
        let finished = match?.isFinished ?? false
        let unknown = store.scoreUnknown
        HStack(alignment: .top, spacing: layout.columnSpacing) {
            VStack(spacing: layout.sideSpacing) {
                BumpSoccerSideCard(caption: BumpSoccerDuelText.me, badge: nil,
                                   face: CheckMascotAssets.image(for: .neutral, characterID: me.characterID),
                                   name: me.name, ink: BumpSoccerInk.me,
                                   goals: unknown ? nil : finished ? (match?.myFinalGoals ?? store.myGoals) : store.myGoals, art: art)
                leftAction
            }
            .frame(width: layout.sideColumnWidth)
            VStack(spacing: 0) {
                BumpSoccerDuelStage(store: store, art: art, players: players, frameRateMonitor: frameRateMonitor)
                // 판 아래 줄은 비운다 — 조작 안내는 오른쪽 아래 칸 하나(12-07 K5 · 같은 글 두 번 금지). 캔버스 자리는 연습과 같다.
                Color.clear.frame(width: layout.canvasSize.width, height: layout.controlRowHeight)
            }
            VStack(spacing: layout.sideSpacing) {
                // 상대 카드 작은 글자 = 상대 기기(RULES §2.10). '1:1' 은 머리 칩 · 캔버스 칩에 이미 있다.
                BumpSoccerSideCard(caption: BumpSoccerDuelText.opponentHeading, badge: BumpSoccerDuelText.platformBadge(match?.opponentPlatform),
                                   face: CheckMascotAssets.image(for: .neutral,
                                                                  characterID: match?.opponentCharacter ?? CharacterCatalog.builtInAingID),
                                   name: match?.opponentName ?? BumpSoccerDuelText.someone, ink: BumpSoccerInk.opponent,
                                   goals: unknown ? nil : finished ? (match?.theirFinalGoals ?? store.theirGoals) : store.theirGoals, art: art)
                rightAction
            }
            .frame(width: layout.sideColumnWidth)
        }
        .alert(BumpSoccerDuelText.resignConfirm, isPresented: $confirmsResign) {
            Button(BumpSoccerDuelText.resign, role: .destructive) { Task { await store.resign() } }
            Button(BumpSoccerDuelText.cancel, role: .cancel) {}
        }
    }

    @ViewBuilder
    private var leftAction: some View {
        if store.match?.isFinished == true {
            // 〔게임 스위치〕 서버가 끈 게임이면 '다시'를 숨긴다(계약 §5 — 하던 판은 끝까지, 새 판은 없음).
            if !store.isSwitchedOff {
                BumpSoccerActionButton(title: BumpSoccerDuelText.rematch, systemImage: "arrow.counterclockwise",
                                       tint: CheckTheme.accent, prominent: true,
                                       enabled: store.resultUnlocked && !(store.match?.opponentID.isEmpty ?? true)) {
                    Task { await store.rematch() }
                }
            }
        } else {
            // 결승 보고 뒤(결과 기다림) · 다른 기기 판에서는 기권을 끈다.
            BumpSoccerActionButton(title: BumpSoccerDuelText.resign, systemImage: "flag.fill",
                                   tint: CheckTheme.offWork, prominent: false,
                                   enabled: store.canResign) {
                confirmsResign = true
            }
        }
    }

    @ViewBuilder
    private var rightAction: some View {
        if store.match?.isFinished == true {
            BumpSoccerActionButton(title: BumpSoccerDuelText.backToLobby, systemImage: "chevron.left",
                                   tint: CheckTheme.offWork, prominent: false, enabled: store.resultUnlocked) {
                store.leaveResult()
            }
        } else {
            BumpSoccerDuelControlBox()
        }
    }
}

/// 1:1 판 중 오른쪽 아래 칸 — 연습 판과 같은 조작 안내(키 모양 · 정지 없음, 12-07 K5). 판돈 · '1:1' 은 머리 칩에만 있다.
struct BumpSoccerDuelControlBox: View {
    var body: some View {
        BumpSoccerKeyGuide(showsPause: false, spacing: 4)
            .frame(maxWidth: .infinity)
            .frame(height: BumpSoccerWindowLayout.actionRowHeight)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.03)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(CheckTheme.border, lineWidth: 1))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(BumpSoccerDuelText.controlsLine)
    }
}

/// 판 캔버스(344×356) — 단계마다 그림 + 덮개. **잎 뷰**: 판 루프(`store.pump`)를 화면 틱에서 부르는 곳은 여기 하나다.
struct BumpSoccerDuelStage: View {
    let store: BumpSoccerDuelStore
    let art: BumpSoccerArt
    let players: BumpSoccerPlayers
    var frameRateMonitor: MiniGameFrameRateMonitor?

    var body: some View {
        let screen = store.screen
        let live = screen == .countdown || screen == .playing
        let backdrop = store.match?.backdrop ?? .dusk
        let sprites = art.sprites(for: backdrop)
        let hz = (frameRateMonitor ?? MiniGameFrameRateMonitor.shared).refreshHz
        TimelineView(.animation(minimumInterval: MiniGameFrameRate.minimumInterval(forRefreshRate: hz), paused: !live)) { context in
            Canvas(rendersAsynchronously: false) { ctx, size in
                BumpSoccerPainter.paint(Self.scene(store: store, now: store.uptime()), sprites: sprites, players: players, in: ctx, size: size)
            }
            .onChange(of: context.date) { _, _ in
                if live { store.pump(now: store.uptime()) }
            }
        }
        .frame(width: BumpSoccerWindowLayout.canvasSize.width, height: BumpSoccerWindowLayout.canvasSize.height)
        .overlay { BumpSoccerDuelCover(store: store) }
        .bumpSoccerCanvasFrame()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(BumpSoccerPracticeText.canvasAccessibility)
    }

    /// 지금 그릴 장면 한 장(시험 · 렌더도 이것을 부른다).
    @MainActor
    static func scene(store: BumpSoccerDuelStore, now: TimeInterval) -> BumpSoccerScene {
        guard let match = store.match else { return BumpSoccerScene(backdrop: .dusk, pose: kickoffPose) }
        var scene: BumpSoccerScene
        if let picture = store.picture(at: now) {
            scene = BumpSoccerScene(duel: picture, opponentName: match.opponentName)
        } else {
            scene = BumpSoccerScene(backdrop: match.backdrop, pose: kickoffPose)
            scene.chipText = BumpSoccerNoticeText.duelChip
            scene.phase = .live
            // 판이 서기 전 시계 = 그 판 규칙의 판 시간(12-08 · 검토: 늘 '1:00' 이었다). 머리 글(`rulesLine`)과 같은 판 행 규칙 값에서,
            // 킥오프 엔진이 걸음 0 에 보일 시계 그대로 — 서버가 판 시간을 바꾸면 두 숫자가 같이 바뀐다.
            scene.clockText = BumpSoccerScene.clock(seconds: kickoffSecondsLeft(match.rules?.engineRules ?? .duel), golden: false)
            if store.scoreUnknown {
                // 최종 보고 뒤 다시 켠 앱 · 다른 기기 판 — 판은 시작됐는데 점수 · 남은 시간을 모른다(12-07 K5: '0:0 · 1:00' 대신 '—').
                scene.scoreUnknown = true
                scene.clockText = BumpSoccerDuelText.unknownScore
            } else if match.isFinished, match.startAtServerMs != nil, let mine = match.myFinalGoals, let theirs = match.theirFinalGoals {
                // 세션 없이 받은 결과(다시 켠 앱 · 다른 기기 판) — 점수판은 서버 점수, 남은 시간은 모른다(검토 12-07: '0:0 · 1:00' 으로 돌아갔다).
                scene.myGoals = mine
                scene.theirGoals = theirs
                scene.clockText = BumpSoccerDuelText.unknownScore
            }
        }
        if match.isFinished {
            scene.goal = nil
            scene.countdownDigit = nil
            scene.showsMeMarker = false
            let outcome = match.outcome ?? .draw
            let reason = BumpSoccerNoticeText.endReason(match.endReason, outcome: match.outcome, meReady: match.meReady,
                                                         opponentReady: match.opponentReady, stake: match.stake,
                                                         resignReason: match.endNote, rules: match.rules?.engineRules ?? .duel)
            let mine = match.myFinalGoals ?? store.myGoals
            let theirs = match.theirFinalGoals ?? store.theirGoals
            let delta = match.rubyDelta ?? 0
            let footnote = BumpSoccerDuelText.resultFootnote(isVoid: match.isVoid, stake: match.stake, delta: delta)
            // 판이 열리지 않은 끝(준비 안 함 · 느린 연결)은 점수 줄을 숨긴다(12-08 · 아이폰 `hidesScore` 와 같다 — RULES §2.13
            // '준비 안 함이면 점수 줄을 숨긴다'). 0 : 0 은 둔 적 없는 판의 점수다.
            scene.result = BumpSoccerScene.Result(outcome: outcome, mine: mine, theirs: theirs, reason: reason, footnote: footnote,
                                                  headline: match.isVoid ? BumpSoccerDuelText.voidHeadline : nil,
                                                  theirsCaption: BumpSoccerDuelText.opponentShort, scoreUnknown: store.scoreUnknown,
                                                  hidesScore: Self.hidesScore(match.endReason))
        }
        return scene
    }

    /// 결과 카드 점수 줄을 숨기는 끝 — 판이 열리지 않았다(준비 안 함 `no_show` · 느린 연결 `slow_link`). 아이폰
    /// `GamesSoccerMatchModel.hidesScore` 와 같은 둘.
    static func hidesScore(_ reason: BumpSoccerEndReason?) -> Bool {
        reason == .noShow || reason == .slowLink
    }

    /// 킥오프 자리(판이 서기 전 · 판 없이 끝난 판의 배경).
    static var kickoffPose: BumpSoccerPose { BumpSoccerPose(BumpSoccerGame(rules: .practice)) }

    /// 그 규칙으로 막 선 판(걸음 0)의 남은 초 — 판 중 시계와 같은 셈(올림).
    static func kickoffSecondsLeft(_ rules: BumpSoccerRules) -> Int64 { BumpSoccerGame(rules: rules).secondsLeft }
}

/// 작은 돌아가는 고리 — `ProgressView` 는 오프스크린 그림(ImageRenderer)에 금지 표시로 그려져 렌더 확인이 안 된다. 기다림 카드가
/// 떠 있는 몇 초 동안만 30Hz 로 돈다.
struct BumpSoccerDuelSpinner: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
            Circle()
                .trim(from: 0.08, to: 0.78)
                .stroke(Color.white.opacity(0.9), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                .frame(width: 16, height: 16)
                .rotationEffect(.degrees(turn * 360))
        }
        .frame(width: 20, height: 20)
    }
}

/// 캔버스 위 덮개 — 준비 · 느린 연결 · 가림막 · 결과 확인 중 · 다른 기기.
struct BumpSoccerDuelCover: View {
    @Bindable var store: BumpSoccerDuelStore

    var body: some View {
        switch store.screen {
        case .lobby, .finished:
            EmptyView()
        case .waiting:
            centerCard {
                BumpSoccerDuelSpinner()
                Text(waitingLine)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.white)
                if let subline = BumpSoccerDuelText.waitingSubline(store.match) {
                    Text(subline)
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.7))
                }
            }
        case .slowLink:
            BumpSoccerDuelSlowCard(store: store)
        case .countdown, .playing:
            ZStack {
                if store.waitLevel == .curtain {
                    BumpSoccerDuelCurtain(store: store)
                } else if store.waitLevel == .hint {
                    VStack {
                        Text(BumpSoccerDuelText.curtainHint)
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
                        Text(BumpSoccerDuelText.resultChecking)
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

    private var waitingLine: String { BumpSoccerDuelText.waitingLine(store.match) }

    private func centerCard(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack {
            Rectangle().fill(BumpSoccerInk.dim.opacity(0.55))
            VStack(spacing: 8, content: content)
                .padding(.horizontal, 20).padding(.vertical, 16)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(BumpSoccerInk.navy.opacity(0.92)))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(BumpSoccerInk.me.opacity(0.5), lineWidth: 1))
        }
    }
}

/// 두 화면 같이 멈춤 가림막(되감기 세션이 1.5초 넘게 상대 장을 못 받음 — NET §2.9). 'N초' 는 남은 자리 비움(서버 `away_left_ms` 와
/// 세션 어림 중 작은 쪽) · 0 이면 '판정 중…'. 불투명에 가깝게 — 멈춘 판을 보며 키를 누르지 않게(누름은 L1 이 버린다).
struct BumpSoccerDuelCurtain: View {
    let store: BumpSoccerDuelStore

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
                        Text(BumpSoccerDuelText.curtainTitle(mine: store.curtainIsMine))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(CheckTheme.primaryText)
                        Text("\(seconds)")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(CheckTheme.pending)
                        Text(BumpSoccerDuelText.curtainBudget)
                            .font(.system(size: 10.5))
                            .foregroundStyle(CheckTheme.secondaryText)
                    } else {
                        Text(BumpSoccerDuelText.judging)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(CheckTheme.primaryText)
                    }
                    Text("\(store.myGoals) : \(store.theirGoals)")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(CheckTheme.secondaryText)
                }
            }
        }
    }
}

/// 느린 연결 카드(계약 §6-3) — 둘 다 [계속]이어야 시작. 마감까지 세고, 상대 칸은 '고르는 중' · '계속을 눌렀어요'.
struct BumpSoccerDuelSlowCard: View {
    @Bindable var store: BumpSoccerDuelStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let slow = store.match?.slowLink
            let answered = slow?.me != nil || store.slowAnswer != nil
            ZStack {
                Rectangle().fill(BumpSoccerInk.dim.opacity(0.6))
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "tortoise.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(CheckTheme.pending)
                        Text(BumpSoccerDuelText.slowTitle).font(.system(size: 16, weight: .heavy)).foregroundStyle(Color.white)
                        Spacer(minLength: 0)
                        // 잰 왕복이 있을 때만 'ms' · 메아리가 한 번도 없었으면 '응답이 없어요'(12-08).
                        if let rtt = BumpSoccerDuelText.slowRTTLine(slow?.rttMs ?? store.readyRTTMs) {
                            Text(rtt).font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Color.white.opacity(0.65))
                        }
                    }
                    Text(BumpSoccerDuelText.slowBody)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Text(BumpSoccerDuelText.opponentHeading).font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.6))
                        Text(opponentLine(slow?.opponent))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(slow?.opponent == "ok" ? BumpSoccerInk.win : Color.white.opacity(0.85))
                    }
                    if answered {
                        Text(myLine(slow?.me, pending: store.slowAnswer))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(BumpSoccerInk.me)
                            .frame(maxWidth: .infinity).frame(height: 30)
                    } else {
                        HStack(spacing: 8) {
                            button(BumpSoccerDuelText.slowQuit, prominent: false) { store.answerSlowLink(continuePlay: false) }
                            button(BumpSoccerDuelText.slowContinue, prominent: true) { store.answerSlowLink(continuePlay: true) }
                        }
                    }
                    if let deadline = slow?.deadlineMs {
                        let left = Int(((deadline - store.estimatedServerNowMs) / 1000).rounded(.up))
                        Text(BumpSoccerDuelText.slowDeadline(left))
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
        case "ok": BumpSoccerDuelText.slowOpponentContinued
        case "no": BumpSoccerDuelText.slowOpponentQuit
        default: BumpSoccerDuelText.slowOpponentPicking
        }
    }

    private func myLine(_ server: String?, pending: Bool?) -> String {
        if server == "no" || pending == false { return BumpSoccerDuelText.slowQuit }
        return BumpSoccerDuelText.slowMineContinued
    }

    private func button(_ title: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(prominent ? Color.white : CheckTheme.primaryText)
                .frame(maxWidth: .infinity).frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(prominent ? BumpSoccerInk.me.opacity(0.9) : Color.white.opacity(0.10)))
                .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 장면(1:1)

extension BumpSoccerScene {
    /// 1:1 그림 재료 → 그릴 거리. 칩 '1:1' · 시작 연출 띠 '○○님과 1:1'.
    init(duel picture: BumpSoccerDuelPicture, opponentName: String) {
        self.init(backdrop: picture.backdrop, pose: picture.pose)
        ballVX = picture.ballVX
        ballVY = picture.ballVY
        leftKicking = picture.leftKicking
        rightKicking = picture.rightKicking
        leftAirborne = picture.leftAirborne
        rightAirborne = picture.rightAirborne
        tick = picture.tick
        phase = picture.phase
        phaseLeft = picture.phaseLeft
        introTicks = picture.introTicks
        goal = picture.goal.map { Goal(scorer: $0.scorer, own: $0.own, since: $0.since) }
        goldenSince = picture.goldenSince
        effects = picture.effects
        myGoals = picture.myGoals
        theirGoals = picture.theirGoals
        clockIsGolden = picture.golden
        clockText = Self.clock(seconds: picture.secondsLeft, golden: picture.golden)
        chipText = BumpSoccerNoticeText.duelChip
        introCaption = BumpSoccerDuelText.introCaption(opponentName)
        showsMeMarker = picture.showsMeMarker
        countdownDigit = picture.countdownDigit
    }
}

// MARK: - 키(1:1)

extension BumpSoccerDuelStore {
    /// 키 명령 하나(`BumpSoccerKeyRule`) → 1:1 입력. esc 는 1:1 에 없다(정지 없음 — 삼키기만).
    func apply(_ command: BumpSoccerKeyRule.Command) {
        switch command {
        case .press(let control, let code):
            switch control {
            case .left: setHeld(left: true, keyCode: code, down: true)
            case .right: setHeld(left: false, keyCode: code, down: true)
            case .jump: pressJump()
            case .kick: pressKick()
            case .escape: break
            }
        case .release(let control, let code):
            switch control {
            case .left: setHeld(left: true, keyCode: code, down: false)
            case .right: setHeld(left: false, keyCode: code, down: false)
            case .jump, .kick, .escape: break
            }
        }
    }
}
