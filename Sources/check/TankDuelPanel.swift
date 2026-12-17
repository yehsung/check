import AppKit
import CheckCore
import SwiftUI

// MARK: - 아잉 탱크 1:1 화면 — 대기창 몫(받은 신청 · 보낸 신청 · 상대 고르기 · 판돈 시트)
//
// 축구 1:1 대기창(`BumpSoccerDuelPanel` — 맥 0.4.7 한 모양 · 공용 `DuelLobbyKit` 부품)을 그대로 옮겼다. 1:1 몫은 서버 문이 열렸을 때만.
// 얼굴 규칙(12-06): 목록 · 대기방 · 신청 줄은 사진(공용 `DuelLobbyFace`), 판 무대는 캐릭터.

enum TankDuelPanelText {
    /// 보낸 신청 줄 가운데 글(인계 §4 ③ '💎10 · 답을 기다려요 · 31초' — 다른 1:1 대기창과 같은 글).
    static let outgoingWaiting = "답을 기다려요"

    /// 판돈 시트 확인 단추 — [신청] 게임의 같은 꼴('5 걸고 신청하기' · '판돈 없이 신청하기' — 언덕 · 테트리스 · 길건너와 같은 글, 인계 §5-1).
    static func challengeWithStake(_ stake: Int) -> String {
        stake <= 0 ? "\(TankDuelText.noStake) 신청하기" : "\(stake) 걸고 신청하기"
    }

    /// 신청 만료까지 남은 초(서버 보정 시계 기준 · 올림 · 0 아래로 안 내려간다).
    static func secondsLeft(expiresAtMs: Double, serverNowMs: Double) -> Int {
        max(0, Int(((expiresAtMs - serverNowMs) / 1000).rounded(.up)))
    }

    /// 줄 둘째 글의 판돈 마디 — 루비 그림 옆 숫자('5'), 판돈 없으면 '판돈 없이'.
    private static func stakeMark(_ stake: Int) -> String { stake > 0 ? "\(stake)" : TankDuelText.noStake }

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
    static func bandRecord(me: TankDuelLobbyMe?, rank: Int?) -> String? {
        guard let me, let wins = me.wins else { return nil }
        return TankDuelText.record(wins: wins, losses: me.losses ?? 0, draws: me.draws ?? 0) + (rank.map { " · \($0)등" } ?? "")
    }

    /// 내 루비 — 앱 한 값(호스트 `rubyBalance` — 다른 창 · 상점과 같은 값), 아직 모르면 로비 응답 값.
    @MainActor
    static func rubyBalance(_ store: TankDuelStore) -> Int? { store.host?.rubyBalance ?? store.lobby?.me?.rubyBalance }

    /// 옆 카드 큰 숫자 위 글.
    static let scoreCaption = "점수"

    /// 규칙 시트 문단 — 1:1 규칙 한 줄뿐(탱크는 연습이 없다 — #d_ykh6WskGW6Vy).
    static var rulesParagraphs: [String] { [TankDuelText.tagline] }

    /// 같은 그룹 막힘 거절 글인가(알림을 경고로 — 인계 §6). 그룹 이름 붙은 글 · 이름 없는 글 모두 같은 꼬리다.
    static func isGameBlockedNotice(_ text: String) -> Bool {
        text == GameBlockText.blockedFallback || text.hasSuffix("사람끼리는 할 수 없는 게임이에요")
    }
}

/// 규칙 시트 키 줄 하나('← →' · '이동').
struct TankDuelControlKey: Hashable {
    let keys: String
    let meaning: String
}

// MARK: - 대기창: 왼쪽 칸 ② ③(1:1)

/// ② 받은 신청 → ③ 보낸 신청 — 있을 때만 선다(§3). 받은 신청이 여러 건이면 한 카드에 줄로 · 머리 오른쪽 'N건'(인계 §4 ②).
struct TankDuelRequests: View {
    let store: TankDuelStore

