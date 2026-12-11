import AppKit
import SwiftUI
import CheckCore

// 아잉 윷놀이 창 안(YUT/SPEC.md §4): 로비(연습 · 방 만들기 · 받은 초대 · 공개 방 · 전적) · 방(멤버 · 부르기 · 시작) · 판(말판 · 윷 · 줄 · 자리) · 결과.
// 화면은 스토어의 `screen` · `table` 만 읽는다. 문구는 코어 `YutNoticeText` 한 곳.

struct YutPanel: View {
    @Bindable var store: YutStore
    /// 렌더 시험이 시계를 고정한다.
    var fixedNow: Date? = nil
    /// 렌더 시험이 움직임 한 순간(던지기 · 폴짝 · 잡기)을 멈춰 그린다.
    var frozen: GamesYutDemoFreeze? = nil
    /// 렌더 시험: 로비 · 방의 넘기는 칸을 자르는 칸으로(ImageRenderer 는 ScrollView 안쪽을 못 그린다). 앱은 언제나 false.
    var clipsForRender = false

    var body: some View {
        ZStack {
            YutPalette.window.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                switch store.screen {
                case .lobby, .room:
                    // 〔새 로비 12-11〕 머리 = 이름(방이면 부제 '내 방 · 1/2') + 책(규칙). 판 화면 머리는 확인받은 그대로.
                    YutTugLobbyHeader(title: YutNoticeText.title, subtitle: roomSubtitle, rulesTitle: YutTugLobbyText.yutRulesTitle,
                                      rules: YutTugLobbyText.yutRules(), notice: store.notice)
                case .playing, .finished:
                    header
                }
                switch store.screen {
                case .lobby: YutLobbyView(store: store, clips: clipsForRender)
                case .room: YutRoomView(store: store, clips: clipsForRender)
                case .playing, .finished:
                    if let table = store.table {
                        YutTableView(store: store, table: table, fixedNow: fixedNow, frozen: frozen)
                    } else {
                        YutLobbyView(store: store)
                    }
                }
            }
            .padding(YutWindowLayout.padding)
        }
        .frame(width: YutWindowLayout.contentSize.width, height: YutWindowLayout.contentSize.height)
        .foregroundStyle(YutPalette.label)
        .onAppear {
            if let url = store.host?.service.projectURL { GamesYutTugArt.shared.refreshIfNeeded(projectURL: url, isDemo: false) }
        }
    }

    private var roomSubtitle: String? {
        guard store.screen == .room, let room = store.shownRoom else { return nil }
        let joined = (room.members ?? []).filter { $0.state == "joined" }.count
        return YutTugLobbyText.roomSubtitle(isMine: store.isHostOfRoom, hostName: room.host?.name ?? YutNoticeText.someone,
                                            joined: joined, max: room.seatsMax ?? 2)
    }

    private var header: some View {
        HStack(spacing: 10) {
            YutAingToken(side: 1, size: 22)
            Text(YutNoticeText.title).font(.system(size: 20, weight: .bold, design: .rounded))
            Text(YutNoticeText.noStake).font(.system(size: 12)).foregroundStyle(.secondary)
            Spacer()
            if let notice = store.notice {
                Text(notice).font(.system(size: 13, weight: .medium)).foregroundStyle(YutPalette.highlight)
            }
        }
        .frame(height: 28)
    }
}

// MARK: - 로비

/// 〔새 로비 12-11 · 대표 결재 #d_SsvLtxgNl7Wz〕 폰과 같은 부품 · 같은 순서를 두 열로: 왼쪽 = 그림 띠(전적 · '루비 없이 하는 게임') · 받은 초대 · 연습
/// / 오른쪽 = 기다리는 방('+ 방 만들기' → 누구나 / 부른 사람만) · 윷놀이 순위. 옛 '방 만들기 · 공개 스위치' · '내 전적' 카드는 없앴다.
struct YutLobbyView: View {
    @Bindable var store: YutStore
    /// 렌더 시험 — 넘기는 칸 대신 자르는 칸(ImageRenderer 는 ScrollView 안쪽을 못 그린다).
    var clips = false
    @State private var makingRoom = false

