import SwiftUI
import CheckCore

// 1:1 알까기 — **대기창**(맥 0.4.7 한 모양 · 대표 결재 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로")과
// 대기창 시트 둘(판돈 · 규칙). 틀 · 부품은 공용 `DuelLobbyKit.swift` · `DuelLobbySheets.swift` · `DuelLobbyRooms.swift` 의 것이고,
// 시안 `.claude/mac-lobby-audit-1211/mock/shots/m-alkkagi.png` · 인계 `HANDOFF-0407-lobby.md` §3 · §10 의 칸을 세운다:
//   · 왼쪽 칸(나) = 그림 띠('4승 4패 0무 · 6위' · 내 루비) → 받은 신청(있을 때만 · 여러 건이면 한 카드에 줄로) → 보낸 신청(있을 때만)
//     → 연습('연습하기' 줄 하나 › — 한 맥에서 둘이, 고를 것이 없다).
//   · 오른쪽 칸(상대) = 기다리는 방(문이 열렸을 때만) → 상대 고르기 [도전] → 지금 대결 중(판이 있을 때만) → 알까기 순위(늘).
// 신청에는 **근무 조건이 없다**(서버가 근무를 안 본다) — 근무 여부는 줄 글자로만 말하고 [도전] 을 잠그지 않는다.
// Picker/Menu/TextField 를 쓰지 않는다(ImageRenderer 가 못 그린다). 정보는 글자로 말한다.
// 줄 순서는 스토어 한 곳(`visibleUsers` = 차단 거울 뺀 뒤 `sortedForLobby`)이 정한다 — 화면은 다시 줄 세우지 않는다.
// 판 화면(대국 · 결과 · 관전)은 이 파일 밖이다(지금 그대로) — 관전 판 머리 [규칙] 덮개(`AlkkagiRulesPrompt`)만 여기 남는다.

// MARK: - 대기창: 왼쪽 칸(나)

/// ① 그림 띠(내 전적 · 내 루비) → ② 받은 신청 → ③ 보낸 신청 → ④ 연습하기. 받은 · 보낸 칸은 있을 때만 선다(§3).
struct AlkkagiLobbyMine: View {
    let store: AlkkagiOnlineStore
    /// '연습하기' 줄 — 창 루트가 연습 판(한 맥 둘이)을 연다(지금 흐름 그대로).
    let onPractice: () -> Void

    var body: some View {
        let invites = store.visibleIncomingInvites
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbyHeroBand(art: .alkkagi,
                              record: AlkkagiRecordSource.bandLine(store),
                              trailing: .ruby(store.rubyBalance))
            if !invites.isEmpty {
                // 여러 건이면 한 카드에 줄로 · 머리 오른쪽 'N건'(인계 §4 ②).
                DuelLobbySectionHeader(title: AlkkagiText.incomingTitle,
                                       trailing: invites.count > 1 ? .caption(DuelLobbyText.count(items: invites.count)) : .none)
                DuelLobbyCard {
                    ForEach(Array(invites.enumerated()), id: \.element.id) { index, invite in
                        if index > 0 { DuelLobbyRowDivider() }
                        AlkkagiIncomingRow(store: store, invite: invite)
                    }
                }
            }
            if let outgoing = store.outgoing {
                DuelLobbySectionHeader(title: AlkkagiText.outgoingTitle)
                DuelLobbyCard { AlkkagiOutgoingRow(store: store, invite: outgoing) }
            }
            DuelLobbySectionHeader(title: DuelLobbyText.practice)
            // 고를 것이 없는 연습(한 맥에서 둘이 번갈아) — 줄 하나 ›(인계 §5-3). 누르면 지금 연습 판이 열린다.
            DuelLobbyCard {
                DuelLobbyLinkRow(title: AlkkagiText.practiceButton, line: AlkkagiText.practiceHelp,
                                 face: { AlkkagiPracticeFace() }, action: onPractice)
            }
        }
    }
}

/// 연습 줄 얼굴 — 시안 m-alkkagi 의 아잉이(황금 아잉 얼굴 40). 사람이 아니라 사람 id 는 없다.
private struct AlkkagiPracticeFace: View {
    var body: some View {
        DuelLobbyFace(name: AlkkagiText.practiceButton, userID: nil, characterHint: CharacterCatalog.goldAingID)
            .accessibilityHidden(true)
    }
}

