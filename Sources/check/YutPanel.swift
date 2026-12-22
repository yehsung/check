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
        Group {
            switch store.screen {
            // 〔0.4.7 대기창 한 모양 #d_OXH1glyynva3〕 로비 · 내 방 = 공용 대기창(820×600). 판 화면은 확인받은 그대로 판 크기.
            case .lobby:
                YutLobbyView(store: store, clips: clipsForRender).duelWindowStage(.lobby, isActive: isLiveWindow)
            case .room:
                YutRoomView(store: store, clips: clipsForRender).duelWindowStage(.lobby, isActive: isLiveWindow)
            case .playing, .finished:
                if let table = store.table {
                    board(table).duelWindowStage(.board(YutWindowLayout.contentSize), isActive: isLiveWindow)
                } else {
                    YutLobbyView(store: store, clips: clipsForRender).duelWindowStage(.lobby, isActive: isLiveWindow)
                }
            }
        }
        .onAppear {
            if let url = store.host?.service.projectURL { GamesYutTugArt.shared.refreshIfNeeded(projectURL: url, isDemo: false) }
        }
    }

    /// 앱 창인가(렌더 시험이 아닌가) — 렌더 시험은 창 단계를 읽는 AppKit 뷰를 못 그린다(공용 틀 주석).
    private var isLiveWindow: Bool { fixedNow == nil && frozen == nil && !clipsForRender }

    /// 판 화면(대국 · 결과) — 지금 그대로(머리 · 판 크기 1040×680).
    private func board(_ table: YutTable) -> some View {
        ZStack {
            YutPalette.window.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                header
                YutTableView(store: store, table: table, fixedNow: fixedNow, frozen: frozen)
            }
            .padding(YutWindowLayout.padding)
        }
        .frame(width: YutWindowLayout.contentSize.width, height: YutWindowLayout.contentSize.height)
        .foregroundStyle(YutPalette.label)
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

/// 〔새 로비 · 대표 #d_SsvLtxgNl7Wz 시안 → 0.4.7 대기창 공용 부품 #d_OXH1glyynva3〕 폰과 같은 순서를 두 칸으로:
/// 왼쪽 = 그림 띠(전적 · '루비 없이 하는 게임') · 받은 초대 · 연습(컴퓨터와 1:1 ›) / 오른쪽 = 기다리는 방('+ 방 만들기' 시트) · 윷놀이 순위.
struct YutLobbyView: View {
    @Bindable var store: YutStore
    /// 렌더 시험 — 넘기는 칸 대신 자르는 칸 · 신호등 그림(앱은 false).
    var clips = false
    @State private var sheet: YutLobbySheet?
    @State private var makesPublicRoom = true

