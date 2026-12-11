import SwiftUI
import CheckCore

// MARK: - 아잉 큐브 대기창(0.4.7 — 공용 틀 820×600 · 두 칸, 인계 HANDOFF-0407-lobby §3 · §5 · §10 큐브 줄 · §12 · 시안 m-rummy)
//
// 탁자가 없을 때 — 왼쪽 칸 = 나: ① 그림 띠(내 전적 '판 수 N · 1등 M' · 내 루비) → ② 받은 초대(있을 때만 · 여러 건이면 'N건').
//                  오른쪽 칸 = 상대: ⑤ 열린 탁자(공개 탁자 · 머리 '+ 탁자 열기' = 탁자 열기 시트) → 부를 사람 → ⑧ 큐브 순위('1등 많은 순').
// 탁자에 들면 대기창이 '아잉 큐브 · 내 탁자'가 된다(RummyPanelRoom.swift) — 왼쪽 = 탁자 사람, 오른쪽 = 부를 사람(방장) · 큐브 순위(손님).
// 옛 [사람 │ 순위] 탭 · 머리 부제 · 전적 칩 · 루비 칩 · [규칙] · 타원 탁자 그림 · 받은 초대 + 공개 탁자 한 줄 카드는 걷었다.
// 큐브엔 연습 · 보낸 신청 · 관전 칸이 없다(인계 §3 — 기능이 없는 칸은 늘 없음). 부른 사람은 탁자 사람 줄 '초대 중'.
// 버튼을 끄는 판단은 "서버가 어차피 거절할 것"만 본다(구버전·게임 중·집중·가득 참). 나머지 거절은 서버 문구(`notice` — 창 아래 알림)가 말한다.

enum RummyLobbyText {
    static let myTable = "내 탁자"
    static let openTable = "탁자 열기"
    static let calling = "부르는 중"
    static let take = "앉기"
    static let joinEmpty = "받은 초대나 열린 공개 탁자가 생기면 여기에 떠요"
    /// 대기창 오른쪽 칸 ⑧(인계 §10 · 시안 m-rummy).
    static let rankingTitle = "큐브 순위"
    /// 내 탁자 왼쪽 칸 머리(시안 §12 cube-*).
    static let tablePeople = "탁자 사람"
    static let emptySeat = "빈 자리"
    /// 탁자 사람 줄 둘째 줄(시안 st-room · cube-guest — 마작 내 방과 같은 자리 줄).
    static let seatHostLine = "방장"
    static let seatJoinedLine = "들어옴"
    static let seatInvitedLine = "부르는 중 · 답을 기다려요"
    static let seatEmptyLine = "부르거나 누가 앉길 기다려요"
    /// 부를 사람 줄 상태(지금 글 — 같은 상태는 같은 글: '집중' → '집중 모드' · '업데이트 필요' → '앱 업데이트가 필요해요', 인계 §9).
    static let inMatchStatus = "게임 중"
    static let workingStatus = "근무 중"
    static let restingStatus = "쉬는 중"

    static func outdatedFold(_ count: Int, expanded: Bool) -> String {
        expanded ? "업데이트가 필요한 사람 \(count)명 접기" : "업데이트가 필요한 사람 \(count)명"
    }

    static let outdatedHint = "새 버전이면 같이 할 수 있어요"

    static func called(by name: String) -> String { "\(name)님이 불렀어요" }

    static func publicTable(of name: String) -> String { "\(name)님의 공개 탁자" }

    /// 손님으로 든 탁자 머리(시안 cube-guest '아잉 큐브 · 구름빵님의 탁자').
    static func hostTable(of name: String) -> String { "\(name)님의 탁자" }

    static func freeSeats(_ count: Int) -> String { "빈자리 \(count)" }

    static func pot(stake: Int, players: Int) -> String {
        stake <= 0 ? DuelGroupText.stakeFree : "\(stake) × \(players)명 = \(stake * players)"
    }

    static func startWith(_ players: Int) -> String { "\(players)명으로 시작" }

    /// 닫히기까지 남은 시간 — '8분 42초 뒤 닫혀요' · '58초 뒤 닫혀요'(인계 §9 · §12 #2).
    static func closesIn(_ seconds: Int) -> String { "\(DuelLobbyText.remaining(seconds: seconds)) 뒤 닫혀요" }

    static func stakeCaption(_ stake: Int) -> String {
        stake <= 0 ? "\(DuelGroupText.stakeFree) · 한 차례 60초" : "판돈 \(stake) · 끝나면 등수대로 · 한 차례 60초"
    }

