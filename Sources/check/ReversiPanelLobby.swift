import SwiftUI
import CheckCore

// 아잉 뒤집기 — **대기창(로비)**. 맥 0.4.7 부터 1:1 대기창 공용 틀(`DuelLobbyFrame` 820×600 · 머리 52 · 두 칸)에 뒤집기 칸을 세운다
// (대표 결재 #d_OXH1glyynva3 "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로" · 인계 `HANDOFF-0407-lobby.md` §3 · §4 · §10 뒤집기 줄 ·
// 시안 `mock/shots/m-reversi.png`). 0.4.6 의 세 열(상대 420 | 순위 340 | 오른쪽 400)과 가운데 작은 창 둘(판돈 · AI 색 고르기)을 걷었다.
//   · 왼쪽 칸 = 나: ① 그림 띠(내 전적 · 내 루비) → ② 받은 신청(있을 때만) → ③ 보낸 신청(있을 때만) → ④ 연습(AI 카드)
//   · 오른쪽 칸 = 상대: ⑤ 기다리는 방(서버가 방 문을 열었을 때만) → ⑥ 상대 고르기 → ⑦ 지금 대결 중(있을 때만) → ⑧ 아잉 뒤집기 순위
// 판돈은 [도전] 뒤 머리 아래 시트(`ReversiStakeSheet`), 규칙은 머리 책 → 시트(`ReversiRulesSheet` — ReversiPanelRules.swift)다.
// 신청에는 **근무 조건이 없다**(서버가 근무를 안 본다) — 근무 여부는 줄 글자로만 말하고 [도전] 을 잠그지 않는다.
//
// 초 단위 값(받은 · 보낸 신청 남은 초, 대결 흐른 시간)은 **잎**(`ReversiIncomingRow` · `ReversiOutgoingRow` · `ReversiLiveRow` 의
// TimelineView)만 읽는다 — 대기창과 창 루트는 시계를 읽지 않는다. 잎은 창이 안 보이면 멈춘다(`isWindowVisible`). 렌더 시험은 판 잎과
// 같은 문(`reversiPreviewNow` — 창 루트 `previewNow`)으로 "지금"을 고정한다(앱은 nil).

// MARK: - 대기창

/// 대기창 한 장 — 공용 틀(`DuelLobbyFrame` 820×600)에 뒤집기 칸을 세운다. 안내(`store.notice`)는 창 아래 알림 알약 하나다 —
/// 그룹 게임 잠그기 거절은 경고(.warning), 나머지는 안내. 방 칸 안내는 뒤집기 안내가 없을 때만(게임 것 먼저).
struct ReversiLobby: View {
    let store: ReversiStore
    /// 내 user id(소문자) — 순위표에서 내 줄을 칠한다. 모르면 nil(칠하지 않는다 — 지어내지 않는다).
    let myUserID: String?
    /// 앱은 true(칸마다 따로 스크롤). 렌더 시험은 false — ImageRenderer 는 ScrollView 안을 못 그린다.
    let scrolls: Bool
    let sheet: AnyView?
    @Binding var aiSide: Int
    let onDismissSheet: () -> Void
    let onChallenge: (ReversiUser) -> Void
    let onCreateRoom: () -> Void