    var body: some View {
        let canAct = !store.isWorking && !store.updateRequired
        let nowMs = store.estimatedServerNowMs
        DuelLobbyFrame(title: YutNoticeText.title, onRules: { sheet = .rules }, notice: .info(store.notice),
                       sheet: YutLobbySheets.view(sheet, store: store, makesPublicRoom: $makesPublicRoom, scrolls: !clips) { sheet = nil },
                       onDismissSheet: { sheet = nil }, scrolls: !clips, drawsWindowDots: clips) {
            DuelLobbyHeroBand(art: .yut, record: (store.ranking?.me ?? store.lobby?.me?.record).map(YutTugLobbyText.yutRecord),
                              trailing: .text(YutTugLobbyText.yutHeroNote))
            let invites = store.visibleInvites
            if !invites.isEmpty {
                DuelLobbySectionHeader(title: YutTugLobbyText.yutInvitesHeading,
                                       trailing: invites.count > 1 ? .caption(DuelLobbyText.count(items: invites.count)) : .none)
                DuelLobbyCard {
                    ForEach(Array(invites.enumerated()), id: \.element.id) { index, room in
                        if index > 0 { DuelLobbyRowDivider() }
                        DuelLobbyRow(title: YutTugLobbyText.roomOf(room.host?.name ?? YutNoticeText.someone),
                                     line: .plain(YutTugLobbyText.yutInviteLine(agoMs: nowMs - (room.createdAtMs ?? nowMs))),
                                     face: { YutLobbySheets.face(room.host) }) {
                            HStack(spacing: 6) {
                                DuelLobbyButton(title: YutTugLobbyText.decline, kind: .secondary, isEnabled: !store.isWorking) {
                                    Task { await store.decline(roomID: room.id) }
                                }
                                DuelLobbyButton(title: YutTugLobbyText.join, kind: .primary, isEnabled: canAct) {
                                    Task { await store.join(roomID: room.id) }
                                }
                            }
                        }
                    }
                }
            }
            DuelLobbySectionHeader(title: DuelLobbyText.practice)
            DuelLobbyCard {
                DuelLobbyLinkRow(title: YutTugLobbyText.yutPracticeTitle, line: YutTugLobbyText.yutPracticeLine,
                                 face: { YutTugRobotFace() }, action: { store.startPractice() })
            }
        } right: {
            DuelLobbySectionHeader(title: YutTugLobbyText.yutRoomsHeading,
                                   trailing: .action(title: DuelLobbyText.createRoom, isEnabled: canAct, action: {
                                       makesPublicRoom = true
                                       sheet = .makeRoom
                                   }), isFirst: true)
            DuelLobbyCard {
                let rooms = store.visiblePublicRooms
                if rooms.isEmpty {
                    DuelLobbyEmptyRow(text: YutTugLobbyText.yutNoRooms)
                }
                ForEach(Array(rooms.enumerated()), id: \.element.id) { index, room in
                    if index > 0 { DuelLobbyRowDivider() }
                    DuelLobbyRow(title: YutTugLobbyText.roomOf(room.host?.name ?? YutNoticeText.someone),
                                 line: .plain(YutTugLobbyText.yutRoomLine(waitedMs: nowMs - (room.createdAtMs ?? nowMs))),
                                 face: { YutLobbySheets.face(room.host) }) {
                        DuelLobbyButton(title: YutTugLobbyText.join, kind: .tint, isEnabled: canAct) {
                            Task { await store.join(roomID: room.id) }
                        }
                    }
                }
            }
            DuelLobbySectionHeader(title: YutTugLobbyText.yutRankingHeading, trailing: .caption(YutTugLobbyText.yutRankingRule))
            DuelLobbyCard {
                if let rows = store.ranking?.rows, !rows.isEmpty {
                    let shown = Array(rows.prefix(10))
                    ForEach(Array(shown.enumerated()), id: \.offset) { index, row in
                        if index > 0 { DuelLobbyRowDivider() }
                        DuelLobbyRankRow(rank: row.rank, name: row.user?.name ?? YutNoticeText.someone, isMe: row.isMe == true,
                                         line: YutTugLobbyText.yutRankDetail(games: row.games), value: YutTugLobbyText.yutRankValue(wins: row.wins),
                                         face: { YutLobbySheets.face(row.user) })
                    }
                } else {
                    DuelLobbyEmptyRow(text: store.ranking == nil ? YutTugLobbyText.rankLoading : YutTugLobbyText.rankEmpty,
                                      isLoading: store.ranking == nil)
                }
            }
        }
        .task { await store.loadRanking() }
    }
}

/// 윷 대기창 시트 — 규칙(머리 책) · 방 만들기(누구나 / 부른 사람만).
enum YutLobbySheet: Equatable {
    case rules
    case makeRoom
}

@MainActor
enum YutLobbySheets {
    static func view(_ sheet: YutLobbySheet?, store: YutStore, makesPublicRoom: Binding<Bool>, scrolls: Bool,
                     close: @escaping () -> Void) -> AnyView? {
        switch sheet {
        case nil:
            return nil
        case .rules:
            return AnyView(DuelRulesSheet(title: YutTugLobbyText.yutRulesTitle, scrolls: scrolls, content: {
                ForEach(Array(YutTugLobbyText.yutRules().enumerated()), id: \.offset) { _, line in
                    DuelRulesParagraph(text: line)
                }
            }, onClose: close))
        case .makeRoom:
            return AnyView(DuelLobbySheet(title: YutTugLobbyText.makeRoomTitle, scrolls: scrolls) {
                DuelLobbyCard {
                    option(true, makesPublicRoom, YutTugLobbyText.makeRoomPublic, YutTugLobbyText.makeRoomPublicLine)
                    DuelLobbyRowDivider(inset: 16)
                    option(false, makesPublicRoom, YutTugLobbyText.makeRoomPrivate, YutTugLobbyText.makeRoomPrivateLine)
                }
            } actions: {
                DuelLobbySheetActions(confirmTitle: YutTugLobbyText.makeRoomConfirm,
                                      isConfirmEnabled: !store.isWorking && !store.updateRequired,
                                      onCancel: close,
                                      onConfirm: {
                                          let isPublic = makesPublicRoom.wrappedValue
                                          close()
                                          Task { await store.createRoom(isPublic: isPublic) }
                                      })
            })
        }
    }