    /// 순위 줄 아래 글 · 오른쪽 값(옛 '판 수 X · 1등 Y' 한 줄을 시안 꼴로 둘로).
    static func rankGames(_ games: Int?) -> String { "판 수 \(games ?? 0)" }
    static func rankWins(_ wins: Int?) -> String { "1등 \(wins ?? 0)" }

    /// 받은 초대 줄 둘째 줄(루비 그림 뒤) — '3 · 2/4명 · 남은 9분 12초'(남은 시간을 모르면 뺀다 · 인계 §12 #10).
    static func inviteLine(stake: Int, joined: Int, max: Int, seconds: Int?) -> String {
        [DuelGroupText.stakeAmount(stake), RummyText.seats(joined, max: max), seconds.map(DuelLobbyText.remainingLong(seconds:))]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    /// 공개 탁자 줄 둘째 줄(루비 그림 뒤) — '5 · 빈자리 2'.
    static func publicLine(stake: Int, free: Int) -> String { "\(DuelGroupText.stakeAmount(stake)) · \(freeSeats(free))" }

    /// 탁자 사람 칸 머리 오른쪽 — '2/4명 · 8분 42초 뒤 닫혀요'(남은 시간을 모르면 사람 수만).
    static func roomCaption(joined: Int, max: Int, seconds: Int?) -> String {
        [RummyText.seats(joined, max: max), seconds.map(closesIn)].compactMap { $0 }.joined(separator: " · ")
    }

    /// 대기창 알림 꼴 — 같은 그룹이라 막힌 거절 글은 경고(인계 §6), 나머지는 안내.
    static func noticeKind(_ text: String) -> DuelLobbyNotice.Kind {
        text.contains(GameBlockText.blockedFallback) || text.hasSuffix("사람끼리는 할 수 없는 게임이에요") ? .warning : .info
    }
}

extension View {
    /// 창 루트에 한 번: 스토어 동작이 끝날 때 · 판이 바뀔 때 초대 줄을 민다.
    func rummyInviteQueue(_ queue: RummyInviteQueue, store: RummyStore) -> some View {
        onChange(of: store.isWorking) { _, _ in queue.pump(store) }
            .onChange(of: store.match?.id) { _, _ in queue.pump(store) }
    }
}

// MARK: 얼굴(사진 → 캐릭터 → 머리글자) — 자리마다 그 사람의 id · 사진 · 착용값

@MainActor
func rummyLobbyFace(_ user: RummyLobbyUser) -> DuelLobbyFace {
    DuelLobbyFace(name: user.displayName ?? "?", userID: user.id.uuidString.lowercased(),
                  avatarURL: user.avatarUrl.flatMap(URL.init(string:)), characterHint: user.character,
                  isWorking: user.isWorking == true)
}

@MainActor
func rummyLobbyFace(host: RummyPeer?) -> DuelLobbyFace {
    DuelLobbyFace(name: host?.displayName ?? "?", userID: host?.id.uuidString.lowercased(),
                  avatarURL: host?.avatarUrl.flatMap(URL.init(string:)), characterHint: host?.character)
}

@MainActor
func rummyLobbyFace(rank row: RummyRankRow) -> DuelLobbyFace {
    DuelLobbyFace(name: row.displayName ?? "?", userID: row.id.uuidString.lowercased(),
                  avatarURL: row.avatarUrl.flatMap(URL.init(string:)), characterHint: row.character)
}

@MainActor
func rummyLobbyFace(seat: RummyRoomSeat) -> DuelLobbyFace {
    DuelLobbyFace(name: seat.displayName ?? "?", userID: seat.userId.uuidString.lowercased(),
                  avatarURL: seat.avatarUrl.flatMap(URL.init(string:)), characterHint: seat.character)
}

/// 내 얼굴 — 대국 전 대기 자리 = 줄 얼굴 → **나도 사진 먼저**(12-06 결재 #d_ZyQZSTg31DEm 판정 J1): 내 사진(없으면 서버가 실어 준
/// 사진) · 이 맥에서 고른 캐릭터 · 내 id(옛 빈 탁자 내 의자와 같은 값).
@MainActor
func rummyMyFace(_ me: ChessPlayerFace, userID: UUID?, server: RummyRoomSeat? = nil) -> DuelLobbyFace {
    DuelLobbyFace(name: me.name, userID: userID?.uuidString.lowercased(),
                  avatarURL: me.avatarURL ?? server?.avatarUrl.flatMap(URL.init(string:)), characterHint: me.characterID)
}

// MARK: - 받을 것(받은 초대 · 공개 탁자)

extension RummyScene {
    /// 받은 초대(서버 순서 · 지금 앉은 탁자는 뺀다).
    var lobbyInvites: [RummyRoom] {
        let mine = myRoom?.id
        return (lobby?.invites ?? []).filter { $0.id != mine }
    }