    var body: some View {
        DuelLobbyFrame(
            title: ReversiText.title,
            onRules: { store.isRulesVisible = true },
            notice: ReversiLobbyNotice.from(store.notice) ?? DuelRoomsSection.notice(),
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
        // 내 전적 딱지 = 0.4.6 머리글 캡슐과 **한 출처**(`ReversiRecordSource.headerLine` — 순위 응답이 로비 전적과 같을 때만 순위 · 승점).
        DuelLobbyHeroBand(art: .reversi, record: ReversiRecordSource.headerLine(store), trailing: .ruby(store.rubyBalance),
                          recordHelp: ReversiText.rankHelp)
        // 받은 신청은 `visibleIncomingInvites` — 차단 거울을 거르고 지금 내 판과 같은 id 를 뺀 목록(시계를 읽지 않는다).
        let incoming = store.visibleIncomingInvites
        if !incoming.isEmpty {
            DuelLobbySectionHeader(title: DuelLobbyText.received,
                                   trailing: incoming.count > 1 ? .caption(DuelLobbyText.count(items: incoming.count)) : .none)
            DuelLobbyCard {
                ForEach(Array(incoming.enumerated()), id: \.element.id) { index, invite in
                    if index > 0 { DuelLobbyRowDivider() }
                    ReversiIncomingRow(store: store, invite: invite)
                }
            }
        }
        if let outgoing = store.outgoing {
            DuelLobbySectionHeader(title: DuelLobbyText.sent)
            DuelLobbyCard {
                ReversiOutgoingRow(store: store, outgoing: outgoing)
            }
        }
        DuelLobbySectionHeader(title: DuelLobbyText.practice)
        ReversiPracticeCard(store: store, side: $aiSide)
    }

    @ViewBuilder
    private var right: some View {
        DuelRoomsSection(game: .reversi, onCreate: onCreateRoom, loadsRooms: scrolls, isFirst: true)
        ReversiOpponentSection(store: store, isFirst: !DuelRoomsSection.isAvailable(), onChallenge: onChallenge)
        if !store.liveMatches.isEmpty {
            ReversiLiveSection(store: store)
        }
        ReversiRankSection(store: store, myUserID: myUserID)
    }
}

/// 뒤집기 안내 한 줄 → 대기창 알림 알약(순수 — 값으로 검증한다). 그룹 게임 잠그기 거절(이름 붙은 까닭 · 이름 없는 글)은 경고,
/// 나머지는 안내다(인계 §6 '내 신청이 막히면 아래 알림(경고)'). 받은 신청 수락이 막힌 것도 스토어가 줄을 가르지 않으므로 이 알림이다.
enum ReversiLobbyNotice {
    static func from(_ text: String?) -> DuelLobbyNotice? {
        guard let text else { return nil }
        let blocked = text.contains(GameBlockText.blockedFallback) || text.hasSuffix("사람끼리는 할 수 없는 게임이에요")
        return DuelLobbyNotice(text: text, kind: blocked ? .warning : .info)
    }
}

/// 대기창 줄의 얼굴 40(사진 → 캐릭터 → 머리글자) — 행이 이미 받은 착용값(`characterHint`)도 함께 넘긴다.
private struct ReversiLobbyFace: View {
    let user: ReversiUser
    var size: CGFloat = DuelLobbyLayout.faceSize
    var showsWorking = false

    var body: some View {
        DuelLobbyFace(name: user.displayName, userID: user.id, avatarURL: user.avatarURL.flatMap(URL.init(string:)),
                      characterHint: user.characterID, size: size, isWorking: showsWorking && user.isWorking)
    }
}

// MARK: - 왼쪽 칸: 받은 · 보낸 신청 · 연습

/// ② 받은 신청 줄 — '민수' · '💎10 · 이기면 +10 · 31초' · [거절][수락]. 남은 초를 읽는 **잎**이다(창이 안 보이면 멈춘다).
private struct ReversiIncomingRow: View {
    let store: ReversiStore
    let invite: ReversiInvite
    /// 스냅샷 전용 "지금"(창 루트 `previewNow`). 앱은 nil — 잎 시계를 쓴다.
    @Environment(\.reversiPreviewNow) private var previewNow

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { context in
            let now = previewNow ?? context.date
            DuelLobbyRow(
                title: invite.peer.displayName,
                tag: invite.peer.center,
                line: .ruby(stake: invite.stake,
                            text: ReversiText.incomingLine(stake: invite.stake, remaining: invite.expiresAt.timeIntervalSince(now))),
                face: { ReversiLobbyFace(user: invite.peer) }
            ) {
                HStack(spacing: 6) {
                    DuelLobbyButton(title: ReversiText.decline, kind: .secondary, isEnabled: !store.isBusy) {
                        Task { await store.respond(inviteID: invite.id, accept: false) }
                    }
                    DuelLobbyButton(title: ReversiText.accept, kind: .primary, isEnabled: !store.isBusy) {
                        Task { await store.respond(inviteID: invite.id, accept: true) }
                    }
                }
            }
        }
    }
}

