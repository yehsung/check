import AppKit
import SwiftUI
import CheckCore

// MARK: - 1:1 길건너 대기창(로비)
//
// 맥 0.4.7 부터 1:1 대기창 공용 틀(`DuelLobbyFrame` 820×600 · 머리 52 · 두 칸)에 길건너 칸을 세운다(대표 결재 #d_OXH1glyynva3
// "시안대로 맞추고, 게임 창은 어둡게, 맥 전체를 라벤더로" · 인계 `HANDOFF-0407-lobby.md` §3 · §4 · §10 길건너 줄 · 시안 `mock/shots/m-crossy.png`).
// 0.4.6 의 두 열([방│상대 고르기│순위] 탭 360 | 오른쪽 240 — 내 전적 · 받은/보낸 신청 · '이렇게 겨뤄요')과 가운데 판돈 덮개를 걷었다.
//   · 왼쪽 칸 = 나: ① 그림 띠(내 전적 · 내 루비) → ② 받은 신청(있을 때만) → ③ 보낸 신청(있을 때만). 연습은 없다(칸째 뺀다).
//   · 오른쪽 칸 = 상대: ⑤ 기다리는 방(서버가 방 문을 열었을 때만) → ⑥ 상대 고르기 → ⑧ 길건너 순위. 관전이 없으므로(Q1) ⑦ '지금 대결 중'은 없다.
// 판돈은 [신청] 뒤 머리 아래 시트(`CrossyDuelStakeSheet`), 규칙은 머리 책 → 시트(`CrossyDuelRulesSheet` — 0.4.6 '이렇게 겨뤄요' 카드 ·
// 머리 부제 · 상대 목록 안내 글을 모았다). 안내(`store.notice`)는 창 아래 알림 알약 하나다.
// 스토어의 공개 표면(`visibleUsers` · `visibleIncomingInvites` · `outgoing` · `record` · `ranking` · `challenge` · `respond` ·
// `cancelChallenge` · `refreshLobby`)만 읽고 부른다. 신청에는 **근무 조건이 없다**(서버가 근무를 안 본다).
//
// 초 단위 값(받은 · 보낸 신청 남은 초)은 **잎**(`CrossyDuelIncomingRow` · `CrossyDuelOutgoingRow` 의 TimelineView)만 읽는다 — 대기창과
// 창 루트는 시계를 읽지 않는다. 잎은 창이 안 보이면 멈추고(`isWindowVisible`), "지금"은 스토어 시계(`store.clock` — 0.4.6 카운트다운과
// 같은 문, 렌더 시험은 고정 시계)다.

/// 대기창 한 장 — 공용 틀(`DuelLobbyFrame` 820×600)에 길건너 칸을 세운다. 안내는 창 아래 알림 알약 하나 — 그룹 게임 잠그기 거절은
/// 경고(.warning), 나머지는 안내. 방 칸 안내는 길건너 안내가 없을 때만(게임 것 먼저).
struct CrossyDuelLobby: View {
    let store: CrossyDuelStore
    /// 내 user id(소문자) — 순위표에서 내 줄을 칠한다. 모르면 nil(칠하지 않는다 — 지어내지 않는다).
    let myUserID: String?
    /// 앱은 true(칸마다 따로 스크롤). 렌더 시험은 false — ImageRenderer 는 ScrollView 안을 못 그린다.
    let scrolls: Bool
    let sheet: AnyView?
    let onRules: () -> Void
    let onDismissSheet: () -> Void
    let onChallenge: (CrossyDuelUser) -> Void
    let onCreateRoom: () -> Void