    private static func option(_ value: Bool, _ selection: Binding<Bool>, _ title: String, _ line: String) -> some View {
        let picked = selection.wrappedValue == value
        return Button { selection.wrappedValue = value } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(DuelLobbyTheme.label)
                    Text(line).font(.system(size: 12.5, weight: .medium)).foregroundStyle(DuelLobbyTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: picked ? "checkmark.circle.fill" : "circle").font(.system(size: 19))
                    .foregroundStyle(picked ? DuelLobbyTheme.accent : DuelLobbyTheme.label3)
            }
            .padding(.horizontal, 16).frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }

    /// 사람 얼굴(사진 → 캐릭터 → 첫 글자).
    static func face(_ person: YutPerson?, isWorking: Bool = false) -> DuelLobbyFace {
        let name = person?.name ?? YutNoticeText.someone
        return DuelLobbyFace(name: name, userID: person?.userId, avatarURL: person?.avatarUrl.flatMap(URL.init(string:)),
                             characterHint: person?.character, isWorking: isWorking)
    }
}

// MARK: - 방

/// 내 방(또는 들어간 방) — 공용 내 방 꼴(인계 §5-4): 왼쪽 = 방 사람(방장 · 들어옴 · 부르는 중(흐리게) · 빈 자리) · 안내 한 줄 · [방 닫기][시작]
/// / 오른쪽 = 부를 사람([부르기] · 부른 사람은 '부름' · 들어온 사람은 '들어옴' 딱지).
struct YutRoomView: View {
    @Bindable var store: YutStore
    var clips = false
    @State private var sheet: YutLobbySheet?
    @State private var unused = true