/// ③ 보낸 신청 줄 — '서연' · '💎10 · 답을 기다려요 · 31초' · [취소]. 남은 초를 읽는 **잎**이다.
private struct ReversiOutgoingRow: View {
    let store: ReversiStore
    let outgoing: ReversiOutgoing
    @Environment(\.reversiPreviewNow) private var previewNow

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { context in
            let now = previewNow ?? context.date
            DuelLobbyRow(
                title: outgoing.peer.displayName,
                tag: outgoing.peer.center,
                line: .ruby(stake: outgoing.stake,
                            text: ReversiText.outgoingLine(stake: outgoing.stake, remaining: outgoing.expiresAt.timeIntervalSince(now))),
                face: { ReversiLobbyFace(user: outgoing.peer) }
            ) {
                DuelLobbyButton(title: ReversiText.cancel, kind: .secondary, isEnabled: !store.isBusy) {
                    Task { await store.cancelChallenge() }
                }
            }
        }
    }
}

/// ④ 연습 카드 — 'AI와 두기' · 'AI와 둔 판은 루비·전적·순위에 남지 않아요' · 돌 색 세 칸(흑 '먼저 둬요' · 백 '나중에 둬요' · 무작위) ·
/// [연습 시작]. 따로 뜨던 색 고르기 창(옛 `ReversiAIPrompt`)을 카드 하나로(인계 §5-3). 시작 조건은 지금 그대로 `canStartAIMatch`
/// (로비 · 판 없음 · 보낸 신청 없음 · 서버가 진행 중이라 말한 판 없음 · 왕복 없음). 난이도는 없다(옛 창에도 없었다).
struct ReversiPracticeCard: View {
    let store: ReversiStore
    @Binding var side: Int

    var body: some View {
        DuelLobbyPracticeCard(
            title: ReversiText.aiButton,
            line: ReversiText.aiInfo,
            levels: ReversiText.aiSides.map { DuelLobbyChoice(title: $0.name, detail: $0.detail) },
            level: $side,
            isStartEnabled: store.canStartAIMatch,
            face: { DuelLobbySymbolFace(systemImage: "cpu") },
            onStart: { store.startAIMatch(humanColor: ReversiText.aiColor(side: side)) }
        )
    }
}

// MARK: - 오른쪽 칸: 상대 고르기

/// ⑥ 상대 고르기 — 머리 '상대 고르기' · 'N명' + 카드(사람 줄 60). 정렬은 지금 그대로(신청할 수 있는 사람 — 근무 중 먼저 → 대결 중 →
/// 그 밖 → 같이 못 하는 사람 맨 뒤 · 서버 순서는 그 안에서 유지). 같이 못 하는 사람이 하나라도 있으면 목록 아래 풀이 한 줄(인계 §6).
/// 이 앱 · 서버 조합에서 뒤집기를 못 쓰면(옛 앱 · 서버 없음) 목록 대신 그 까닭 한 줄이다(0.4.6 그대로).
struct ReversiOpponentSection: View {
    let store: ReversiStore
    var isFirst = false
    /// [도전]을 누른 상대를 창 루트로 올린다 — 판돈 시트는 창 머리 아래에 서야 해서 줄이 직접 못 띄운다.
    let onChallenge: (ReversiUser) -> Void

    /// 차단한 사람은 빠져 있다(`visibleUsers`).
    private var sortedUsers: [ReversiUser] {
        store.visibleUsers.enumerated().sorted { lhs, rhs in
            let a = Self.rank(lhs.element), b = Self.rank(rhs.element)
            return a == b ? lhs.offset < rhs.offset : a < b
        }.map(\.element)
    }

    static func rank(_ user: ReversiUser) -> Int {
        if user.gameBlocked { return 4 }   // 〔GGL〕 못 하는 사람은 빼지 않고 맨 뒤
        if ReversiChallengeGate.isOpen(user) { return user.isWorking ? 0 : 1 }
        if user.inMatch { return 2 }
        return 3
    }

    /// 이 앱 · 서버 조합에서 아잉 뒤집기를 못 쓰는 까닭(쓸 수 있으면 nil).
    private var availabilityText: String? {
        switch store.availability {
        case .available: return nil
        case .updateRequired: return ReversiNoticeText.updateRequired
        case .serverMissing: return ReversiNoticeText.unavailable
        }
    }