    /// 열린 공개 탁자(서버 순서 · 받은 초대(왼쪽 칸)와 지금 앉은 탁자는 뺀다 — 옛 '받은 초대 + 공개 탁자' 한 줄의 거르기 그대로).
    var lobbyPublicRooms: [RummyRoom] {
        let mine = myRoom?.id
        let invited = Set(lobbyInvites.map(\.id))
        return (lobby?.publicRooms ?? []).filter { $0.id != mine && !invited.contains($0.id) }
    }

    /// 탁자에 앉을 수 있나(내 탁자가 없고 · 일하는 중이 아니고 · 열 수 있다).
    var canJoinTables: Bool { myRoom == nil && !isWorking && availability == .available }

    /// 탁자를 열 수 있나.
    var canOpenTable: Bool { !isWorking && availability == .available }

    /// 그 탁자가 닫히기까지 남은 초 — 앱은 스토어(서버 시계 보정), 렌더는 주입 시각.
    @MainActor
    func remaining(of room: RummyRoom, _ store: RummyStore) -> (Date) -> TimeInterval? {
        let expires = room.expiresAtMs
        if isPreview {
            return { date in expires.map { max(0, $0 / 1000 - date.timeIntervalSince1970) } }
        }
        return { date in store.deviceDate(serverMs: expires).map { max(0, $0.timeIntervalSince(date)) } }
    }
}

extension RummyRoom {
    var joinedCount: Int { (seats ?? []).filter { $0.state == .joined }.count }
    var seatLimit: Int { maxSeats ?? 4 }
    var isFull: Bool { joinedCount >= seatLimit }
}

// MARK: - 왼쪽 칸(나)

/// 대기창 왼쪽 칸(탁자 없음) — ① 그림 띠 → ② 받은 초대(있을 때만).
struct RummyLobbyMine: View {
    let store: RummyStore
    let scene: RummyScene

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbyHeroBand(art: .rummy,
                              record: RummyText.record(games: scene.lobby?.me?.games, wins: scene.lobby?.me?.wins),
                              trailing: .ruby(scene.shownRubyBalance))
            let invites = scene.lobbyInvites
            if !invites.isEmpty {
                DuelLobbySectionHeader(title: DuelLobbyText.receivedInvites,
                                       trailing: invites.count > 1 ? .caption(DuelLobbyText.count(items: invites.count)) : .none)
                DuelLobbyCard {
                    ForEach(Array(invites.enumerated()), id: \.element.id) { index, room in
                        if index > 0 { DuelLobbyRowDivider() }
                        RummyInviteRow(store: store, scene: scene, room: room)
                    }
                }
            }
        }
    }
}

/// ② 받은 초대 줄 — '구름빵님이 불렀어요' · '💎3 · 2/4명 · 남은 9분 12초' · [거절][참가].
private struct RummyInviteRow: View {
    let store: RummyStore
    let scene: RummyScene
    let room: RummyRoom

    var body: some View {
        RummyLobbyRoomRow(title: RummyLobbyText.called(by: room.host?.displayName ?? "?"), stake: room.stake ?? 0,
                          remaining: scene.remaining(of: room, store), fixedNow: scene.fixedNow,
                          line: { RummyLobbyText.inviteLine(stake: room.stake ?? 0, joined: room.joinedCount, max: room.seatLimit,
                                                            seconds: $0) },
                          face: rummyLobbyFace(host: room.host)) {
            HStack(spacing: 6) {
                DuelLobbyButton(title: RummyText.decline, kind: .secondary) { store.decline(room.id) }
                DuelLobbyButton(title: RummyText.join, kind: .primary, isEnabled: scene.canJoinTables && !room.isFull) {
                    store.join(room.id)
                }
            }
        }
    }
}