    var body: some View {
        DuelLobbyFrame(
            title: CrossyDuelText.title,
            onRules: onRules,
            notice: CrossyDuelLobbyNotice.from(store.notice) ?? DuelRoomsSection.notice(),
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
        // 내 전적 딱지 = 0.4.6 머리글 캡슐과 **한 출처**(`CrossyDuelRecordSource.headerLine` — 순위 응답이 로비 전적과 같을 때만 등수).
        DuelLobbyHeroBand(art: .crossy, record: CrossyDuelRecordSource.headerLine(store), trailing: .ruby(store.rubyBalance),
                          recordHelp: CrossyDuelText.rankHelp)
        // 받은 신청은 `visibleIncomingInvites` — 차단 거울을 거르고 지금 내 판과 같은 id 를 뺀 목록(시계를 읽지 않는다).
        let incoming = store.visibleIncomingInvites
        if !incoming.isEmpty {
            DuelLobbySectionHeader(title: DuelLobbyText.received,
                                   trailing: incoming.count > 1 ? .caption(DuelLobbyText.count(items: incoming.count)) : .none)
            DuelLobbyCard {
                ForEach(Array(incoming.enumerated()), id: \.element.id) { index, invite in
                    if index > 0 { DuelLobbyRowDivider() }
                    CrossyDuelIncomingRow(store: store, invite: invite)
                }
            }
        }
        if let outgoing = store.outgoing {
            DuelLobbySectionHeader(title: DuelLobbyText.sent)
            DuelLobbyCard {
                CrossyDuelOutgoingRow(store: store, invite: outgoing)
            }
        }
    }

    @ViewBuilder
    private var right: some View {
        DuelRoomsSection(game: .crossyDuel, onCreate: onCreateRoom, loadsRooms: scrolls, isFirst: true)
        CrossyDuelOpponentSection(store: store, isFirst: !DuelRoomsSection.isAvailable(), onChallenge: onChallenge)
        CrossyDuelRankSection(store: store, myUserID: myUserID)
    }
}

/// 길건너 안내 한 줄 → 대기창 알림 알약(순수 — 값으로 검증한다). 그룹 게임 잠그기 거절(이름 붙은 까닭 · 이름 없는 글)은 경고,
/// 나머지는 안내다(인계 §6 '내 신청이 막히면 아래 알림(경고)'). 받은 신청 수락이 막힌 것도 스토어가 줄을 가르지 않으므로 이 알림이다.
enum CrossyDuelLobbyNotice {
    static func from(_ text: String?) -> DuelLobbyNotice? {
        guard let text else { return nil }
        let blocked = text.contains(GameBlockText.blockedFallback) || text.hasSuffix("사람끼리는 할 수 없는 게임이에요")
        return DuelLobbyNotice(text: text, kind: blocked ? .warning : .info)
    }
}

/// 내 전적 글(그림 띠 왼쪽 아래 딱지 · 판 단계 머리글이 쓰던 캡슐 글) — 로비 전적이 권위다. 순위 응답의 내 줄이 **같은 전적**일 때만
/// 등수를 덧붙인다(두 출처를 섞지 않는다). 0.4.6 머리글 캡슐 `recordLine` 그대로.
enum CrossyDuelRecordSource {
    @MainActor
    static func headerLine(_ store: CrossyDuelStore) -> String {
        let record = CrossyDuelText.record(store.record)
        guard let mine = store.ranking?.me, let rank = mine.rank, let held = store.record,
              mine.wins == held.wins, mine.losses == held.losses, mine.draws == held.draws
        else { return record }
        return "\(record) · \(rank)위"
    }
}

/// 대기창 줄의 얼굴 40(사진 → 캐릭터 → 머리글자) — 행이 이미 받은 착용값(`characterHint`)도 함께 넘긴다.
private struct CrossyDuelLobbyFace: View {
    let user: CrossyDuelUser
    var showsWorking = false

    var body: some View {
        DuelLobbyFace(name: user.displayName, userID: user.id, avatarURL: user.avatarURL.flatMap(URL.init(string:)),
                      characterHint: user.characterID, isWorking: showsWorking && user.isWorking)
    }
}

// MARK: - 왼쪽 칸: 받은 · 보낸 신청

/// ② 받은 신청 줄 — '민수' · '💎5 · 이기면 +5 · 48초' · [거절][수락]. 남은 초를 읽는 **잎**이다(창이 안 보이면 멈춘다).
/// 여러 건이면 한 카드에 줄로(0.4.6 '최신 하나 + 외 N건' → 칸 머리 'N건').
private struct CrossyDuelIncomingRow: View {
    let store: CrossyDuelStore
    let invite: CrossyDuelInvite

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { _ in
            DuelLobbyRow(
                title: invite.peer.displayName,
                line: .ruby(stake: invite.stake,
                            text: CrossyDuelText.incomingLine(stake: invite.stake,
                                                              remaining: invite.expiresAt.timeIntervalSince(store.clock()))),
                face: { CrossyDuelLobbyFace(user: invite.peer) }
            ) {
                HStack(spacing: 6) {
                    DuelLobbyButton(title: CrossyDuelText.decline, kind: .secondary, isEnabled: !store.isBusy) {
                        Task { await store.respond(inviteID: invite.id, accept: false) }
                    }
                    DuelLobbyButton(title: CrossyDuelText.accept, kind: .primary, isEnabled: !store.isBusy) {
                        Task { await store.respond(inviteID: invite.id, accept: true) }
                    }
                }
            }
        }
    }
}