    var body: some View {
        let invites = store.visibleInvites
        if !invites.isEmpty {
            DuelLobbySectionHeader(title: TankDuelText.incomingHeading,
                                   trailing: invites.count > 1 ? .caption(DuelLobbyText.count(items: invites.count)) : .none)
            DuelLobbyCard {
                ForEach(Array(invites.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { DuelLobbyRowDivider() }
                    TankDuelIncomingRow(store: store, row: row, blockReason: store.inviteBlockReason(row.matchId))
                }
            }
        }
        if let out = store.outgoing {
            DuelLobbySectionHeader(title: TankDuelText.outgoingHeading)
            DuelLobbyCard { TankDuelOutgoingRow(store: store, row: out) }
        }
    }
}

/// ② 받은 신청 줄 — 얼굴 · 이름 · '판돈 없이 · 42초' · [거절] [수락]. 남은 초는 잎 뷰에서만 흐른다(창이 안 보이면 멈춘다).
/// 〔GGL §6 · v2〕 수락이 `game_blocked`(같은 그룹 사람끼리)로 거절된 신청(`store.inviteBlockReason`)은 [거절]만 남기고 줄 아래
/// 자물쇠 + 까닭. 이 앱 엔진으로 받을 수 없는 신청(판 번호가 다름 — 옛 '업데이트 전' 글)도 [수락] 대신 같은 자리에 '앱 업데이트가 필요해요'.
struct TankDuelIncomingRow: View {
    let store: TankDuelStore
    let row: TankDuelInviteRow
    /// 서버가 거절한 받은 신청의 까닭(그룹 이름 — 지금 스토어 값). nil 이면 받을 수 있다.
    var blockReason: String? = nil

    var name: String { TankDuelText.displayName(row.from?.displayName) }

