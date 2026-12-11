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

    var body: some View {
        ZStack {
            YutPalette.window.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                header
                switch store.screen {
                case .lobby: YutLobbyView(store: store)
                case .room: YutRoomView(store: store)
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

struct YutLobbyView: View {
    @Bindable var store: YutStore
    @State private var isPublic = true

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 14) {
                card {
                    Text(YutNoticeText.practiceTitle).font(.headline)
                    Text(YutNoticeText.practiceDetail).font(.callout).foregroundStyle(.secondary)
                    Button("컴퓨터와 1:1") { store.startPractice() }
                        .buttonStyle(.borderedProminent)
                }
                card {
                    Text(YutNoticeText.roomTitle).font(.headline)
                    Text(YutNoticeText.roomDetail).font(.callout).foregroundStyle(.secondary)
                    Toggle("공개 방(누구나 들어와요)", isOn: $isPublic)
                    Button("방 만들기") { Task { await store.createRoom(isPublic: isPublic) } }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.isWorking || store.updateRequired)
                }
                // 순위 응답의 내 줄(전적 + 등수, 한 응답이라 서로 맞다)을 먼저, 없으면 로비 전적.
                if let record = store.ranking?.me ?? store.lobby?.me?.record {
                    card {
                        Text("내 전적").font(.headline)
                        Text("\(record.games)판 \(record.wins)승" + (record.rank.map { " · \($0)등" } ?? ""))
                            .font(.title3.monospacedDigit())
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(width: 440)

            VStack(alignment: .leading, spacing: 14) {
                if !store.visibleInvites.isEmpty {
                    card {
                        Text(YutNoticeText.invitesTitle).font(.headline)
                        ForEach(store.visibleInvites) { room in
                            HStack {
                                YutRoomLine(room: room)
                                Spacer()
                                Button("들어가기") { Task { await store.join(roomID: room.id) } }.buttonStyle(.borderedProminent)
                                Button("거절") { Task { await store.decline(roomID: room.id) } }
                            }
                        }
                    }
                }
                card {
                    Text(YutNoticeText.publicRoomsTitle).font(.headline)
                    let rooms = store.visiblePublicRooms
                    if rooms.isEmpty {
                        Text(YutNoticeText.noPublicRooms).foregroundStyle(.secondary)
                    }
                    ForEach(rooms) { room in
                        HStack {
                            YutRoomLine(room: room)
                            Spacer()
                            Button("들어가기") { Task { await store.join(roomID: room.id) } }
                        }
                    }
                }
                if let rows = store.ranking?.rows, !rows.isEmpty {
                    card {
                        Text("이긴 판 순위").font(.headline)
                        ForEach(rows.prefix(8), id: \.self) { row in
                            HStack {
                                Text("\(row.rank)").frame(width: 24, alignment: .trailing).monospacedDigit()
                                Text(row.user?.name ?? YutNoticeText.someone).fontWeight(row.isMe == true ? .bold : .regular)
                                Spacer()
                                Text("\(row.wins)승 · \(row.games)판").monospacedDigit().foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .task { await store.loadRanking() }
    }

    @ViewBuilder
    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(YutPalette.card))
    }
}

struct YutRoomLine: View {
    let room: YutRoom

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(room.host?.name ?? YutNoticeText.someone)의 방").fontWeight(.semibold)
            Text("\(YutNoticeText.roomCount(room.joinedCount ?? 1, room.seatsMax ?? 2)) · " + YutNoticeText.oneOnOne)
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: - 방

struct YutRoomView: View {
    @Bindable var store: YutStore

    var body: some View {
        let room = store.shownRoom
        let members = room?.members ?? []
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(room?.host?.name ?? YutNoticeText.someone)의 방").font(.title2.bold())
                Text("\(YutNoticeText.roomCount(members.filter { $0.state == "joined" }.count, room?.seatsMax ?? 2)) · "
                     + YutNoticeText.oneOnOne
                     + ((room?.isPublic ?? false) ? " · 공개 방" : " · 초대한 사람만"))
                    .foregroundStyle(.secondary)
                ForEach(members, id: \.self) { member in
                    HStack(spacing: 10) {
                        YutAingToken(side: (members.firstIndex(of: member) ?? 0) % 4, size: 26)
                        Text(member.user?.name ?? YutNoticeText.someone)
                        if member.isHost == true { Text("방장").font(.caption).foregroundStyle(YutPalette.highlight) }
                        Spacer()
                        Text(member.state == "invited" ? "부르는 중" : "들어옴").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                HStack {
                    if store.isHostOfRoom {
                        Button("시작") { Task { await store.start() } }
                            .buttonStyle(.borderedProminent)
                            .disabled(members.filter { $0.state == "joined" }.count < 2 || store.isWorking)
                    } else {
                        Text(YutNoticeText.waitingForHost).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(store.isHostOfRoom ? "방 닫기" : "나가기") { Task { await store.leaveRoom() } }
                }
            }
            .padding(18)
            .frame(width: 440)
            .background(RoundedRectangle(cornerRadius: 14).fill(YutPalette.card))

            if store.isHostOfRoom {
                VStack(alignment: .leading, spacing: 10) {
                    Text(YutNoticeText.inviteTitle).font(.headline)
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(store.visibleUsers, id: \.self) { user in
                                HStack {
                                    Circle().fill(user.isWorking == true ? Color.green : Color.gray.opacity(0.5)).frame(width: 8)
                                    Text(user.name)
                                    Spacer()
                                    if user.gameBlocked == true {
                                        // 〔GGL〕 그룹이 막아 윷놀이를 못 하는 사람 — 부르기 대신 '이 게임 못 함'(안드로이드 판 14 부르기 줄).
                                        Text(GameBlockText.lobbyUserBlocked).font(.caption).foregroundStyle(.secondary)
                                    } else if user.inMatch == true {
                                        Text("대결 중").font(.caption).foregroundStyle(.secondary)
                                    } else if let id = user.userId {
                                        Button("부르기") { Task { await store.invite(userID: id) } }
                                            .disabled(!user.canBeInvited)
                                    }
                                }
                                .padding(.vertical, 4)
                                .opacity(user.gameBlocked == true ? MiniGameLockBadge.lockedOpacity : 1)   // 〔GGL〕 흐리게 0.55
                            }
                        }
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14).fill(YutPalette.card))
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