/// ③ 보낸 신청 줄 — '서연' · '💎10 · 답을 기다려요 · 31초' · [취소]. 남은 초를 읽는 **잎**이다.
private struct CrossyDuelOutgoingRow: View {
    let store: CrossyDuelStore
    let invite: CrossyDuelInvite

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !store.isWindowVisible)) { _ in
            DuelLobbyRow(
                title: invite.peer.displayName,
                line: .ruby(stake: invite.stake,
                            text: CrossyDuelText.outgoingLine(stake: invite.stake,
                                                              remaining: invite.expiresAt.timeIntervalSince(store.clock()))),
                face: { CrossyDuelLobbyFace(user: invite.peer) }
            ) {
                DuelLobbyButton(title: CrossyDuelText.cancel, kind: .secondary, isEnabled: !store.isBusy) {
                    Task { await store.cancelChallenge() }
                }
            }
        }
    }
}

// MARK: - 오른쪽 칸: 상대 고르기

/// ⑥ 상대 고르기 — 머리 '상대 고르기' · 'N명' + 카드(사람 줄 60). **서버 정렬 그대로**(스토어가 같이 못 하는 사람을 맨 뒤로 둔다 —
/// 여기서 다시 줄 세우지 않는다). 같이 못 하는 사람이 하나라도 있으면 목록 아래 풀이 한 줄(인계 §6).
/// 목록이 비면 그 까닭 한 줄(옛 앱 · 서버 없음 · 못 받음 · 빈 목록 · 불러오는 중 — 0.4.6 글 그대로), 못 받았으면 [다시 불러오기].
struct CrossyDuelOpponentSection: View {
    let store: CrossyDuelStore
    var isFirst = false
    /// [신청]을 누른 상대를 창 루트로 올린다 — 판돈 시트는 창 머리 아래에 서야 해서 줄이 직접 못 띄운다.
    let onChallenge: (CrossyDuelUser) -> Void

    var body: some View {
        let users = store.visibleUsers
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: DuelLobbyText.opponents,
                                   trailing: users.isEmpty ? .none : .caption(DuelLobbyText.count(people: users.count)),
                                   isFirst: isFirst)
            DuelLobbyCard {
                if users.isEmpty {
                    if store.lobbyLoadFailed, store.availability == .available {
                        CrossyDuelLobbyReloadRow(text: emptyText, title: CrossyDuelText.reloadUsers) {
                            Task { await store.refreshLobby() }
                        }
                    } else {
                        DuelLobbyEmptyRow(text: emptyText)
                    }
                }
                ForEach(Array(users.enumerated()), id: \.element.id) { index, user in
                    if index > 0 { DuelLobbyRowDivider() }
                    CrossyDuelOpponentRow(user: user, isEnabled: canChallenge(user), onChallenge: { onChallenge(user) })
                }
            }
            // 〔GGL〕 못 하는 사람이 있으면 목록 아래 풀이 한 줄(0.4.6 뒤집기에만 있던 글 — 0.4.7 부터 공용 글).
            if users.contains(where: \.gameBlocked) {
                DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
            }
        }
    }

    /// [신청] — 서버가 어차피 거절할 상대(구버전 · 대결 중 · 집중)만 끈다. **근무 여부는 보지 않는다**(선게이트 금지).
    private func canChallenge(_ user: CrossyDuelUser) -> Bool {
        // 〔GGL v2〕 같은 그룹이라 함께 못 하는 상대는 `canBeChallenged` 가 뺀다(서버 로비 `game_blocked` — 보는 사람 기준).
        user.canBeChallenged && !store.isBusy && store.availability == .available
    }

    private var emptyText: String {
        switch store.availability {
        case .updateRequired: return CrossyDuelNoticeText.updateMine
        case .serverMissing: return CrossyDuelNoticeText.unavailable
        case .available: break
        }
        if store.lobbyLoadFailed { return CrossyDuelText.usersLoadFailed }
        return store.hasLoadedLobby ? CrossyDuelText.emptyUsers : CrossyDuelText.loadingUsers
    }
}

/// 사람 줄 60 — 얼굴 40 + 근무 점 · 이름 · 상태 글 · [신청] 틴트. 못 거는 줄은 같은 단추가 꺼진 꼴이다(대결 중인 사람은 '대결 중',
/// 나머지는 '신청' — 같이 못 하는 사람도 글을 '이 게임 못 함'으로 바꾸지 않는다, 인계 §6). 같이 못 하는 사람 줄은 흐림 0.55.
private struct CrossyDuelOpponentRow: View {
    let user: CrossyDuelUser
    let isEnabled: Bool
    let onChallenge: () -> Void