/// ② 받은 신청 줄 — 얼굴 · 이름 · '3 · 이기면 +3 · 52초' · [거절] [수락]. 남은 초는 서버 보정 시계로 잎 뷰에서만 흐른다
/// (창이 안 보이면 멈춘다). 받을 수 없는 동안(바쁨 · 문 닫힘 · 앱 업데이트)은 두 단추가 꺼진다(지금 조건 그대로).
private struct AlkkagiIncomingRow: View {
    let store: AlkkagiOnlineStore
    let invite: AlkkagiInvite

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { _ in
            let left = AlkkagiText.secondsLeft(expiresAtMs: invite.expiresAtMs, serverNowMs: store.estimatedServerNowMs)
            DuelLobbyRow(
                title: invite.opponent.displayName,
                line: .ruby(stake: invite.stake ?? 0, text: AlkkagiText.incomingRowLine(stake: invite.stake, secondsLeft: left)),
                face: {
                    DuelLobbyFace(name: invite.opponent.displayName, userID: invite.opponent.id,
                                  avatarURL: invite.opponent.avatarURL.flatMap(URL.init(string:)),
                                  characterHint: invite.opponent.characterID)
                }
            ) {
                HStack(spacing: 6) {
                    DuelLobbyButton(title: AlkkagiText.decline, kind: .secondary, isEnabled: canRespond) {
                        Task { await store.respond(inviteID: invite.id, accept: false) }
                    }
                    DuelLobbyButton(title: AlkkagiText.accept, kind: .primary, isEnabled: canRespond) {
                        Task { await store.respond(inviteID: invite.id, accept: true) }
                    }
                }
            }
        }
    }

    private var canRespond: Bool { !store.isBusy && store.availability == .available }
}

/// ③ 보낸 신청 줄 — 얼굴 · 이름 · '10 · 답을 기다려요 · 31초' · [취소].
private struct AlkkagiOutgoingRow: View {
    let store: AlkkagiOnlineStore
    let invite: AlkkagiInvite

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { _ in
            let left = AlkkagiText.secondsLeft(expiresAtMs: invite.expiresAtMs, serverNowMs: store.estimatedServerNowMs)
            DuelLobbyRow(
                title: invite.opponent.displayName,
                line: .ruby(stake: invite.stake ?? 0, text: AlkkagiText.outgoingRowLine(stake: invite.stake, secondsLeft: left)),
                face: {
                    DuelLobbyFace(name: invite.opponent.displayName, userID: invite.opponent.id,
                                  avatarURL: invite.opponent.avatarURL.flatMap(URL.init(string:)),
                                  characterHint: invite.opponent.characterID)
                }
            ) {
                DuelLobbyButton(title: AlkkagiText.cancel, kind: .secondary, isEnabled: !store.isBusy) {
                    Task { await store.cancelChallenge() }
                }
            }
        }
    }
}

// MARK: - 대기창: 오른쪽 칸(상대)

/// ⑤ 기다리는 방(문이 열렸을 때만) → ⑥ 상대 고르기 → ⑦ 지금 대결 중(판이 있을 때만) → ⑧ 알까기 순위(늘).
struct AlkkagiLobbyOthers: View {
    let store: AlkkagiOnlineStore
    let loadsRooms: Bool
    /// [도전]을 누른 상대를 창 루트로 올린다 — 판돈 시트는 창 머리 아래에 서야 해서 줄이 직접 못 띄운다.
    let onChallenge: (AlkkagiLobbyUser) -> Void
    let onCreateRoom: () -> Void

    var body: some View {
        let roomsShown = DuelRoomsSection.isAvailable()
        VStack(alignment: .leading, spacing: 0) {
            DuelRoomsSection(game: .alkkagi, onCreate: onCreateRoom, loadsRooms: loadsRooms, isFirst: true)
            AlkkagiOpponentList(store: store, isFirst: !roomsShown, onChallenge: onChallenge)
            if !store.liveMatches.isEmpty {
                AlkkagiLiveSection(store: store)
            }
            AlkkagiRankSection(store: store)
        }
    }
}