    var body: some View {
        let room = store.shownRoom
        let everyone = room?.members ?? []
        let host = everyone.filter { $0.isHost == true }
        let joined = everyone.filter { $0.isHost != true && $0.state == "joined" }
        let invited = everyone.filter { $0.isHost != true && $0.state == "invited" }
        let seats = room?.seatsMax ?? 2
        let joinedCount = everyone.filter { $0.state == "joined" }.count
        let empties = max(0, seats - host.count - joined.count - invited.count)
        let isHost = store.isHostOfRoom
        let me = store.myUserID
        let hostName = room?.host?.name ?? YutNoticeText.someone
        let title = isHost ? DuelLobbyText.myRoomTitle(YutNoticeText.title) : "\(YutNoticeText.title) · \(YutTugLobbyText.roomOf(hostName))"
        DuelLobbyFrame(title: title, onRules: { sheet = .rules }, notice: .info(store.notice),
                       sheet: YutLobbySheets.view(sheet, store: store, makesPublicRoom: $unused, scrolls: !clips) { sheet = nil },
                       onDismissSheet: { sheet = nil }, scrolls: !clips, drawsWindowDots: clips) {
            DuelLobbySectionHeader(title: YutTugLobbyText.roomMembersHeading, trailing: .caption(YutTugLobbyText.roomCount(joinedCount, seats)),
                                   isFirst: true)
            DuelLobbyCard {
                let rows = host.map { ($0, DuelSeatState.host) } + joined.map { ($0, DuelSeatState.joined) } + invited.map { ($0, DuelSeatState.invited) }
                ForEach(Array(rows.enumerated()), id: \.offset) { index, item in
                    if index > 0 { DuelLobbyRowDivider() }
                    let (member, state) = item
                    DuelSeatRow(state: state, name: member.user?.name ?? YutNoticeText.someone, isMe: member.user?.userId?.lowercased() == me,
                                line: YutTugLobbyText.memberLine(isHost: member.isHost == true, state: member.state),
                                badge: state == .host ? YutTugLobbyText.host : (state == .invited ? YutTugLobbyText.invitedButton : YutTugLobbyText.joined),
                                face: { YutLobbySheets.face(member.user) })
                }
                ForEach(0..<empties, id: \.self) { index in
                    if index > 0 || !rows.isEmpty { DuelLobbyRowDivider() }
                    DuelSeatRow(state: .empty, name: YutTugLobbyText.emptySeat, line: YutTugLobbyText.emptySeatLine, face: { EmptyView() })
                }
            }
            DuelLobbyNoteLine(text: isHost ? YutTugLobbyText.hostHint(isPublic: room?.isPublic ?? false, full: joinedCount >= seats)
                                           : YutNoticeText.waitingForHost)
            HStack(spacing: 10) {
                if isHost {
                    DuelLobbyButton(title: YutTugLobbyText.closeRoom, kind: .secondary, height: 44, fillsWidth: true, isEnabled: !store.isWorking) {
                        Task { await store.leaveRoom() }
                    }
                    DuelLobbyButton(title: YutTugLobbyText.start, kind: .primary, height: 44, fillsWidth: true,
                                    isEnabled: joinedCount >= 2 && !store.isWorking) {
                        Task { await store.start() }
                    }
                } else {
                    DuelLobbyButton(title: YutTugLobbyText.leaveRoom, kind: .secondary, height: 44, fillsWidth: true, isEnabled: !store.isWorking) {
                        Task { await store.leaveRoom() }
                    }
                }
            }
            .padding(.top, 14)
        } right: {
            if isHost {
                let users = store.visibleUsers
                let joinedIDs = Set(everyone.filter { $0.state == "joined" }.compactMap { $0.user?.userId?.lowercased() })
                let invitedIDs = Set(everyone.filter { $0.state == "invited" }.compactMap { $0.user?.userId?.lowercased() })
                DuelLobbySectionHeader(title: YutTugLobbyText.roomInviteHeading,
                                       trailing: users.isEmpty ? .none : .caption(DuelLobbyText.count(people: users.count)), isFirst: true)
                DuelLobbyCard {
                    if users.isEmpty {
                        DuelLobbyEmptyRow(text: "부를 수 있는 사람이 없어요")
                    }
                    ForEach(Array(users.enumerated()), id: \.offset) { index, user in
                        if index > 0 { DuelLobbyRowDivider() }
                        let id = user.userId?.lowercased()
                        let blocked = user.gameBlocked == true
                        let working = user.isWorking == true && user.canBeInvited
                        let status = YutTugLobbyText.yutUserStatus(user)
                        // 〔GGL v2〕 같은 그룹이라 함께 못 하는 사람은 흐리게 · [부르기] 꺼짐(맨 뒤는 스토어 `visibleUsers`).
                        DuelLobbyRow(title: user.name, line: blocked ? .muted(status) : (working ? .working(status) : .plain(status)),
                                     dimmed: user.gameBlocked == true, face: { YutLobbySheets.face(user, isWorking: working) }) {
                            if let id, joinedIDs.contains(id) {
                                DuelLobbyBadge(text: YutTugLobbyText.joined)
                            } else if let id, invitedIDs.contains(id) {
                                DuelLobbyBadge(text: YutTugLobbyText.invitedButton, muted: true)
                            } else if let userID = user.userId {
                                DuelLobbyButton(title: YutTugLobbyText.invite, kind: .tint, isEnabled: user.canBeInvited && !store.isWorking) {
                                    Task { await store.invite(userID: userID) }
                                }
                            }
                        }
                    }
                }
                if users.contains(where: { $0.gameBlocked == true }) {
                    DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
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
                                  event: event, elapsed: elapsed, onTapStack: { stack, _ in tap(stack: stack) }, onConfirm: confirm)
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
                // 〔게임 스위치〕 서버가 끈 게임이면 '다시'를 숨긴다(계약 §5 — 하던 판은 끝까지, 새 판은 없음).
                if table.isPractice && !store.isSwitchedOff {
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
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: YutEntryIcon.resolved, tint: CheckTheme.accent, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, door: .yut, action: action)
    }
}