    /// 둘째 줄 꼴 — 글은 `CrossyDuelText.status` 하나에서 온다(꼴만 여기서 고른다).
    private var line: DuelLobbyRowLine {
        let text = CrossyDuelText.status(for: user)
        if user.gameBlocked { return .muted(text) }
        if user.canBeChallenged, user.isWorking { return .working(text) }
        return .plain(text)
    }

    var body: some View {
        DuelLobbyRow(title: user.displayName, line: line, dimmed: user.gameBlocked,
                     face: { CrossyDuelLobbyFace(user: user, showsWorking: true) }) {
            DuelLobbyButton(
                title: user.inMatch && !user.gameBlocked ? CrossyDuelText.inMatch : CrossyDuelText.challenge,
                kind: .tint, isEnabled: isEnabled,
                accessibilityLabel: "\(user.displayName)님에게 \(CrossyDuelText.challenge)",
                action: onChallenge
            )
        }
    }
}

/// 목록을 못 받았을 때(빈 목록) 카드 한 줄 — 연결 안내 + [다시 불러오기](0.4.6 빈 글 아래 단추 그대로 · 오목 대기창과 같은 꼴).
private struct CrossyDuelLobbyReloadRow: View {
    let text: String
    let title: String
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DuelLobbyTheme.label2)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            DuelLobbyButton(title: title, systemImage: "arrow.clockwise", kind: .secondary, action: action)
        }
        .padding(.horizontal, DuelLobbyLayout.rowInset)
        .frame(minHeight: DuelLobbyLayout.rowHeight)
    }
}

// MARK: - 오른쪽 칸: 순위

/// ⑧ 길건너 순위 — 머리 '길건너 순위' · '승점 = 승 − 패'(+ 컷이 있으면 ' · M월 d일부터'). **행 순서는 스토어(= 서버) 그대로**다.
/// 빈 글은 0.4.6 [순위] 탭 그대로: '순위는 곧 열려요'(서버에 순위가 아직 없다) · '순위를 불러오고 있어요'(아직 못 받음) ·
/// '아직 순위가 없어요'(받았는데 0행). 불러오기는 스토어가 한다(창이 보일 때 · 60초 주기 · 내 판이 끝날 때).
private struct CrossyDuelRankSection: View {
    let store: CrossyDuelStore
    let myUserID: String?

    private var caption: String {
        guard let since = store.ranking?.recordSince else { return CrossyDuelText.rankHelp }
        return "\(CrossyDuelText.rankHelp) · \(CrossyDuelText.rankSince(since))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: CrossyDuelText.rankTitle, trailing: .caption(caption))
            DuelLobbyCard {
                if let board = store.ranking, !board.entries.isEmpty {
                    ForEach(Array(board.entries.enumerated()), id: \.element.id) { index, entry in
                        if index > 0 { DuelLobbyRowDivider() }
                        DuelLobbyRankRow(rank: entry.rank, name: entry.user.displayName, isMe: entry.user.id == myUserID,
                                         line: CrossyDuelText.record(wins: entry.wins, losses: entry.losses, draws: entry.draws),
                                         value: CrossyDuelText.signedPoints(entry.points)) {
                            CrossyDuelLobbyFace(user: entry.user)
                        }
                        // 보이스오버: 한 줄이 한 문장("2 준호 +5 8승 2패 1무").
                        .accessibilityElement(children: .combine)
                    }
                } else {
                    DuelLobbyEmptyRow(text: emptyText)
                }
            }
        }
    }

    private var emptyText: String {
        if store.rankingUnavailable { return CrossyDuelText.rankSoon }
        guard store.ranking != nil else { return CrossyDuelText.rankLoading }
        return CrossyDuelText.rankEmpty
    }
}

// MARK: - 판돈 시트