    var body: some View {
        let canAct = !store.isWorking && !store.updateRequired
        let nowMs = store.estimatedServerNowMs
        HStack(alignment: .top, spacing: 20) {
            YutTugColumn(clips: clips) {
                YutTugLobbyBand(art: .hubYut, backdrop: 0x524420, record: (store.ranking?.me ?? store.lobby?.me?.record).map(YutTugLobbyText.yutRecord),
                                note: YutTugLobbyText.yutHeroNote)
                if store.updateRequired {
                    Text(YutNoticeText.updateRequired).font(.system(size: 12.5, weight: .medium)).foregroundStyle(YutPalette.highlight)
                }
                let invites = store.visibleInvites
                if !invites.isEmpty {
                    YutTugSectionHead(YutTugLobbyText.yutInvitesHeading, note: nil).padding(.top, 4)
                    YutTugCard {
                        ForEach(Array(invites.enumerated()), id: \.element.id) { index, room in
                            YutTugPersonRow(name: YutTugLobbyText.roomOf(room.host?.name ?? YutNoticeText.someone), userID: room.host?.userId,
                                            avatarURL: room.host?.avatarUrl.flatMap(URL.init(string:)), character: room.host?.character,
                                            line: YutTugLobbyText.yutInviteLine(agoMs: nowMs - (room.createdAtMs ?? nowMs))) {
                                HStack(spacing: 6) {
                                    YutTugPill(title: YutTugLobbyText.decline, kind: .gray, enabled: !store.isWorking) {
                                        Task { await store.decline(roomID: room.id) }
                                    }
                                    YutTugPill(title: YutTugLobbyText.join, kind: .primary, enabled: canAct) { Task { await store.join(roomID: room.id) } }
                                }
                            }
                            if index < invites.count - 1 { YutTugRowDivider() }
                        }
                    }
                }
                YutTugSectionHead(YutTugLobbyText.practiceHeading, note: nil).padding(.top, 4)
                let lock = store.gameBlockHook?.localBlock(GameBlockKey.yut)
                Button { store.startPractice() } label: {
                    YutTugCard {
                        YutTugPracticeLine(title: YutTugLobbyText.yutPracticeTitle, line: YutTugLobbyText.yutPracticeLine, lock: lock, chevron: true)
                            .padding(.horizontal, 14).frame(minHeight: 64)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(lock != nil)
            }
            .frame(width: 470)

            YutTugColumn(clips: clips) {
                YutTugSectionHead(title: YutTugLobbyText.yutRoomsHeading) {
                    Button(YutTugLobbyText.yutMakeRoom) { makingRoom = true }
                        .buttonStyle(.plain)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(YutTugLobbyColors.accent)
                        .disabled(!canAct)
                        .popover(isPresented: $makingRoom, arrowEdge: .bottom) { YutMakeRoomPopover(store: store) { makingRoom = false } }
                }
                YutTugCard {
                    let rooms = store.visiblePublicRooms
                    if rooms.isEmpty {
                        Text(YutTugLobbyText.yutNoRooms).font(.system(size: 12.5)).foregroundStyle(YutTugLobbyColors.label2).padding(14)
                    }
                    ForEach(Array(rooms.enumerated()), id: \.element.id) { index, room in
                        YutTugPersonRow(name: YutTugLobbyText.roomOf(room.host?.name ?? YutNoticeText.someone), userID: room.host?.userId,
                                        avatarURL: room.host?.avatarUrl.flatMap(URL.init(string:)), character: room.host?.character,
                                        line: YutTugLobbyText.yutRoomLine(waitedMs: nowMs - (room.createdAtMs ?? nowMs))) {
                            YutTugPill(title: YutTugLobbyText.join, kind: .tinted, enabled: canAct) { Task { await store.join(roomID: room.id) } }
                        }
                        if index < rooms.count - 1 { YutTugRowDivider() }
                    }
                }
                YutTugSectionHead(YutTugLobbyText.yutRankingHeading, note: YutTugLobbyText.yutRankingRule).padding(.top, 4)
                YutTugCard {
                    if let rows = store.ranking?.rows, !rows.isEmpty {
                        let shown = Array(rows.prefix(10))
                        ForEach(Array(shown.enumerated()), id: \.offset) { index, row in
                            YutTugRankRow(rank: row.rank, name: row.user?.name ?? YutNoticeText.someone, userID: row.user?.userId,
                                          avatarURL: row.user?.avatarUrl.flatMap(URL.init(string:)), character: row.user?.character,
                                          isMe: row.isMe == true, detail: YutTugLobbyText.yutRankDetail(games: row.games),
                                          value: YutTugLobbyText.yutRankValue(wins: row.wins))
                            if index < shown.count - 1 { YutTugRowDivider(inset: 14 + 22 + 12 + 36 + 12) }
                        }
                    } else {
                        Text(store.ranking == nil ? YutTugLobbyText.rankLoading : YutTugLobbyText.rankEmpty)
                            .font(.system(size: 12.5)).foregroundStyle(YutTugLobbyColors.label2).padding(14)
                    }
                }
            }
        }
        .task { await store.loadRanking() }
    }
}

/// '+ 방 만들기' — 누구나 들어오는 방 / 부른 사람만 고르고 [방 만들기](폰 시트와 같은 글).
struct YutMakeRoomPopover: View {
    @Bindable var store: YutStore
    let onDone: () -> Void
    @State private var isPublic = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(YutTugLobbyText.makeRoomTitle).font(.system(size: 15, weight: .bold))
            YutTugCard {
                option(true, YutTugLobbyText.makeRoomPublic, YutTugLobbyText.makeRoomPublicLine)
                YutTugRowDivider(inset: 14)
                option(false, YutTugLobbyText.makeRoomPrivate, YutTugLobbyText.makeRoomPrivateLine)
            }
            YutTugPill(title: YutTugLobbyText.makeRoomConfirm, kind: .primary, enabled: !store.isWorking && !store.updateRequired, wide: true, height: 38) {
                let isPublic = isPublic
                onDone()
                Task { await store.createRoom(isPublic: isPublic) }
            }
        }
        .padding(16)
        .frame(width: 320)
    }