/// ⑥ 상대 고르기 — 줄 순서는 스토어 한 곳(같이 못 하는 사람은 맨 뒤 · 흐리게 — §6). 빈 상태는 다섯 갈래(지금 글).
struct AlkkagiOpponentList: View {
    let store: AlkkagiOnlineStore
    var isFirst = false
    let onChallenge: (AlkkagiLobbyUser) -> Void

    /// 빈 상태 다섯 갈래(DF#12) — 사람 줄 대신 서는 한 줄. nil 이면 줄을 그린다.
    /// `.serverMissing`(문 닫힘 포함)이면 사람 줄 대신 '곧 열려요'다 — 문이 닫힌 동안 모든 줄이 `capable` 거짓이라 줄마다
    /// '앱 업데이트가 필요해요'로 잘못 보이는 것을 막는다(VC-8).
    enum EmptyState: Equatable {
        case soon, update, failed, loading, none

        var text: String {
            switch self {
            case .soon: return AlkkagiNoticeText.unavailable
            case .update: return AlkkagiNoticeText.updateMine
            case .failed: return AlkkagiText.usersLoadFailed
            case .loading: return AlkkagiText.loadingUsers
            case .none: return AlkkagiText.emptyUsers
            }
        }
    }

    @MainActor
    static func emptyState(_ store: AlkkagiOnlineStore) -> EmptyState? {
        switch store.availability {
        case .serverMissing: return .soon
        case .updateRequired: return .update
        case .available: break
        }
        guard store.visibleUsers.isEmpty else { return nil }
        if store.lobbyLoadFailed { return .failed }
        if !store.hasLoadedLobby { return .loading }
        return EmptyState.none
    }

    var body: some View {
        let empty = Self.emptyState(store)
        let users = empty == nil ? store.visibleUsers : []
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: AlkkagiText.lobbyTitle,
                                   trailing: users.isEmpty ? .none : .caption(DuelLobbyText.count(people: users.count)),
                                   isFirst: isFirst)
            DuelLobbyCard {
                if let empty {
                    DuelLobbyEmptyRow(text: empty.text, isLoading: empty == .loading)
                    if empty == .failed {
                        DuelLobbyButton(title: AlkkagiText.reloadUsers, systemImage: "arrow.clockwise", kind: .secondary,
                                        fillsWidth: true, isEnabled: !store.isBusy) {
                            Task { await store.refreshLobby() }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 14)
                    }
                } else {
                    ForEach(Array(users.enumerated()), id: \.element.id) { index, user in
                        if index > 0 { DuelLobbyRowDivider() }
                        AlkkagiOpponentRow(user: user, canChallenge: Self.canChallenge(user, store: store),
                                           onChallenge: { onChallenge(user) })
                    }
                }
            }
            // 〔GGL v2〕 같이 못 하는 사람이 하나라도 있으면 목록 아래 풀이 한 줄(§6).
            if users.contains(where: \.isGameBlocked) {
                DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
            }
        }
    }

    /// [도전] 을 여는 규칙(순수 — §5.3): 상대가 받을 수 있고(`canBeChallenged`) · 내가 바쁘지 않고 · 이 기기가 대결할 수 있다.
    /// 서버 게이트와 같은 뜻의 앞단 잠금일 뿐이다 — 근무 여부는 보지 않는다.
    @MainActor
    static func canChallenge(_ user: AlkkagiLobbyUser, store: AlkkagiOnlineStore) -> Bool {
        // 〔GGL v2〕 같은 그룹이라 함께 못 하는 상대는 `canBeChallenged` 가 뺀다(서버 로비 `game_blocked` — 보는 사람 기준).
        user.canBeChallenged && !store.isBusy && store.availability == .available
    }
}

/// 상대 줄 60 — 얼굴(+ 근무 점) · 이름 · 상태 글 · [도전] 틴트(못 거는 줄은 같은 단추 꺼진 꼴 — 글은 '도전' 그대로).
struct AlkkagiOpponentRow: View {
    let user: AlkkagiLobbyUser
    let canChallenge: Bool
    let onChallenge: () -> Void

