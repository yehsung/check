import AppKit
import SwiftUI
import CheckCore

// 아잉 윷놀이 창 안(YUT/SPEC.md §4): 로비(연습 · 방 만들기 · 받은 초대 · 공개 방 · 전적) · 방(멤버 · 부르기 · 시작) · 판(말판 · 윷 · 줄 · 자리) · 결과.
// 화면은 스토어의 `screen` · `table` 만 읽는다. 문구는 코어 `YutNoticeText` 한 곳.

struct YutPanel: View {
    @Bindable var store: YutStore
    /// 렌더 시험이 시계를 고정한다.
    var fixedNow: Date? = nil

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
                        YutTableView(store: store, table: table, fixedNow: fixedNow)
                    } else {
                        YutLobbyView(store: store)
                    }
                }
            }
            .padding(YutWindowLayout.padding)
        }
        .frame(width: YutWindowLayout.contentSize.width, height: YutWindowLayout.contentSize.height)
        .foregroundStyle(Color.white)
        // 창은 darkAqua 지만 그림 뜨기(ImageRenderer)는 창 모양을 모른다 — 환경으로도 어둡게 둔다.
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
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
    @State private var seats = 4
    @State private var teams = true

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 14) {
                card {
                    Text(YutNoticeText.practiceTitle).font(.headline)
                    Text(YutNoticeText.practiceDetail).font(.callout).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button("1:1") { store.startPractice(opponents: 1) }
                        Button("3명") { store.startPractice(opponents: 2) }
                        Button("4명 두 편") { store.startPractice(opponents: 3, teams: true) }
                    }
                    .buttonStyle(.borderedProminent)
                }
                card {
                    Text(YutNoticeText.roomTitle).font(.headline)
                    Text(YutNoticeText.roomDetail).font(.callout).foregroundStyle(.secondary)
                    // 시스템 분할 단추 대신 직접 그린 칩 — 그림 뜨기(ImageRenderer)도 그대로 그린다.
                    HStack(spacing: 6) {
                        ForEach([2, 3, 4], id: \.self) { n in
                            Button("\(n)명") { seats = n }
                                .buttonStyle(.bordered)
                                .tint(seats == n ? YutPalette.highlight : .gray)
                        }
                    }
                    HStack(spacing: 16) {
                        Toggle("공개 방(누구나 들어와요)", isOn: $isPublic)
                        if seats == 4 { Toggle("4명이면 두 편", isOn: $teams) }
                    }
                    Button("방 만들기") { Task { await store.createRoom(isPublic: isPublic, seats: seats, teams: teams) } }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.isWorking || store.updateRequired)
                }
                if let record = store.lobby?.me?.record {
                    card {
                        Text("내 전적").font(.headline)
                        Text("\(record.games)판 \(record.wins)승").font(.title3.monospacedDigit())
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
                    let rooms = store.lobby?.publicRooms ?? []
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
            Text("\(YutNoticeText.roomCount(room.joinedCount ?? 1, room.seatsMax ?? 4)) · "
                 + YutNoticeText.teamsLabel(room.teams ?? false, seats: room.seatsMax ?? 4))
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
                Text("\(YutNoticeText.roomCount(members.filter { $0.state == "joined" }.count, room?.seatsMax ?? 4)) · "
                     + YutNoticeText.teamsLabel(room?.teams ?? false, seats: room?.seatsMax ?? 4)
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
                            ForEach(store.lobby?.users ?? [], id: \.self) { user in
                                HStack {
                                    Circle().fill(user.isWorking == true ? Color.green : Color.gray.opacity(0.5)).frame(width: 8)
                                    Text(user.name)
                                    Spacer()
                                    if user.inMatch == true {
                                        Text("대결 중").font(.caption).foregroundStyle(.secondary)
                                    } else if let id = user.userId {
                                        Button("부르기") { Task { await store.invite(userID: id) } }
                                            .disabled(user.capable == false)
                                    }
                                }
                                .padding(.vertical, 4)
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

// MARK: - 판

struct YutTableView: View {
    @Bindable var store: YutStore
    let table: YutTable
    var fixedNow: Date?
    @State private var chosen: YutThrow?

    /// 고른 결과(고른 것이 줄에 없으면 쓸 수 있는 첫 결과).
    private var selected: YutThrow? {
        let usable = table.legal.map(\.result)
        if let chosen, usable.contains(chosen) { return chosen }
        return table.game.pending.first { usable.contains($0) }
    }

    var body: some View {
        HStack(alignment: .top, spacing: YutWindowLayout.padding) {
            YutBoardView(table: table, selected: selected) { move in Task { await store.choose(move) } }
                .frame(width: YutWindowLayout.boardSide, height: YutWindowLayout.boardSide)
            VStack(alignment: .leading, spacing: 12) {
                seats
                Divider()
                Text(YutNoticeText.turnLine(table: table)).font(.system(size: 17, weight: .bold, design: .rounded))
                HStack(alignment: .center, spacing: 14) {
                    YutSticksView(result: table.game.lastThrow, height: 78)
                    VStack(alignment: .leading) {
                        Text(table.game.lastThrow?.name ?? " ").font(.system(size: 30, weight: .heavy, design: .rounded))
                        if let s = store.secondsLeft(now: fixedNow ?? Date()) {
                            Text(YutNoticeText.secondsLeft(s)).font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
                pending
                actions
                Spacer(minLength: 0)
                bottom
            }
            .frame(width: YutWindowLayout.sideWidth, alignment: .leading)
        }
        .overlay { if table.isFinished { result } }
    }

    private var seats: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(0..<table.game.setup.players, id: \.self) { seat in
                let side = table.game.setup.side(ofSeat: seat)
                HStack(spacing: 8) {
                    YutAingToken(side: side, size: 22)
                    Text(table.seatName(seat)).fontWeight(seat == table.mySeat ? .bold : .regular)
                    if table.isAway(seat) { Text("자리 비움").font(.caption).foregroundStyle(.orange) }
                    Spacer()
                    Text(YutNoticeText.piecesOut(table.game.outCount(side: side), of: table.game.setup.piecesPerSide))
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 8)
                    .fill(seat == table.game.turnSeat && !table.isFinished ? YutPalette.side(side).opacity(0.22) : Color.clear))
            }
        }
    }

    private var pending: some View {
        HStack(spacing: 8) {
            ForEach(Array(table.game.pending.enumerated()), id: \.offset) { _, t in
                let usable = table.legal.contains { $0.result == t }
                Button(t.name) { chosen = t }
                    .buttonStyle(.bordered)
                    .tint(selected == t ? YutPalette.highlight : .gray)
                    .disabled(!usable)
            }
        }
        .frame(height: 30)
    }

    @ViewBuilder
    private var actions: some View {
        let g = table.game
        HStack(spacing: 10) {
            Button(YutNoticeText.throwButton) { Task { await store.throwSticks() } }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!(table.isMyTurn && g.phase == .throwing) || store.isWorking)
            if let selected, let enter = table.legal.first(where: { $0.result == selected && g.pieces[g.turnSide][$0.piece].isHome }) {
                Button("\(YutNoticeText.newPiece) 올리기 (\(g.homeCount(side: g.turnSide)))") { Task { await store.choose(enter) } }
                    .controlSize(.large)
            }
        }
    }

    private var bottom: some View {
        HStack {
            if !table.isPractice, let mine = table.mySeat, table.isAway(mine) {
                Button(YutNoticeText.comeBack) { Task { await store.comeBack() } }.buttonStyle(.borderedProminent)
            }
            if !table.isPractice {
                ForEach(Array(zip(YutWire.reactionKeys.prefix(4), ["😄", "❤️", "😢", "😠"])), id: \.0) { key, face in
                    Button(face) { Task { await store.react(key) } }.buttonStyle(.plain).font(.system(size: 18))
                }
            }
            Spacer()
            Button(YutNoticeText.leaveGame) {
                if table.isPractice { store.leavePractice() } else { Task { await store.leaveMatch(); store.backToLobby() } }
            }
        }
    }

    private var result: some View {
        let g = table.game
        return VStack(spacing: 14) {
            Text(YutNoticeText.turnLine(table: table)).font(.system(size: 30, weight: .heavy, design: .rounded))
            VStack(alignment: .leading, spacing: 6) {
                ForEach((0..<g.setup.players).sorted { (table.ranks[$0] ?? 9) < (table.ranks[$1] ?? 9) }, id: \.self) { seat in
                    HStack(spacing: 10) {
                        Text(table.ranks[seat].map { "\($0)등" } ?? "–").frame(width: 40, alignment: .leading)
                        YutAingToken(side: g.setup.side(ofSeat: seat), size: 22)
                        Text(table.seatName(seat))
                    }
                }
            }
            HStack(spacing: 12) {
                if table.isPractice {
                    Button(YutNoticeText.playAgain) {
                        store.startPractice(opponents: g.setup.players - 1, teams: g.setup.teams)
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button(YutNoticeText.backToLobby) { store.backToLobby() }
            }
        }
        .padding(28)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.black.opacity(0.82)))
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
    static let help = "2~4명이 윷을 던져 말 넷을 먼저 내보내요. 루비는 걸지 않아요."

    var hasInvite: Bool = false
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: YutEntryIcon.resolved, tint: CheckTheme.accent, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, action: action)
    }
}