    private func option(_ value: Bool, _ title: String, _ line: String) -> some View {
        let picked = isPublic == value
        return Button { isPublic = value } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Text(line).font(.system(size: 12)).foregroundStyle(YutTugLobbyColors.label2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: picked ? "checkmark.circle.fill" : "circle").font(.system(size: 18))
                    .foregroundStyle(picked ? YutTugLobbyColors.accent : YutTugLobbyColors.label3)
            }
            .padding(.horizontal, 14).frame(minHeight: 56).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct YutRoomLine: View {
    let room: YutRoom

    var body: some View {
        Text(YutTugLobbyText.roomOf(room.host?.name ?? YutNoticeText.someone))
    }
}

// MARK: - 방

/// '내 방'(또는 들어간 방) — 왼쪽 = 방 사람(두 자리 · 빈 자리) · 안내 한 줄 · [방 닫기][시작] / 오른쪽 = 부를 사람([부르기] · [부름]).
struct YutRoomView: View {
    @Bindable var store: YutStore
    var clips = false

    var body: some View {
        let room = store.shownRoom
        // 자리는 들어온 사람만 앉는다(방장 먼저) — 부른 사람은 '부를 사람' 줄의 [부름]으로 보인다(폰 · 시안 그대로).
        let everyone = room?.members ?? []
        let members = everyone.filter { $0.state == "joined" }.sorted { ($0.isHost == true ? 0 : 1) < ($1.isHost == true ? 0 : 1) }
        let seats = room?.seatsMax ?? 2
        let isHost = store.isHostOfRoom
        let me = store.myUserID
        let taken = Set(everyone.compactMap { $0.user?.userId?.lowercased() })
        HStack(alignment: .top, spacing: 20) {
            YutTugColumn(clips: clips) {
                YutTugSectionHead(YutTugLobbyText.roomMembersHeading, note: YutTugLobbyText.roomCount(members.count, seats))
                YutTugCard {
                    let empties = max(0, seats - members.count)
                    ForEach(Array(members.enumerated()), id: \.offset) { index, member in
                        YutTugPersonRow(name: member.user?.name ?? YutNoticeText.someone, userID: member.user?.userId,
                                        avatarURL: member.user?.avatarUrl.flatMap(URL.init(string:)), character: member.user?.character,
                                        isMe: member.user?.userId?.lowercased() == me,
                                        line: YutTugLobbyText.memberLine(isHost: member.isHost == true, state: member.state)) { EmptyView() }
                        if index < members.count - 1 || empties > 0 { YutTugRowDivider() }
                    }
                    ForEach(0..<empties, id: \.self) { index in
                        HStack(spacing: 12) {
                            Circle().strokeBorder(YutTugLobbyColors.label3, style: StrokeStyle(lineWidth: 2, dash: [4, 4])).frame(width: 40, height: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(YutTugLobbyText.emptySeat).font(.system(size: 15, weight: .semibold)).foregroundStyle(YutTugLobbyColors.label3)
                                Text(YutTugLobbyText.emptySeatLine).font(.system(size: 12.5, weight: .medium)).foregroundStyle(YutTugLobbyColors.label2)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 14).frame(minHeight: 60)
                        if index < empties - 1 { YutTugRowDivider() }
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "info.circle").font(.system(size: 12)).foregroundStyle(YutTugLobbyColors.label3)
                    Text(isHost ? YutTugLobbyText.hostHint(isPublic: room?.isPublic ?? false, full: members.count >= seats) : YutNoticeText.waitingForHost)
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(YutTugLobbyColors.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
                if isHost {
                    HStack(spacing: 10) {
                        YutTugPill(title: YutTugLobbyText.closeRoom, kind: .gray, enabled: !store.isWorking, wide: true, height: 42) {
                            Task { await store.leaveRoom() }
                        }
                        YutTugPill(title: YutTugLobbyText.start, kind: .primary, enabled: members.count >= 2 && !store.isWorking, wide: true, height: 42) {
                            Task { await store.start() }
                        }
                    }
                } else {
                    YutTugPill(title: YutTugLobbyText.leaveRoom, kind: .gray, enabled: !store.isWorking, wide: true, height: 42) {
                        Task { await store.leaveRoom() }
                    }
                }
            }
            .frame(width: 470)

            YutTugColumn(clips: clips) {
                if isHost {
                    let users = store.visibleUsers
                    YutTugSectionHead(YutTugLobbyText.roomInviteHeading, note: users.isEmpty ? nil : YutTugLobbyText.peopleCount(users.count))
                    YutTugCard {
                        if users.isEmpty {
                            Text("부를 수 있는 사람이 없어요").font(.system(size: 12.5)).foregroundStyle(YutTugLobbyColors.label2).padding(14)
                        }
                        ForEach(Array(users.enumerated()), id: \.offset) { index, user in
                            let called = user.userId.map { taken.contains($0.lowercased()) } ?? false
                            YutTugPersonRow(name: user.name, userID: user.userId, avatarURL: user.avatarUrl.flatMap(URL.init(string:)),
                                            character: user.character, line: YutTugLobbyText.yutUserStatus(user),
                                            working: user.isWorking == true && user.canBeInvited,
                                            // 〔GGL〕 못 하는 사람 줄은 흐리게 0.55(맨 뒤는 스토어 `visibleUsers`).
                                            dimmed: user.gameBlocked == true) {
                                if called {
                                    YutTugPill(title: YutTugLobbyText.invitedButton, kind: .gray, enabled: false) {}
                                } else if let id = user.userId {
                                    YutTugPill(title: YutTugLobbyText.invite, kind: .tinted, enabled: user.canBeInvited && !store.isWorking) {
                                        Task { await store.invite(userID: id) }
                                    }
                                }
                            }
                            if index < users.count - 1 { YutTugRowDivider() }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 판(1.0.26 새 디자인 — 대표 확정 #d_GyLV4nDDYMBE ① ~ ⑥)
// 왼쪽 = 원목 말판(폰과 같은 한 벌 `GamesYutBoardView` — 던지기 · 결과 크게 · 갈 길 · 폴짝 · 잡기 · 업기).
// 오른쪽 = 말 자리 카드(편마다 · 기다림 / 판 위 / 남 · 업힘 고리) → 던진 결과 줄 → [윷 던지기] → (온라인: 반응 · 돌아왔어요) → 나가기.
// 말 옮기기는 두 번 누른다(첫 누름 = 갈 길 · 도착 고리, 다시 누름 = 옮김 — 폰과 같다). 기다리는 말은 말 자리 카드에서 빛난다.

struct YutTableView: View {
    @Bindable var store: YutStore
    let table: YutTable
    var fixedNow: Date?
    var frozen: GamesYutDemoFreeze?
    @State private var chosen: YutThrow?
    @State private var picked: YutMove?
    @State private var event: GamesYutEvent?
    @State private var eventStart = Date.distantPast
    @State private var note: String?

    private var game: YutGameState { table.game }
    private var mySide: Int? { table.mySide }

    /// 고른 결과(고른 것이 줄에 없으면 쓸 수 있는 첫 결과).
    private var selected: YutThrow? {
        let usable = table.legal.map(\.result)
        if let chosen, usable.contains(chosen) { return chosen }
        return game.pending.first { usable.contains($0) }
    }

    var body: some View {
        let art = GamesYutTugArt.shared.sprites()
        let frozen = frozen
        TimelineView(.animation(minimumInterval: nil, paused: event == nil)) { context in
            let event = frozen.map { $0.event } ?? self.event
            let elapsed = frozen?.elapsed ?? context.date.timeIntervalSince(eventStart)
            let throwing = Self.isThrowing(event, elapsed)
            let shownPick = frozen?.picksFirst == true ? moves.first : picked
            HStack(alignment: .top, spacing: YutWindowLayout.padding) {
                GamesYutBoardView(game: game, mySide: mySide, side: YutWindowLayout.boardSide, art: art,
                                  glowing: throwing || table.isFinished ? [] : glowingPositions,
                                  picked: shownPick, pickedFrom: shownPick.map(fromPosition),
                                  event: event, elapsed: elapsed, onTapStack: tap(stack:), onConfirm: confirm)
                    .frame(width: YutWindowLayout.boardSide, height: YutWindowLayout.boardSide)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(0..<game.setup.sides, id: \.self) { side in seatCard(side: side, throwing: throwing, art: art) }
                    resultCard(throwing: throwing, picked: shownPick)
                    Spacer(minLength: 0)
                    if !table.isFinished {
                        Button {
                            picked = nil
                            note = nil
                            Task { await store.throwSticks() }
                        } label: {
                            Text(YutNoticeText.throwButton)
                                .font(.system(size: 16, weight: .heavy))
                                .foregroundStyle(YutPalette.accentInk)
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .background(Capsule().fill(YutPalette.accent))
                        }
                        .buttonStyle(.plain)
                        .disabled(!(table.isMyTurn && game.phase == .throwing) || store.isWorking || throwing)
                        .opacity(table.isMyTurn && game.phase == .throwing && !throwing ? 1 : 0.5)
                        bottom
                    }
                }
                .frame(width: YutWindowLayout.sideWidth, alignment: .leading)
            }
        }
        .overlay { if table.isFinished { result } }
        .onChange(of: table.game) { old, new in
            if new.turnSeat != old.turnSeat || new.phase != old.phase { picked = nil }
            guard let found = GamesYutEvent.diff(before: old, after: new) else { return }
            let start = Date()
            event = found
            eventStart = start
            if case .moved(let move) = found, move.side == (mySide ?? -1) {
                note = !move.captured.isEmpty ? YutNoticeText.captureAgain : (move.stackedCount != nil ? YutNoticeText.stacked : nil)
            } else if case .thrown = found {
                note = nil
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(found.duration))
                if eventStart == start { event = nil }
            }
        }
        .onChange(of: table.matchID) { _, _ in
            picked = nil; chosen = nil; note = nil; event = nil
        }
    }

    private static func isThrowing(_ event: GamesYutEvent?, _ elapsed: Double) -> Bool {
        if case .thrown = event, elapsed < GamesYutThrowMotion.landed { return true }
        return false
    }

    // MARK: 고르기 · 옮기기

    private var moves: [YutMove] {
        guard let selected, table.isMyTurn, game.phase == .moving else { return [] }
        return table.legal.filter { $0.result == selected }
    }

    private func fromPosition(_ move: YutMove) -> Int {
        let side = game.turnSide
        guard game.pieces.indices.contains(side), game.pieces[side].indices.contains(move.piece) else { return YutBoard.home }
        return game.pieces[side][move.piece].pos
    }

    private var glowingPositions: Set<Int> { Set(moves.map(fromPosition).filter(YutBoard.isOnBoard)) }
    private var enterMove: YutMove? { moves.first { fromPosition($0) == YutBoard.home } }

    private func tap(stack: GamesYutStack) {
        guard stack.side == game.turnSide, let move = moves.first(where: { fromPosition($0) == stack.pos }) else { return }
        handle(GamesYutTapRule.tap(move, picked: picked))
    }

    private func tapWaiting() {
        guard let move = enterMove else { return }
        handle(GamesYutTapRule.tap(move, picked: picked))
    }

    /// 누르기 규칙(`GamesYutTapRule` — 한 번 / 두 번 누르기는 그 한 곳에서 정한다).
    private func handle(_ outcome: GamesYutTapRule.Outcome) {
        switch outcome {
        case .show(let move):
            picked = move
        case .move(let move):
            picked = move
            confirm()
        }
    }

    private func confirm() {
        guard let move = picked else { return }
        picked = nil
        Task { await store.choose(move) }
    }

    // MARK: 말 자리 카드

    private func seatCard(side: Int, throwing: Bool, art: GamesYutTugSprites) -> some View {
        let pieces = game.pieces[side]
        let isTurn = side == game.turnSide && !table.isFinished
        let mine = side == (mySide ?? 0)
        let canEnter = mine && enterMove != nil && !throwing
        let home = pieces.indices.filter { pieces[$0].isHome }
        let out = pieces.indices.filter { pieces[$0].isOut }
        let onBoard = Dictionary(grouping: pieces.indices.filter { pieces[$0].isOnBoard }) { pieces[$0].pos }.sorted { $0.key < $1.key }
        let name = side == mySide && !game.setup.teams ? YutNoticeText.me : table.sideName(side)
        let away = game.setup.seats(ofSide: side).contains { table.isAway($0) }
        let size: CGFloat = 30
        let color = GamesYutPalette.side(side, mine: mySide)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(name).font(.system(size: 14, weight: .bold)).lineLimit(1)
                if away { Text("자리 비움").font(.caption).foregroundStyle(YutPalette.away) }
                Spacer(minLength: 0)
                if isTurn {
                    Text(table.isMyTurn ? YutNoticeText.myTurnTag : YutNoticeText.turnTag)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(YutPalette.accentInk)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(YutPalette.accent))
                }
            }
            HStack(spacing: 5) {
                ForEach(home, id: \.self) { _ in
                    GamesYutPiece(mine: mine, art: art, width: size, glowing: canEnter)
                        .onTapGesture { if canEnter { tapWaiting() } }
                }
                ForEach(onBoard, id: \.key) { _, js in
                    HStack(spacing: 2) {
                        ForEach(js, id: \.self) { _ in GamesYutPiece(mine: mine, art: art, width: size).opacity(0.35) }
                    }
                    .padding(.horizontal, js.count > 1 ? 3 : 0)
                    .overlay {
                        if js.count > 1 {
                            Capsule().strokeBorder(color, lineWidth: 1.5)
                                .overlay(alignment: .top) {
                                    Text(YutNoticeText.stackTag).font(.system(size: 8, weight: .heavy)).foregroundStyle(.white)
                                        .padding(.horizontal, 4).background(Capsule().fill(color)).offset(y: -6)
                                }
                        }
                    }
                }
                ForEach(out, id: \.self) { _ in
                    GamesYutPiece(mine: mine, art: art, width: size).opacity(0.35)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 11)).foregroundStyle(YutPalette.done)
                        }
                }
            }
            .frame(height: size * 1.05)
            Text(YutNoticeText.seatCounts(home: home.count, board: pieces.filter(\.isOnBoard).count, out: out.count))
                .font(.system(size: 11).monospacedDigit()).foregroundStyle(YutPalette.label2)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(YutPalette.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(isTurn ? color : YutPalette.stroke, lineWidth: isTurn ? 2 : 1))
    }

    // MARK: 던진 결과 줄

    private func resultCard(throwing: Bool, picked: YutMove?) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(YutNoticeText.lastThrowLabel).font(.system(size: 10, weight: .semibold)).foregroundStyle(YutPalette.label2)
                HStack(spacing: 8) {
                    if !throwing {
                        ForEach(Array(game.pending.enumerated()), id: \.offset) { _, t in
                            let usable = table.legal.contains { $0.result == t }
                            Button {
                                chosen = t
                                self.picked = nil
                            } label: {
                                Text(t.name).font(.system(size: 13, weight: .heavy))
                                    .foregroundStyle(selected == t ? YutPalette.accentInk : YutPalette.label)
                                    .padding(.horizontal, 11).padding(.vertical, 4)
                                    .background(Capsule().fill(selected == t ? YutPalette.accent : YutPalette.stroke))
                            }
                            .buttonStyle(.plain)
                            .disabled(!usable)
                            .opacity(usable ? 1 : 0.4)
                        }
                    }
                    Text(line(throwing: throwing, picked: picked)).font(.system(size: 14, weight: .semibold)).lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if !table.isPractice, let s = store.secondsLeft(now: fixedNow ?? Date()) {
                Text(YutNoticeText.secondsLeft(s)).font(.callout.monospacedDigit()).foregroundStyle(YutPalette.label2)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(YutPalette.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(YutPalette.stroke))
    }

    private func line(throwing: Bool, picked: YutMove?) -> String {
        if throwing { return YutNoticeText.throwing }
        if table.isFinished { return YutNoticeText.turnLine(table: table) }
        if table.isMyTurn {
            if game.phase == .moving, let selected { return picked != nil ? YutNoticeText.confirmMove : YutNoticeText.pickPiece(selected) }
            if let note { return note }
        }
        return YutNoticeText.turnLine(table: table)
    }

    // MARK: 아래 줄(반응 · 돌아왔어요 · 나가기)

    private var bottom: some View {
        HStack(spacing: 8) {
            if !table.isPractice, let mine = table.mySeat, table.isAway(mine) {
                Button(YutNoticeText.comeBack) { Task { await store.comeBack() } }.buttonStyle(.borderedProminent).tint(YutPalette.accent)
            }
            if !table.isPractice {
                ForEach(Array(zip(YutWire.reactionKeys.prefix(4), ["😄", "❤️", "😢", "😠"])), id: \.0) { key, face in
                    Button(face) { Task { await store.react(key) } }
                        .buttonStyle(.plain).font(.system(size: 17))
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(YutPalette.card))
                        .overlay(Circle().strokeBorder(YutPalette.stroke))
                }
            }
            Spacer()
            Button {
                if table.isPractice { store.leavePractice() } else { Task { await store.leaveMatch(); store.backToLobby() } }
            } label: {
                Text(YutNoticeText.leaveGame).font(.system(size: 12, weight: .medium)).foregroundStyle(YutPalette.label2)
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .overlay(Capsule().strokeBorder(YutPalette.stroke, lineWidth: 1.2))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 결과

    private var result: some View {
        let won = table.mySide != nil && game.winnerSide == table.mySide
        let title = table.isVoid ? YutNoticeText.voided : (won ? YutNoticeText.youWon : (table.mySide == nil
            ? YutNoticeText.won(game.winnerSide.map(table.sideName) ?? YutNoticeText.someone) : YutNoticeText.youLost))
        return VStack(spacing: 10) {
            Text(title).font(.system(size: 30, weight: .heavy, design: .rounded))
                .foregroundStyle(won ? TugPalette.won : YutPalette.label)
            if !table.isVoid, table.mySide != nil {
                Text(YutNoticeText.finishReason(won: won)).font(.callout).foregroundStyle(YutPalette.label2)
            }
            HStack(spacing: 12) {
                Button(YutNoticeText.backToLobby) { store.backToLobby() }
                if table.isPractice {
                    Button(YutNoticeText.playAgain) { store.startPractice() }.buttonStyle(.borderedProminent).tint(GamesYutPalette.me)
                }
            }
            .padding(.top, 4)
        }
        .padding(.horizontal, 40).padding(.vertical, 24)
        .background(RoundedRectangle(cornerRadius: 18).fill(YutPalette.window.opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(YutPalette.stroke))
        .shadow(color: .black.opacity(0.25), radius: 14, y: 5)
    }
}

// MARK: - 미니게임 사이드바 문

enum YutEntryIcon {
    static let symbol = "circle.grid.cross"
    static let fallbackSymbol = "circle.grid.3x3"

    @MainActor
    static var resolved: String {
        NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil ? symbol : fallbackSymbol
    }
}

/// 미니게임 창 사이드바의 아잉 윷놀이 문(아홉째).
struct MiniGameYutEntryButton: View {
    static let title = YutNoticeText.title
    static let help = "1:1로 윷을 던져 말 넷을 먼저 내보내요. 루비는 걸지 않아요."

    var hasInvite: Bool = false
    /// 〔GGL〕 내 그룹이 막았고 하던 판이 없으면 까닭 — 줄 끝 자물쇠 · 흐림 0.55 · 말풍선 까닭(문 함수도 같은 판정으로 창을 열지 않는다).
    var lockReason: String? = nil
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: YutEntryIcon.resolved, tint: CheckTheme.accent, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, lockReason: lockReason, action: action)
    }
}