/// 탁자 줄 60(받은 초대) — 공용 사람 줄과 같은 자리 · 같은 글 크기. 둘째 줄의 남은 초는 이 잎에서만 흐른다.
private struct RummyLobbyRoomRow<Trailing: View>: View {
    let title: String
    let stake: Int
    let remaining: (Date) -> TimeInterval?
    let fixedNow: Date?
    let line: (Int?) -> String
    let face: DuelLobbyFace
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: DuelLobbyLayout.rowGap) {
            face.frame(width: DuelLobbyLayout.faceSize, height: DuelLobbyLayout.faceSize)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let fixedNow {
                    lineView(at: fixedNow)
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { context in lineView(at: context.date) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.horizontal, DuelLobbyLayout.rowInset)
        .frame(height: DuelLobbyLayout.rowHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func lineView(at date: Date) -> some View {
        let seconds = remaining(date).map { Int($0.rounded(.up)) }
        return DuelLobbyRowLineView(line: .ruby(stake: stake, text: line(seconds)))
    }
}

// MARK: - 오른쪽 칸(상대)

/// 대기창 오른쪽 칸(탁자 없음) — ⑤ 열린 탁자(공개 탁자 [앉기] · 머리 '+ 탁자 열기' = 탁자 열기 시트) → 부를 사람 → ⑧ 큐브 순위.
struct RummyLobbyOthers: View {
    let store: RummyStore
    let scene: RummyScene
    let me: ChessPlayerFace
    let onOpenTable: () -> Void
    var calling: [UUID] = []
    var onInvite: (UUID) -> Void = { _ in }
    var startsExpanded = false

    var body: some View {
        let rooms = scene.lobbyPublicRooms
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(
                title: DuelLobbyText.openTables,
                trailing: .action(title: RummyLobbyText.openTable, isEnabled: scene.canOpenTable, action: onOpenTable),
                isFirst: true
            )
            DuelLobbyCard {
                if rooms.isEmpty {
                    // 지금 빈 글 — 받은 초대가 왼쪽 칸에 있으면 그 몫을 뺀 말.
                    DuelLobbyEmptyRow(text: scene.lobbyInvites.isEmpty ? RummyLobbyText.joinEmpty : RummyText.noPublicRooms)
                } else {
                    ForEach(Array(rooms.enumerated()), id: \.element.id) { index, room in
                        if index > 0 { DuelLobbyRowDivider() }
                        RummyPublicTableRow(room: room, isEnabled: scene.canJoinTables) { store.join(room.id) }
                    }
                }
            }
            RummyInviteesSection(scene: scene, calling: calling, onInvite: onInvite, startsExpanded: startsExpanded,
                                 note: RummyText.peopleCaption(inRoom: false, amHost: false))
            RummyLobbyRanking(scene: scene, me: me)
        }
    }
}

/// 공개 탁자 줄 60 — '달토끼님의 공개 탁자' · '💎5 · 빈자리 2' · [앉기] 틴트(가득 차면 같은 단추 꺼짐).
private struct RummyPublicTableRow: View {
    let room: RummyRoom
    let isEnabled: Bool
    let onJoin: () -> Void

    var body: some View {
        let name = room.host?.displayName ?? "?"
        DuelLobbyRow(title: RummyLobbyText.publicTable(of: name),
                     line: .ruby(stake: room.stake ?? 0,
                                 text: RummyLobbyText.publicLine(stake: room.stake ?? 0, free: max(0, room.seatLimit - room.joinedCount))),
                     face: { rummyLobbyFace(host: room.host) }) {
            DuelLobbyButton(title: RummyLobbyText.take, kind: .tint, isEnabled: isEnabled && !room.isFull,
                            accessibilityLabel: "\(RummyLobbyText.publicTable(of: name)) \(RummyLobbyText.take)", action: onJoin)
        }
    }
}

// MARK: - ⑧ 큐브 순위

/// 큐브 순위 칸 — 서버 순서 그대로(1~3위 강조 · 내 줄 옅은 틴트). 순위에 없는 나는 맨 아래 한 줄. 옛 [순위] 탭과 같은 값 —
/// 탭이 없어져 늘 보인다(새로 읽기는 스토어 폴링 그대로 · 창을 열 때 · 로비 60초).
struct RummyLobbyRanking: View {
    let scene: RummyScene
    let me: ChessPlayerFace
    var isFirst = false

    var body: some View {
        let rows = scene.ranking?.rows ?? []
        let myID = scene.myUserID
        let mine = scene.ranking?.me
        let listed = myID != nil && rows.contains { $0.id == myID }
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: RummyLobbyText.rankingTitle, trailing: .caption(RummyText.rankHeader), isFirst: isFirst)
            DuelLobbyCard {
                if rows.isEmpty {
                    DuelLobbyEmptyRow(text: RummyText.emptyRanking)
                }
                VStack(spacing: 0) {
                    // 순위·배열 순서 모두 서버 것(재정렬 금지).
                    ForEach(rows) { row in
                        DuelLobbyRankRow(rank: row.rank, name: row.displayName ?? "?", isMe: myID != nil && row.id == myID,
                                         line: RummyLobbyText.rankGames(row.games), value: RummyLobbyText.rankWins(row.wins)) {
                            rummyLobbyFace(rank: row)
                        }
                    }
                    if let mine, !listed, (mine.games ?? 0) > 0 {
                        DuelLobbyRankRow(rank: mine.rank, name: me.name, isMe: true,
                                         line: RummyLobbyText.rankGames(mine.games), value: RummyLobbyText.rankWins(mine.wins)) {
                            rummyMyFace(me, userID: myID)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: DuelLobbyLayout.cardRadius, style: .continuous))
            }
        }
    }
}