    /// 상태 한 줄(순수 — §5.3): 이 게임 못 함 > 앱 업데이트가 필요해요 > 대결 중 > 집중 모드 > 근무 중 > "—".
    static func statusLine(_ user: AlkkagiLobbyUser) -> String {
        if user.isGameBlocked { return DuelLobbyText.blockedStatus }   // 〔GGL〕 안드로이드 판 14 알까기 부제 자리
        if !user.isCapable { return AlkkagiText.needsUpdate }
        if user.inMatch { return AlkkagiText.inMatch }
        if user.isFocused { return AlkkagiText.focusMode }
        return user.isWorking ? AlkkagiText.working : AlkkagiText.idle
    }

    /// 상태 글의 꼴 — 같이 못 하는 사람은 흐린 글, 근무 중은 초록 점 + 글(뜻 색), 나머지는 글 2.
    static func rowLine(_ user: AlkkagiLobbyUser) -> DuelLobbyRowLine {
        let text = statusLine(user)
        if user.isGameBlocked { return .muted(text) }
        if user.isCapable && !user.inMatch && !user.isFocused && user.isWorking { return .working(text) }
        return .plain(text)
    }

    var body: some View {
        DuelLobbyRow(title: user.displayName, line: Self.rowLine(user), dimmed: user.isGameBlocked,
                     face: {
                         DuelLobbyFace(name: user.displayName, userID: user.id,
                                       avatarURL: user.avatarURL.flatMap(URL.init(string:)),
                                       characterHint: user.characterID, isWorking: user.isWorking)
                     }) {
            // 〔GGL v2〕 같이 못 하는 사람도 단추 글은 '도전' 그대로 꺼짐 — 까닭은 상태 글 자리에(인계 §6).
            DuelLobbyButton(title: AlkkagiText.challenge, kind: .tint, isEnabled: canChallenge,
                            accessibilityLabel: "\(user.displayName)님에게 \(AlkkagiText.gameName) \(AlkkagiText.challenge)",
                            action: onChallenge)
        }
    }
}

/// ⑦ 지금 대결 중 — 겹친 얼굴 · '흑 vs 백' · '5 · 3분째 · 관전 2' · [관전]. 내가 낀 판은 서버가 뺀다(§3.7).
/// 관전 스위치가 꺼져 있으면 [관전] 이 꺼진다(지금은 숨김 — 같은 뜻: 누를 수 없다).
private struct AlkkagiLiveSection: View {
    let store: AlkkagiOnlineStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: AlkkagiText.liveTitle,
                                   trailing: .caption(DuelLobbyText.count(matches: store.liveMatches.count)))
            DuelLobbyCard {
                ForEach(Array(store.liveMatches.enumerated()), id: \.element.id) { index, live in
                    if index > 0 { DuelLobbyRowDivider() }
                    AlkkagiLiveRow(store: store, live: live)
                }
            }
        }
    }
}

/// 관전 줄 64. 흐른 시간(판이 열린 뒤 — 서버 보정 시계)은 잎 뷰에서만 흐른다. 시작 시각을 모르는 판은 그 마디를 뺀다.
private struct AlkkagiLiveRow: View {
    let store: AlkkagiOnlineStore
    let live: AlkkagiLiveMatch

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible || live.acceptedAt == nil)) { _ in
            let elapsed = live.acceptedAt.map { Int(max(0, store.estimatedServerNowMs / 1_000 - $0.timeIntervalSince1970)) }
            DuelLobbyWatchRow(
                title: DuelLobbyText.versus(live.black.displayName, live.white.displayName),
                line: .ruby(stake: live.stake ?? 0,
                            text: AlkkagiText.liveLine(stake: live.stake, elapsedSeconds: elapsed, watchers: live.watchers)),
                isWatchEnabled: store.spectatorFeaturesEnabled,
                faceA: {
                    DuelLobbyFace(name: live.black.displayName, userID: live.black.id,
                                  avatarURL: live.black.avatarURL.flatMap(URL.init(string:)),
                                  characterHint: live.black.characterID, size: 32)
                },
                faceB: {
                    DuelLobbyFace(name: live.white.displayName, userID: live.white.id,
                                  avatarURL: live.white.avatarURL.flatMap(URL.init(string:)),
                                  characterHint: live.white.characterID, size: 32)
                },
                onWatch: { store.watch(matchID: live.id) }
            )
        }
    }
}