/// 판돈 시트 — [신청]을 누르면 창 머리 바로 아래로 내려온다(인계 §5-1 · 옛 가운데 덮개 `CrossyDuelStakePrompt` 자리).
///
/// 0.4.6 흐름 그대로: 시트는 **아무 판돈도 안 골라진 채** 열린다 · 판돈 칸은 **고르기만** 한다(같은 칸을 다시 누르면 해제) · 확인 단추
/// '[N 걸고 신청하기]'를 눌러야 신청이 나간다. Esc · 바깥 클릭 · [취소]가 같은 문이다. 판돈 칸은 서버 `stakes` 그대로(0 이 있을 때만 맨 앞
/// '판돈 없이'). 루비가 모자란 칸은 흐리고 못 누르며(공용 고르기 칸), 고른 판돈이 모자라게 되면(시트가 떠 있는 동안 잔액이 줄면) 빨간
/// '루비가 모자라요' 한 줄이 서고 확인 단추가 꺼진다 — 잔액을 모르면(nil) 막지 않는다(서버가 판정한다). 도움 줄은 없다(0.4.6 덮개에도 없었다).
/// **`Menu`·`Picker` 를 쓰지 않는다** — ImageRenderer 가 그 자리를 못 그린다.
struct CrossyDuelStakeSheet: View {
    let store: CrossyDuelStore
    let target: CrossyDuelUser
    let scrolls: Bool
    let onClose: () -> Void

    /// 이 시트에서 고른 판돈. **시트가 뜰 때마다 새로 만들어진다**(`stakeTarget` 이 nil → 값으로 바뀌며 뷰가 새로 선다).
    @State private var selected: CrossyDuelStake?

    init(store: CrossyDuelStore, target: CrossyDuelUser, initialSelection: CrossyDuelStake?, scrolls: Bool,
         onClose: @escaping () -> Void) {
        self.store = store
        self.target = target
        self.scrolls = scrolls
        self.onClose = onClose
        _selected = State(initialValue: initialSelection)
    }

    /// 이 판돈을 걸 수 있는가. **잔액을 모르면(nil) 막지 않는다**.
    private func affordable(_ stake: CrossyDuelStake) -> Bool {
        guard let balance = store.rubyBalance else { return true }
        return balance >= stake.rawValue
    }

    var body: some View {
        // 서버 stakes 그대로(0 = 판돈 없이, 그룹 개편 DU-04).
        let offered = store.offeredStakes
        DuelStakeSheet(
            title: CrossyDuelText.stakePromptTitle(name: target.displayName),
            subtitle: CrossyDuelText.stakePromptCaption,
            options: offered.map { DuelStakeOption(stake: $0.rawValue, isAffordable: affordable($0)) },
            selection: Binding(
                get: { selected?.rawValue },
                set: { tapped in
                    // 고르기만 한다 — 신청은 확인 단추가 보낸다. 같은 칸을 다시 누르면 해제.
                    guard let tapped, let stake = CrossyDuelStake(rawValue: tapped) else { return }
                    selected = selected == stake ? nil : stake
                }
            ),
            summary: { CrossyDuelText.stakePromptChosen($0) },
            confirmTitle: { stake in stake.map(CrossyDuelText.challengeWithStake) ?? CrossyDuelText.challenge },
            isConfirmEnabled: !store.isBusy,
            warning: selected.flatMap { affordable($0) ? nil : CrossyDuelText.stakeShortfall },
            scrolls: scrolls,
            onCancel: onClose,
            onConfirm: { raw in
                guard let stake = CrossyDuelStake(rawValue: raw), affordable(stake), !store.isBusy else { return }
                onClose()
                Task { await store.challenge(userID: target.id, stake: stake) }
            }
        )
    }
}

// MARK: - 규칙 시트

/// 규칙 시트 — 대기창 머리 책 단추에서(인계 §5-2). 0.4.6 로비 오른쪽 열의 '이렇게 겨뤄요' 카드(세 줄 — 결정 DEC:10-14)에 로비에서 뺀 글
/// (머리 부제 '100점에 먼저 닿으면 이겨요' · 상대 목록 머리 안내 '근무 중이 아니어도 신청하고 받을 수 있어요')을 모았다.
/// 길건너는 0.4.6 에 [규칙] 단추 · 덮개가 없었다 — 판 단계에는 이번에도 없다(판 화면은 0.4.7 범위 밖).
struct CrossyDuelRulesSheet: View {
    let scrolls: Bool
    let onClose: () -> Void

    var body: some View {
        DuelRulesSheet(title: CrossyDuelText.howTitle, scrolls: scrolls, content: {
            DuelRulesHeading(text: CrossyDuelText.subtitle)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(CrossyDuelText.howLines, id: \.self) { line in
                    HStack(alignment: .center, spacing: 8) {
                        Circle().fill(DuelLobbyTheme.accent).frame(width: 5, height: 5)
                        Text(line)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(DuelLobbyTheme.label2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.bottom, 14)
            DuelRulesParagraph(text: CrossyDuelText.lobbyCaption)
        }, onClose: onClose)
    }
}