// MARK: - 부를 사람

/// 부를 사람 칸 — '부를 사람'(머리 오른쪽 'N명') + 사람 줄 + '업데이트가 필요한 사람 N명' 접힘 줄 + (같이 못 하는 사람이 있으면) 풀이 한 줄.
/// 서버 차례 그대로 · 부를 수 있는 사람 → 지금 바쁜 사람(게임 중 · 집중) → 같이 못 하는 사람(맨 뒤 · 흐리게).
struct RummyInviteesSection: View {
    let scene: RummyScene
    let calling: [UUID]
    let onInvite: (UUID) -> Void
    var startsExpanded = false
    var isFirst = false
    /// 머리 아래 풀이 한 줄(지금 글).
    var note: String? = nil

    @State private var expanded = false

    private var users: [RummyLobbyUser] { scene.lobby?.users ?? [] }
    private var listed: [RummyLobbyUser] { Self.ordered(users) }
    private var outdated: [RummyLobbyUser] { users.filter { $0.capable == false } }
    private var showOutdated: Bool { expanded || startsExpanded }

    /// 서버 정렬(근무 중 → 가능 → 이름)을 지키며 셋으로 나눈다 — 줄 안에서 다시 줄 세우지 않는다.
    /// 〔GGL〕 그룹이 막아 큐브를 못 하는 사람(`game_blocked`)은 흐린 '바쁜 사람' 뒤 **맨 뒤**에 둔다(안드로이드 · 아이폰과 같은 자리).
    static func ordered(_ users: [RummyLobbyUser]) -> [RummyLobbyUser] {
        let ready = users.filter { $0.capable != false && $0.inMatch != true && $0.focusMode != true && $0.gameBlocked != true }
        let busy = users.filter { $0.capable != false && ($0.inMatch == true || $0.focusMode == true) && $0.gameBlocked != true }
        return ready + busy + users.filter { $0.capable != false && $0.gameBlocked == true }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: DuelLobbyText.invitePeople,
                                   trailing: users.isEmpty ? .none : .caption(DuelLobbyText.count(people: users.count)),
                                   isFirst: isFirst)
            DuelLobbyCard {
                if users.isEmpty {
                    DuelLobbyEmptyRow(text: emptyText, isLoading: scene.lobby == nil && scene.availability == .available)
                } else {
                    ForEach(Array(listed.enumerated()), id: \.element.id) { index, user in
                        if index > 0 { DuelLobbyRowDivider() }
                        RummyUserRow(user: user, action: action(for: user)) { onInvite(user.id) }
                    }
                    if showOutdated {
                        ForEach(Array(outdated.enumerated()), id: \.element.id) { index, user in
                            if index > 0 || !listed.isEmpty { DuelLobbyRowDivider() }
                            RummyUserRow(user: user, action: .hidden, dimmed: true) {}
                        }
                    }
                }
            }
            if !outdated.isEmpty {
                RummyOutdatedFold(count: outdated.count, expanded: showOutdated, onToggle: { expanded.toggle() })
            }
            if let note {
                DuelLobbyNoteLine(text: note)
            }
            // 〔GGL v2 · 인계 §6〕 같이 못 하는 사람이 하나라도 있으면 목록 아래 풀이 한 줄.
            if listed.contains(where: { $0.gameBlocked == true }) {
                DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
            }
        }
    }

    private var emptyText: String {
        switch scene.availability {
        case .updateRequired: return scene.notice ?? RummyText.updateRequired
        case .serverMissing: return RummyText.serverMissing
        case .available: return scene.lobby == nil ? RummyText.loadingUsers : RummyText.emptyUsers
        }
    }

    /// 사람 줄 오른쪽: 탁자가 없으면 [초대](= 탁자 열고 부르기), 내 탁자(방장)면 [초대] · '초대함' · '참가함', 남의 탁자면 없음.
    private func action(for user: RummyLobbyUser) -> RummyUserRow.Action {
        if calling.contains(user.id) { return .tag(RummyLobbyText.calling) }
        let canInvite = user.capable != false && user.inMatch != true && user.focusMode != true && !scene.isWorking
            && user.gameBlocked != true   // 〔GGL〕 못 하는 사람은 부르지 않는다
        guard let room = scene.myRoom else {
            guard scene.availability == .available, user.capable != false else { return .hidden }
            return .invite(enabled: canInvite)
        }
        guard scene.amHost else { return .hidden }
        if let seat = room.seats?.first(where: { $0.userId == user.id }) {
            switch seat.state {
            case .joined: return .tag(RummyText.joined)
            case .invited: return .tag(RummyText.invited)
            default: break
            }
        }
        return .invite(enabled: canInvite)
    }
}