    var body: some View {
        let blocked = availabilityText
        let users = blocked == nil ? sortedUsers : []
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: DuelLobbyText.opponents,
                                   trailing: users.isEmpty ? .none : .caption(DuelLobbyText.count(people: users.count)),
                                   isFirst: isFirst)
            DuelLobbyCard {
                if let blocked {
                    DuelLobbyEmptyRow(text: blocked)
                } else if users.isEmpty {
                    DuelLobbyEmptyRow(text: ReversiText.emptyUsers)
                }
                ForEach(Array(users.enumerated()), id: \.element.id) { index, user in
                    if index > 0 { DuelLobbyRowDivider() }
                    ReversiOpponentRow(user: user, isBusy: store.isBusy, onChallenge: { onChallenge(user) })
                }
            }
            // 〔GGL〕 못 하는 사람이 있으면 목록 아래 풀이 한 줄(0.4.6 뒤집기에만 있던 글 — 0.4.7 부터 공용 글).
            if users.contains(where: \.gameBlocked) {
                DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
            }
        }
    }
}

/// [도전] 을 열지 가르는 규칙(순수). 서버 게이트와 **같은 뜻**의 앞단 잠금일 뿐이다 — 근무 여부는 보지 않는다.
enum ReversiChallengeGate {
    static func isOpen(_ user: ReversiUser) -> Bool {
        user.isCapable && !user.inMatch && !user.focusMode && !user.gameBlocked   // 〔GGL〕 못 하는 사람은 신청 안 함
    }
}

/// 사람 줄 60 — 얼굴 40 + 근무 점 · 이름 + 지역 꼬리표 · 상태 글 · [도전] 틴트. 못 거는 줄은 같은 단추가 꺼진 꼴이다
/// (대결 중인 사람은 '대결 중', 나머지는 '도전' — 같이 못 하는 사람도 글을 '이 게임 못 함'으로 바꾸지 않는다, 인계 §6).
/// 0.4.6 의 자물쇠 칩(앱 업데이트 필요 · 대결 중 · 집중 모드)은 상태 글과 같은 말이라 걷고, 그 칩의 풀이를 꺼진 단추의 툴팁으로 옮겼다.
private struct ReversiOpponentRow: View {
    let user: ReversiUser
    let isBusy: Bool
    let onChallenge: () -> Void

    private var canChallenge: Bool { ReversiChallengeGate.isOpen(user) && !isBusy }

    /// 둘째 줄 꼴 — 글은 `ReversiText.status` 하나에서 온다(꼴만 여기서 고른다).
    private var line: DuelLobbyRowLine {
        let text = ReversiText.status(for: user)
        if user.gameBlocked { return .muted(text) }
        if user.isCapable, !user.inMatch, !user.focusMode, user.isWorking { return .working(text) }
        return .plain(text)
    }

    /// 사람 사정으로 못 거는 줄(옛 앱 · 대결 중 · 집중 모드)의 풀이 — 0.4.6 자물쇠 칩 툴팁 그대로. 열려 있으면 빈 글(툴팁 없음).
    private var lockedHelp: String {
        user.isCapable && !user.inMatch && !user.focusMode ? "" : ReversiText.challengeLockedHelp
    }

    var body: some View {
        DuelLobbyRow(title: user.displayName, tag: user.center, line: line, dimmed: user.gameBlocked,
                     face: { ReversiLobbyFace(user: user, showsWorking: true) }) {
            DuelLobbyButton(
                title: user.inMatch && !user.gameBlocked ? ReversiText.inMatch : ReversiText.challenge,
                kind: .tint, isEnabled: canChallenge,
                accessibilityLabel: "\(user.displayName)님에게 \(ReversiText.challenge)",
                action: onChallenge
            )
            .checkTooltip(lockedHelp)
        }
    }
}

// MARK: - 오른쪽 칸: 지금 대결 중

/// ⑦ 지금 대결 중 — 대결 중인 판이 있을 때만 선다(0.4.6 의 빈 상자 '지금 진행 중인 대결이 없어요'는 없앴다 · 인계 §3).
/// 줄 순서는 **서버 순서 그대로** — 여기서 다시 정렬하지 마라.
private struct ReversiLiveSection: View {
    let store: ReversiStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: DuelLobbyText.liveMatches,
                                   trailing: .caption(DuelLobbyText.count(matches: store.liveMatches.count)))
            DuelLobbyCard {
                ForEach(Array(store.liveMatches.enumerated()), id: \.element.id) { index, live in
                    if index > 0 { DuelLobbyRowDivider() }
                    ReversiLiveRow(
                        live: live,
                        isLive: store.isWindowVisible,
                        // ★ 스토어 판정(내 user id 가 줄에 있다)을 쓴다 — 로비가 그려질 때 `store.match` 는 늘 nil 이라
                        //   판 id 비교로는 내 판에도 [관전] 이 선다.
                        isMine: store.isMine(live),
                        // ★ 관전 입구의 잠금은 `watchUnavailable` **하나**로만 판정한다(깃발 겸업 금지).
                        canWatch: !store.watchUnavailable,
                        onWatch: { store.startWatching(matchID: live.id) }
                    )
                }
            }
        }
    }
}