/// ⑧ 알까기 순위 — 순위 · 얼굴 · 이름(+ '나') · 'W승 L패 D무' · 승점 값. 빈 · 불러오는 중 · 곧 열려요 글은 지금 글.
struct AlkkagiRankSection: View {
    let store: AlkkagiOnlineStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: AlkkagiText.rankTitle, trailing: .caption(AlkkagiText.rankHelp))
            DuelLobbyCard {
                if Self.emptyText(store) == nil, let board = store.ranking {
                    ForEach(Array(board.entries.enumerated()), id: \.element.id) { index, entry in
                        if index > 0 { DuelLobbyRowDivider() }
                        DuelLobbyRankRow(
                            rank: entry.rank,
                            name: entry.displayName,
                            isMe: isMe(entry),
                            line: AlkkagiText.record(wins: entry.wins, losses: entry.losses, draws: entry.draws),
                            value: AlkkagiText.pointsValue(entry.points),
                            face: {
                                DuelLobbyFace(name: entry.displayName, userID: entry.id,
                                              avatarURL: entry.avatarURL.flatMap(URL.init(string:)),
                                              characterHint: entry.characterID)
                            }
                        )
                    }
                } else {
                    DuelLobbyEmptyRow(text: Self.emptyText(store) ?? AlkkagiText.rankEmpty)
                }
            }
        }
    }

    private func isMe(_ entry: AlkkagiRankEntry) -> Bool {
        guard let myID = store.me?.id else { return false }
        return entry.id.lowercased() == myID.lowercased()
    }

    /// 순위 대신 서는 한 줄(줄을 그릴 수 있으면 nil): 곧 열려요(서버 옛판 · 순위 함수 없음) > 불러오는 중 > 없음.
    @MainActor
    static func emptyText(_ store: AlkkagiOnlineStore) -> String? {
        if store.rankingUnavailable || store.availability == .serverMissing { return AlkkagiText.rankSoon }
        guard let board = store.ranking else { return AlkkagiText.rankLoading }
        return board.entries.isEmpty ? AlkkagiText.rankEmpty : nil
    }
}

// MARK: - 전적 글자 한 출처

/// 전적 글자 — **한 출처**. 순위 응답의 `me` 가 로비 전적과 같을 때만 순위·승점을 함께 쓴다
/// (두 출처를 섞으면 "8승 3패 · 승점 +4" 같은 자기모순 문장이 뜬다 — 뒤집기 `ReversiRecordSource` · §4.5).
enum AlkkagiRecordSource {
    @MainActor
    static func consistentRank(_ store: AlkkagiOnlineStore) -> AlkkagiMyRank? {
        guard let mine = store.ranking?.me else { return nil }
        guard let record = store.record else { return mine }
        return mine.matches(record) ? mine : nil
    }

    /// 관전 판 머리 캡슐 "N승 N패 N무 · N위 · 승점 +N".
    @MainActor
    static func headerLine(_ store: AlkkagiOnlineStore) -> String {
        guard let mine = consistentRank(store) else { return AlkkagiText.record(store.record) }
        let record = AlkkagiText.record(wins: mine.wins, losses: mine.losses, draws: mine.draws)
        guard let rank = mine.rank else { return "\(record) · \(AlkkagiText.points(mine.points))" }
        return "\(record) · \(AlkkagiText.myRank(rank: rank, points: mine.points))"
    }

    /// 대기창 그림 띠 '내 전적' 딱지 "N승 N패 N무 · N위"(같은 한 출처 — 승점은 순위 칸이 말한다).
    @MainActor
    static func bandLine(_ store: AlkkagiOnlineStore) -> String {
        AlkkagiText.recordChip(record: store.record, mine: consistentRank(store))
    }
}

// MARK: - 대기창: 시트

/// 판돈 시트(인계 §5-1) — '<이름>님에게 신청' · '판돈을 고르세요' · [판돈 없이][💎3][💎5][💎10](서버 판돈 그대로) ·
/// 요약 '판돈 5 · 이기면 +5' · [취소] + ['5 걸고 도전하기']. **고르기와 신청이 갈려 있다** — 칸은 고르기만 하고 신청은
/// 확인 단추 한 곳에서만 나간다. **지난 값 미리 고름**: 고른 값은 `store.selectedStake` 에 기억하고 시트는 그 값을 골라 둔 채 열린다(D16).
/// 루비가 모자란 판돈은 흐리고 '루비가 모자라요' — 잔액을 모르면 막지 않는다(서버도 `insufficient` 로 막는다 — 앞단은 친절일 뿐이다).
struct AlkkagiStakeSheet: View {
    let store: AlkkagiOnlineStore
    let target: AlkkagiLobbyUser
    var scrolls = true
    let onClose: () -> Void