    /// 둘째 글 — 판돈 마디 · 이기면 · 남은 초(인계 §9 '42초').
    func line(serverNowMs now: Double) -> String {
        TankDuelPanelText.incomingLine(
            stake: row.stake,
            secondsLeft: row.expiresAtMs.map { TankDuelPanelText.secondsLeft(expiresAtMs: $0, serverNowMs: now) })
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
                        DuelLobbyButton(title: TankDuelText.decline, kind: .secondary, isEnabled: !store.isWorking) {
                            Task { await store.respond(matchID: row.matchId, accept: false) }
                        }
                        // [수락] 없음 — 서버가 수락을 거절한다(신청은 만료로 사라진다) · 또는 이 앱 판 번호로는 못 받는다.
                        if lockReason == nil {
                            DuelLobbyButton(title: TankDuelText.accept, kind: .primary,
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
struct TankDuelOutgoingRow: View {
    let store: TankDuelStore
    let row: TankDuelInviteRow

    var name: String { TankDuelText.displayName(row.to?.displayName) }

    func line(serverNowMs now: Double) -> String {
        TankDuelPanelText.outgoingLine(
            stake: row.stake,
            secondsLeft: row.expiresAtMs.map { TankDuelPanelText.secondsLeft(expiresAtMs: $0, serverNowMs: now) })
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
                DuelLobbyButton(title: TankDuelText.cancel, kind: .secondary, isEnabled: !store.isWorking) {
                    Task { await store.cancelChallenge() }
                }
            }
        }
    }
}

// MARK: - 대기창: 오른쪽 칸(상대)

/// ⑤ 기다리는 방(문이 열렸을 때만) → ⑥ 상대 고르기. 지금 대결 중 · 순위 칸은 이 게임에 없다(인계 §3 · §10).
struct TankDuelLobbyOthers: View {
    let store: TankDuelStore
    let loadsRooms: Bool
    /// [신청]을 누른 상대를 창 루트로 올린다 — 판돈 시트는 창 머리 아래에 서야 해서 줄이 직접 못 띄운다.
    let onChallenge: (TankDuelUserRow) -> Void
    let onCreateRoom: () -> Void

    var body: some View {
        let roomsShown = DuelRoomsSection.isAvailable()
        VStack(alignment: .leading, spacing: 0) {
            DuelRoomsSection(game: .tankDuel, onCreate: onCreateRoom, loadsRooms: loadsRooms, isFirst: true)
            TankDuelOpponentList(store: store, isFirst: !roomsShown, onChallenge: onChallenge)
        }
    }
}

/// ⑥ 상대 고르기 — 줄 순서는 스토어 한 곳(`visibleUsers` — 차단한 사람 빼고 같이 못 하는 사람은 맨 뒤 · §6). 빈 글은 지금 글 두 갈래.
struct TankDuelOpponentList: View {
    let store: TankDuelStore
    var isFirst = false
    let onChallenge: (TankDuelUserRow) -> Void

    /// 칸이 빌 때의 한 줄 — 로비를 못 받았으면 '연결을 확인해 주세요', 아니면 '지금 신청할 수 있는 사람이 없어요'(지금 글 그대로).
    @MainActor
    static func emptyText(_ store: TankDuelStore) -> String {
        store.lobbyLoadFailed ? TankDuelText.checkConnection : TankDuelText.noPeople
    }

    /// [신청]이 켜지는가 — 사람(`canBeChallenged` — 〔GGL v2〕 같은 그룹이라 '이 게임 못 함'이면 거짓) · 보낸 신청 없음 · 일 없음 · 판 맞음.
    @MainActor
    static func canChallenge(_ person: TankDuelUserRow, store: TankDuelStore) -> Bool {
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
                        TankDuelOpponentRow(person: person, canChallenge: Self.canChallenge(person, store: store),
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
struct TankDuelOpponentRow: View {
    let person: TankDuelUserRow
    let canChallenge: Bool
    let onChallenge: () -> Void

    /// 상태 글(옛 이름 옆 꼬리표 자리 — 첫 맞는 것 하나): 이 게임 못 함 > 앱 업데이트가 필요해요(`capable` 거짓 **또는 nil**) > 대결 중 >
    /// 집중 모드 > 근무 중 > 근무 안 함(0.4.6 #d_aDb0JFlIefFq — 옛 '없음'). 옛 '업데이트 전' · '집중 중'은 인계 §9 같은 글로.
    static func statusText(_ person: TankDuelUserRow) -> String? {
        if person.isGameBlocked { return DuelLobbyText.blockedStatus }
        if !(person.capable ?? false) { return DuelLobbyText.updateRequired }
        if person.inMatch == true { return TankDuelText.inMatch }
        if person.focusMode == true { return DuelLobbyText.focused }
        if person.isWorking == true { return TankDuelText.working }
        return DuelLobbyText.notWorking
    }

    /// 상태 글의 꼴 — 같이 못 하는 사람은 흐린 글, 근무 중은 초록 점 + 글(뜻 색), 나머지는 글 2. 글이 없으면 줄도 없다(옛 줄과 같다).
    static func rowLine(_ person: TankDuelUserRow) -> DuelLobbyRowLine? {
        guard let text = statusText(person) else { return nil }
        if person.isGameBlocked { return .muted(text) }
        if text == TankDuelText.working { return .working(text) }
        return .plain(text)
    }

    /// 〔GGL §6〕 이 게임을 못 하는 사람 줄은 흐리게(`DuelLobbyRow` 의 `dimmed` — 다른 게임 · 아이폰과 같은 0.55). 바쁜 줄은 흐리지 않는다.
    static func isDimmed(_ person: TankDuelUserRow) -> Bool { person.isGameBlocked }

    var body: some View {
        DuelLobbyRow(title: person.name, line: Self.rowLine(person), dimmed: Self.isDimmed(person),
                     face: {
                         DuelLobbyFace(name: person.name, userID: person.id, avatarURL: person.avatarUrl.flatMap(URL.init(string:)),
                                       characterHint: person.character, isWorking: person.isWorking == true)
                     }) {
            // 〔GGL v2〕 같이 못 하는 사람도 단추 글은 '신청' 그대로 꺼짐 — 까닭은 상태 글 자리에(인계 §6).
            DuelLobbyButton(title: TankDuelText.challenge, kind: .tint, isEnabled: canChallenge,
                            accessibilityLabel: "\(person.name)님에게 \(TankDuelNoticeText.gameName) \(TankDuelText.challenge)",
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
struct TankDuelStakeSheet: View {
    let store: TankDuelStore
    let target: TankDuelUserRow
    var scrolls = true
    let onClose: () -> Void

    @State private var selection: Int?

    /// [신청]이 시트를 여는가 — 서버 판돈이 둘 이상(옛 `TankDuelStakeRow` 가 서던 조건 `store.stakes.count > 1`).
    @MainActor
    static func isNeeded(_ store: TankDuelStore) -> Bool { store.stakes.count > 1 }

    /// 시트가 열릴 때 골라 둘 판돈 — 지난번 고른 값(`store.selectedStake`)이 서버 목록에 있을 때만, 아니면 고르지 않은 채.
    @MainActor
    static func initialStake(_ store: TankDuelStore) -> Int? {
        store.stakes.contains(store.selectedStake) ? store.selectedStake : nil
    }

    private var chosen: Int? { selection ?? Self.initialStake(store) }

    /// 시트가 떠 있는 사이 바뀐 그 사람 줄(대결 중이 됨 등) — 목록에서 사라졌으면 누른 때의 줄.
    private var current: TankDuelUserRow { store.visibleUsers.first { $0.id == target.id } ?? target }

    var body: some View {
        DuelStakeSheet(
            title: DuelLobbyText.challengeTitle(target.name),
            options: store.stakes.map { DuelStakeOption(stake: $0) },
            selection: Binding(get: { chosen }, set: { selection = $0 }),
            confirmTitle: { $0.map(TankDuelPanelText.challengeWithStake) ?? TankDuelText.challenge },
            isConfirmEnabled: TankDuelOpponentList.canChallenge(current, store: store),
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