/// 관전 줄 64 — 겹친 얼굴 32 둘 · 'A vs B' · '💎3 · 4분째 · 관전 2' · [관전](내 판이면 '내 판' 딱지).
/// 흐른 시간을 읽는 **잎**이다(창이 안 보이면 멈춘다).
private struct ReversiLiveRow: View {
    let live: ReversiLiveMatch
    let isLive: Bool
    let isMine: Bool
    let canWatch: Bool
    let onWatch: () -> Void
    @Environment(\.reversiPreviewNow) private var previewNow

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !isLive)) { context in
            let now = previewNow ?? context.date
            let title = DuelLobbyText.versus(live.a.displayName, live.b.displayName)
            let line = DuelLobbyRowLine.ruby(
                stake: live.stake,
                text: ReversiText.liveLine(stake: live.stake, elapsed: now.timeIntervalSince(live.startedAt),
                                           watchers: live.watchers)
            )
            if isMine {
                ReversiMyLiveRow(title: title, line: line,
                                 faceA: { ReversiLobbyFace(user: live.a, size: 32) },
                                 faceB: { ReversiLobbyFace(user: live.b, size: 32) })
            } else {
                DuelLobbyWatchRow(title: title, line: line, isWatchEnabled: canWatch,
                                  faceA: { ReversiLobbyFace(user: live.a, size: 32) },
                                  faceB: { ReversiLobbyFace(user: live.b, size: 32) },
                                  onWatch: onWatch)
            }
        }
    }
}

/// 내 판 관전 줄 — `DuelLobbyWatchRow` 와 같은 자리 · 같은 값에 오른쪽만 '내 판' 딱지(로비에 잠깐 보이는 틈 — 내 판은 관전하지 않는다).
private struct ReversiMyLiveRow<FaceA: View, FaceB: View>: View {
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
            DuelLobbyBadge(text: ReversiText.myMatch)
        }
        .padding(.horizontal, DuelLobbyLayout.rowInset)
        .frame(height: DuelLobbyLayout.watchRowHeight)
    }
}

// MARK: - 오른쪽 칸: 순위

/// ⑧ 아잉 뒤집기 순위 — 머리 '아잉 뒤집기 순위' · '승점 = 승 − 패'(+ 컷이 있으면 ' · M월 d일부터'). **행 순서는 스토어(= 서버) 그대로**다.
/// 갈래는 0.4.6 순위 열 그대로: 행이 있고 `rankingUnavailable` 이 아니면 행, 아니면 '순위는 곧 열려요'(서버에 순위가 아직 없다 —
/// 관전 잠금 깃발과 **다른 깃발**) · '순위를 불러오고 있어요'(아직 못 받음) · '아직 순위가 없어요'(받았는데 0행).
private struct ReversiRankSection: View {
    let store: ReversiStore
    let myUserID: String?

    private var caption: String {
        guard let since = store.ranking?.recordSince else { return ReversiText.rankHelp }
        return "\(ReversiText.rankHelp) · \(ReversiText.rankSince(since))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: ReversiText.rankTitle, trailing: .caption(caption))
            DuelLobbyCard {
                if !store.rankingUnavailable, let board = store.ranking, !board.entries.isEmpty {
                    ForEach(Array(board.entries.enumerated()), id: \.element.id) { index, entry in
                        if index > 0 { DuelLobbyRowDivider() }
                        DuelLobbyRankRow(rank: entry.rank, name: entry.user.displayName, isMe: isMe(entry),
                                         line: ReversiText.record(wins: entry.wins, losses: entry.losses, draws: entry.draws),
                                         value: ReversiText.signedPoints(entry.points)) {
                            ReversiLobbyFace(user: entry.user)
                        }
                        // 보이스오버: 한 줄이 한 문장("2 지우 +3 5승 2패 1무").
                        .accessibilityElement(children: .combine)
                    }
                } else {
                    DuelLobbyEmptyRow(text: emptyText)
                }
            }
        }
    }

    private func isMe(_ entry: ReversiRankEntry) -> Bool {
        guard let myUserID else { return false }
        return entry.user.id.lowercased() == myUserID.lowercased()
    }

    private var emptyText: String {
        if store.rankingUnavailable { return ReversiText.rankSoon }
        if store.ranking == nil { return ReversiText.rankLoading }
        return ReversiText.rankEmpty
    }
}