    @State private var selection: Int?

    private var chosen: Int { selection ?? store.selectedStake.rawValue }

    var body: some View {
        DuelStakeSheet(
            title: AlkkagiText.stakePromptTitle(name: target.displayName),
            subtitle: AlkkagiText.stakePromptCaption,
            options: store.offeredStakes.map {
                DuelStakeOption(stake: $0.rawValue, isAffordable: Self.affordable($0, balance: store.rubyBalance))
            },
            selection: Binding(get: { chosen }, set: { selection = $0 }),
            summary: AlkkagiText.stakePromptChosen,
            confirmTitle: { $0.map(AlkkagiText.challengeWithStake) ?? AlkkagiText.challenge },
            isConfirmEnabled: !store.isBusy,
            warning: AlkkagiStake(rawValue: chosen).map { Self.affordable($0, balance: store.rubyBalance) } == false
                ? AlkkagiText.stakeShortfall : nil,
            scrolls: scrolls,
            onCancel: onClose,
            onConfirm: { raw in
                guard let stake = AlkkagiStake(rawValue: raw) else { return }
                store.selectedStake = stake
                onClose()
                Task { await store.challenge(opponentID: target.id, stake: stake) }
            }
        )
    }

    /// 잔액 ≥ 판돈. 잔액을 모르면(nil) 막지 않는다.
    static func affordable(_ stake: AlkkagiStake, balance: Int?) -> Bool {
        guard let balance else { return true }
        return balance >= stake.rawValue
    }
}

/// 규칙 시트(인계 §5-2) — 머리 책 단추에서. 대기창에서 뺀 부제('숨겨 놓기 30초 · …') · 안내 글 + 옛 규칙 덮개의 다섯 줄,
/// 그리고 처음 한 번 따라 하기를 다시 여는 글 단추('처음 하는 알까기' — 알까기 코치는 이 단추에서 지금 그대로 연다).
struct AlkkagiRulesSheet: View {
    var scrolls = true
    let onClose: () -> Void
    let onCoach: () -> Void

    var body: some View {
        DuelRulesSheet(title: AlkkagiText.rulesTitle, scrolls: scrolls, content: {
            DuelRulesParagraph(text: AlkkagiText.subtitle)
            DuelRulesParagraph(text: AlkkagiText.lobbyCaption)
            ForEach(Array(AlkkagiText.rulesLines.enumerated()), id: \.offset) { index, line in
                DuelRulesParagraph(text: "\(index + 1). \(line)")
            }
            DuelLobbyTextButton(title: AlkkagiFirstTimeCoach.title, action: onCoach)
        }, onClose: onClose)
    }
}

// MARK: - 관전 판 규칙 덮개

/// 규칙 보기(관전 판 머리 [규칙] — §5.4 · 지금 그대로). 다섯 줄은 `AlkkagiText.rulesLines`(시험이 번호로 집는다).
/// 대기창의 규칙은 머리 책 단추 → `AlkkagiRulesSheet` 다.
struct AlkkagiRulesPrompt: View {
    let onClose: () -> Void

    var body: some View {
        ZStack {
            CheckTheme.panelElevated.opacity(0.93)
                .contentShape(Rectangle())
                .onTapGesture { onClose() }
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Label(AlkkagiText.rulesTitle, systemImage: "book.fill")
                        .font(.title3.weight(.bold))
                    Spacer()
                    ChessActionButton(title: AlkkagiText.close, icon: "xmark", style: .outline, height: 30,
                                      action: onClose)
                        .keyboardShortcut(.cancelAction)
                }
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(AlkkagiText.rulesLines.enumerated()), id: \.offset) { index, line in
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
            }
            .padding(26)
            .frame(width: 560)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(CheckTheme.panel))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(CheckTheme.border, lineWidth: 1))
        }
        .frame(width: ReversiWindowLayout.contentSize.width, height: ReversiWindowLayout.contentSize.height)
    }
}