/// 부를 사람 줄 60 — 얼굴(+ 근무 점) · 이름 · 상태 한 줄 · [초대] 틴트. 이미 탁자에 든 사람은 단추 대신 딱지('참가함' · '초대함').
/// 못 부르는 사람(게임 중 · 집중 모드 · 같은 그룹)은 **같은 [초대] 꺼진 꼴**(글 그대로).
/// 〔GGL v2 · 인계 §6〕 같이 못 하는 사람 = 상태 자리 '이 게임 못 함' · 흐림 0.55 · 맨 뒤 · 단추 글 '초대' 그대로 꺼짐.
struct RummyUserRow: View {
    enum Action: Equatable {
        case hidden
        case invite(enabled: Bool)
        case tag(String)
    }

    let user: RummyLobbyUser
    let action: Action
    var dimmed = false
    let onInvite: () -> Void

    var body: some View {
        DuelLobbyRow(title: user.displayName ?? "?", line: Self.statusLine(user),
                     dimmed: dimmed || (user.gameBlocked == true && user.capable != false),
                     face: { rummyLobbyFace(user) }) {
            switch action {
            case .hidden:
                EmptyView()
            case .invite(let enabled):
                DuelLobbyButton(title: RummyText.invite, kind: .tint, isEnabled: enabled,
                                accessibilityLabel: "\(user.displayName ?? "?") \(RummyText.invite)", action: onInvite)
            case .tag(let text):
                DuelLobbyBadge(text: text)
            }
        }
    }

    /// 상태 한 줄(같은 상태는 같은 글 — 인계 §9): 이 게임 못 함 > 앱 업데이트가 필요해요 > 게임 중 > 집중 모드 > 근무 중 > 쉬는 중.
    static func statusLine(_ user: RummyLobbyUser) -> DuelLobbyRowLine {
        if user.gameBlocked == true, user.capable != false { return .muted(DuelLobbyText.blockedStatus) }   // 〔GGL〕
        if user.capable == false { return .plain(DuelLobbyText.updateRequired) }
        if user.inMatch == true { return .plain(RummyLobbyText.inMatchStatus) }
        if user.focusMode == true { return .plain(DuelLobbyText.focused) }
        if user.isWorking == true { return .working(RummyLobbyText.workingStatus) }
        return .plain(RummyLobbyText.restingStatus)
    }
}

/// '업데이트가 필요한 사람 N명' 접힌 줄(목록 아래 — 누르면 흐린 줄로 펼친다).
private struct RummyOutdatedFold: View {
    let count: Int
    let expanded: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.app")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DuelLobbyTheme.label3)
                Text(RummyLobbyText.outdatedFold(count, expanded: expanded))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DuelLobbyTheme.label2)
                Text(RummyLobbyText.outdatedHint)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DuelLobbyTheme.label3Text)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: expanded ? "chevron.down" : "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DuelLobbyTheme.label3)
            }
            .padding(.horizontal, 4)
            .frame(height: 30)
            .padding(.top, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(DuelLobbyPressStyle())
    }
}