// MARK: - 판돈 시트

/// 판돈 시트 — [도전]을 누르면 창 머리 바로 아래로 내려온다(인계 §5-1 · 옛 가운데 작은 창 `ReversiStakePrompt` 자리).
///
/// 0.4.6 흐름 그대로: 시트는 **아무 판돈도 안 골라진 채** 열린다 · 판돈 칸은 **고르기만** 한다(같은 칸을 다시 누르면 해제) · 확인 단추
/// '[N 걸고 도전하기]'를 눌러야 신청이 나간다. Esc · 바깥 클릭 · [취소]가 같은 문이다. 판돈 칸은 서버 `stakes` 그대로(0 이 있을 때만 맨 앞
/// '판돈 없이'). 루비가 모자란 칸은 흐리고 못 누르며, 고른 판돈이 모자라게 되면(시트가 떠 있는 동안 잔액이 줄면) 빨간 '루비가 모자라요'
/// 한 줄이 서고 확인 단추가 꺼진다 — 잔액을 모르면(nil) 막지 않는다. 신청할 때 고른 값을 `store.selectedStake` 에 적는다.
/// 도움 줄은 없다(0.4.6 판돈 창에도 없었다). **`Menu`·`Picker` 를 쓰지 않는다** — ImageRenderer 가 그 자리를 못 그린다.
struct ReversiStakeSheet: View {
    let store: ReversiStore
    let target: ReversiUser
    let scrolls: Bool
    let onClose: () -> Void

    /// 이 시트에서 고른 판돈. **시트가 뜰 때마다 새로 만들어진다**(`stakeTarget` 이 nil → 값으로 바뀌며 뷰가 새로 선다).
    @State private var selected: ReversiStake?

    init(store: ReversiStore, target: ReversiUser, initialSelection: ReversiStake?, scrolls: Bool, onClose: @escaping () -> Void) {
        self.store = store
        self.target = target
        self.scrolls = scrolls
        self.onClose = onClose
        _selected = State(initialValue: initialSelection)
    }

    /// 이 판돈을 걸 수 있는가. **잔액을 모르면(nil) 막지 않는다**.
    private func affordable(_ stake: ReversiStake) -> Bool {
        guard let balance = store.rubyBalance else { return true }
        return balance >= stake.rawValue
    }

    var body: some View {
        // 서버 stakes 그대로(0 = 판돈 없이, 그룹 개편 DU-04).
        let offered = store.offeredStakes
        DuelStakeSheet(
            title: ReversiText.stakePromptTitle(name: target.displayName),
            subtitle: ReversiText.stakePromptCaption,
            options: offered.map { DuelStakeOption(stake: $0.rawValue, isAffordable: affordable($0)) },
            selection: Binding(
                get: { selected?.rawValue },
                set: { tapped in
                    // 고르기만 한다 — 신청은 확인 단추가 보낸다. 같은 칸을 다시 누르면 해제.
                    guard let tapped, let stake = ReversiStake(rawValue: tapped) else { return }
                    selected = selected == stake ? nil : stake
                }
            ),
            summary: { ReversiText.stakePromptChosen($0) },
            confirmTitle: { stake in stake.map(ReversiText.challengeWithStake) ?? ReversiText.challenge },
            isConfirmEnabled: !store.isBusy,
            warning: selected.flatMap { affordable($0) ? nil : ReversiText.stakeShortfall },
            scrolls: scrolls,
            onCancel: onClose,
            onConfirm: { raw in
                guard let stake = ReversiStake(rawValue: raw), affordable(stake), !store.isBusy else { return }
                store.selectedStake = stake
                onClose()
                Task { await store.challenge(userID: target.id) }
            }
        )
    }
}
