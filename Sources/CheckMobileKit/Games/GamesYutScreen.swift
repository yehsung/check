#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 윷놀이 1:1 폰 화면(맥 feat/aing-yut 와 같은 서버 · 같은 규칙 — 대표 #d_Z2rb2dQABrTX "1대1만" · 판돈 없음 · 순위 = 이긴 판).
// 로비(12-11 새 틀: 그림 띠 · 받은 초대 · 기다리는 방 + 방 만들기 · 연습 · 순위 · 머리 책 = 규칙) → 내 방(방 사람 · 부르기 · 시작) → 판 → 결과.
// 상태 · 판정 · 보고는 전부 코어 `YutStore` 다. 이 파일은 그리기와 손짓만 한다. 문구는 코어 `YutNoticeText` + 아래 폰 줄.

struct GamesYutScreen: View {
    let store: GamesStore

    var body: some View {
        let yut = store.yut
        Group {
            switch yut.screen {
            case .lobby:
                GamesYutLobby(store: store)
            case .room:
                GamesYutRoomView(store: store)
            case .playing, .finished:
                if let table = yut.table {
                    GamesYutTableView(store: store, table: table)
                } else {
                    GamesYutLobby(store: store)
                }
            }
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(YutNoticeText.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.yutScreenDidAppear() }
        .onDisappear { store.yutScreenDidDisappear() }
    }
}

// MARK: - 로비

/// 〔새 로비 12-11 · 대표 결재 #d_SsvLtxgNl7Wz · 4단계 로비 틀 §2-2〕 다른 1:1 게임과 같은 틀:
/// 머리 책(규칙 시트) → 게임 그림 띠(전적 · '루비 없이 하는 게임') → 받은 초대 → 기다리는 방(머리 오른쪽 '+ 방 만들기')
/// → 연습(컴퓨터와 1:1) → 윷놀이 순위. 옛 '방 만들기 · 공개 스위치' 카드와 '내 전적' 카드는 '+ 방 만들기' 시트와 띠로 갔다.
struct GamesYutLobby: View {
    let store: GamesStore
    @State private var makingRoom = false
    @State private var showsRules = false

    var body: some View {
        let yut = store.yut
        let blockedBy = store.yutEntryBlock
        let practiceLock = store.gameBlocks.reason(GameBlockKey.yut)
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                GamesLobbyHero(entryID: "yut", record: (yut.ranking?.me ?? yut.lobby?.me?.record).map(YutTugLobbyText.yutRecord),
                               ruby: nil, note: YutTugLobbyText.yutHeroNote)
                if let notice = yut.notice {
                    InlineNotice(text: notice, kind: .info)
                }
                if let blockedBy, let line = ChessPhoneText.entryBlockNotice(playing: blockedBy.text, blocked: .yut) {
                    InlineNotice(text: line, kind: .info)
                }
                if yut.updateRequired {
                    InlineNotice(text: YutNoticeText.updateRequired, kind: .error)
                }
                // 받은 초대 · 기다리는 방 줄은 '방금 · n분째'가 흐른다 — 15초마다 다시 쓴다.
                TimelineView(.periodic(from: .now, by: 15)) { _ in
                    rooms(blockedBy: blockedBy)
                }
                SectionHeader(YutTugLobbyText.practiceHeading)
                GamesLobbyPracticeCard(title: YutTugLobbyText.yutPracticeTitle, subtitle: YutTugLobbyText.yutPracticeLine,
                                       enabled: practiceLock == nil, lockReason: practiceLock,
                                       hint: practiceLock ?? YutTugLobbyText.yutPracticeLine) {
                    yut.startPractice()
                }
                ranking
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .refreshable { await yut.refreshAll() }
        .task { await yut.loadRanking() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                GamesRulesBookButton(label: YutTugLobbyText.yutRulesTitle) { showsRules = true }
            }
        }
        .sheet(isPresented: $showsRules) {
            GamesRulesListSheet(title: YutTugLobbyText.yutRulesTitle, lines: YutTugLobbyText.yutRules())
        }
        .sheet(isPresented: $makingRoom) {
            GamesYutMakeRoomSheet(store: store)
        }
    }

    @ViewBuilder
    private func rooms(blockedBy: GamesBusyGame?) -> some View {
        let yut = store.yut
        let enabled = blockedBy == nil && !yut.isWorking && !yut.updateRequired
        let nowMs = yut.estimatedServerNowMs
        VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            let invites = yut.visibleInvites
            if !invites.isEmpty {
                SectionHeader(YutTugLobbyText.yutInvitesHeading)
                InsetGroup {
                    ForEach(Array(invites.enumerated()), id: \.element.id) { index, room in
                        let hostName = room.host?.name ?? YutNoticeText.someone
                        GamesLobbyInviteRow {
                            face(room)
                        } texts: {
                            VStack(alignment: .leading, spacing: 1) {
                                PersonName(YutTugLobbyText.roomOf(hostName))
                                Text(YutTugLobbyText.yutInviteLine(agoMs: nowMs - (room.createdAtMs ?? nowMs)))
                                    .font(MobileTheme.rowSubtitle)
                                    .foregroundStyle(MobileTheme.label2)
                                    .lineLimit(1)
                            }
                            .accessibilityElement(children: .combine)
                        } decline: {
                            AingButton(YutTugLobbyText.decline, kind: .gray, size: .sm) {
                                Task { await yut.decline(roomID: room.id) }
                            }
                            .disabled(yut.isWorking)
                        } accept: {
                            AingButton(YutTugLobbyText.join, kind: .filled, size: .sm) {
                                Task { await yut.join(roomID: room.id) }
                            }
                            .disabled(!enabled)
                        }
                        if index < invites.count - 1 {
                            Rectangle().fill(MobileTheme.separator).frame(height: MobileTheme.hairline)
                                .padding(.leading, MobileTheme.cardPadding + 40 + MobileTheme.space3)
                        }
                    }
                }
            }
            SectionHeader(YutTugLobbyText.yutRoomsHeading, trailing: .action(YutTugLobbyText.yutMakeRoom) { makingRoom = true })
            InsetGroup {
                let rooms = yut.visiblePublicRooms
                if rooms.isEmpty {
                    Text(YutTugLobbyText.yutNoRooms)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(MobileTheme.cardPadding)
                } else {
                    ForEach(Array(rooms.enumerated()), id: \.element.id) { offset, room in
                        GroupRow(divider: offset == rooms.count - 1 ? .none : .inset(MobileTheme.cardPadding + 40 + MobileTheme.space3), minHeight: 64) {
                            face(room)
                            VStack(alignment: .leading, spacing: 1) {
                                PersonName(YutTugLobbyText.roomOf(room.host?.name ?? YutNoticeText.someone))
                                Text(YutTugLobbyText.yutRoomLine(waitedMs: nowMs - (room.createdAtMs ?? nowMs)))
                                    .font(MobileTheme.rowSubtitle)
                                    .foregroundStyle(MobileTheme.label2)
                                    .lineLimit(1)
                            }
                            .accessibilityElement(children: .combine)
                            Spacer(minLength: 8)
                            AingButton(YutTugLobbyText.join, kind: enabled ? .tinted : .gray, size: .sm) {
                                Task { await yut.join(roomID: room.id) }
                            }
                            .disabled(!enabled)
                            .fixedSize()
                        }
                    }
                }
            }
        }
    }

    private func face(_ room: YutRoom) -> some View {
        PersonAvatar(name: room.host?.name ?? YutNoticeText.someone, colorSeed: room.host?.userId ?? room.id,
                     url: room.host?.avatarUrl.flatMap(URL.init(string:)), userID: room.host?.userId, size: 40,
                     characterHint: room.host?.character)
    }

    /// 윷놀이 순위(이긴 판 수 · 같으면 판 적은 쪽 — 서버 `yut_ranking`) — 다른 1:1 게임과 같은 공용 순위 줄.
    private var ranking: some View {
        let yut = store.yut
        return VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            SectionHeader(YutTugLobbyText.yutRankingHeading, trailing: .text(YutTugLobbyText.yutRankingRule))
            InsetGroup {
                if let rows = yut.ranking?.rows, !rows.isEmpty {
                    let shown = Array(rows.prefix(20))
                    ForEach(Array(shown.enumerated()), id: \.offset) { offset, row in
                        GamesSimpleRankRow(rank: row.rank, name: row.user?.name ?? YutNoticeText.someone,
                                           id: row.user?.userId ?? "rank-\(row.rank)",
                                           url: row.user?.avatarUrl.flatMap(URL.init(string:)), characterID: row.user?.character,
                                           value: YutTugLobbyText.yutRankValue(wins: row.wins),
                                           detail: YutTugLobbyText.yutRankDetail(games: row.games),
                                           isMe: row.isMe == true, isLast: offset == shown.count - 1)
                    }
                } else {
                    Text(yut.ranking == nil ? YutTugLobbyText.rankLoading : YutTugLobbyText.rankEmpty)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(MobileTheme.cardPadding)
                }
            }
        }
    }
}

/// '+ 방 만들기' 시트 — 누구나 들어오는 방 / 부른 사람만 고르고 [방 만들기]. 만들면 '내 방' 화면으로 간다(코어가 방을 세운다).
struct GamesYutMakeRoomSheet: View {
    let store: GamesStore
    @Environment(\.dismiss) private var dismiss
    @State private var isPublic = true

    var body: some View {
        let yut = store.yut
        VStack(spacing: 0) {
            SheetHeader(YutTugLobbyText.makeRoomTitle, onClose: { dismiss() })
            VStack(spacing: MobileTheme.space4) {
                InsetGroup {
                    option(true, title: YutTugLobbyText.makeRoomPublic, line: YutTugLobbyText.makeRoomPublicLine)
                    Rectangle().fill(MobileTheme.separator).frame(height: MobileTheme.hairline)
                        .padding(.leading, MobileTheme.cardPadding)
                    option(false, title: YutTugLobbyText.makeRoomPrivate, line: YutTugLobbyText.makeRoomPrivateLine)
                }
                AingButton(YutTugLobbyText.makeRoomConfirm, kind: .filled, size: .lg, fillsWidth: true, isBusy: yut.isWorking) {
                    Task {
                        await yut.createRoom(isPublic: isPublic)
                        dismiss()
                    }
                }
                .disabled(yut.isWorking || yut.updateRequired || store.yutEntryBlock != nil)
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.space4)
            Spacer(minLength: 0)
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .presentationDetents([.medium])
        .presentationDragIndicator(.hidden)
    }

    private func option(_ value: Bool, title: String, line: String) -> some View {
        let picked = isPublic == value
        return Button { isPublic = value } label: {
            HStack(spacing: MobileTheme.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(MobileTheme.type15Strong)
                        .foregroundStyle(MobileTheme.label)
                    Text(line)
                        .font(MobileTheme.type13)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(picked ? MobileTheme.accent : MobileTheme.label3Text)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, MobileTheme.cardPadding)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

// MARK: - 방

/// '내 방'(또는 들어간 방) — 머리 부제 '내 방 · 1/2' → 방 사람(두 자리 · 빈 자리) → 안내 한 줄 → [방 닫기][시작] → 부를 사람.
struct GamesYutRoomView: View {
    let store: GamesStore
    @State private var showsRules = false

    var body: some View {
        let yut = store.yut
        let room = yut.shownRoom
        // 자리는 들어온 사람만 앉는다(방장 먼저) — 부른 사람은 아래 '부를 사람' 줄의 [부름]으로 보인다(시안 그대로).
        let everyone = room?.members ?? []
        let members = everyone.filter { $0.state == "joined" }.sorted { ($0.isHost == true ? 0 : 1) < ($1.isHost == true ? 0 : 1) }
        let joined = members.count
        let seats = room?.seatsMax ?? 2
        let isHost = yut.isHostOfRoom
        let me = store.context.session.session?.userID.lowercased()
        let taken = Set(everyone.compactMap { $0.user?.userId?.lowercased() })
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                if let notice = yut.notice {
                    InlineNotice(text: notice, kind: .info)
                }
                SectionHeader(YutTugLobbyText.roomMembersHeading, trailing: .text(YutTugLobbyText.roomCount(joined, seats)))
                InsetGroup {
                    let empties = max(0, seats - members.count)
                    ForEach(Array(members.enumerated()), id: \.offset) { offset, member in
                        let name = member.user?.name ?? YutNoticeText.someone
                        GroupRow(divider: offset == members.count - 1 && empties == 0 ? .none : .inset(MobileTheme.cardPadding + 40 + MobileTheme.space3), minHeight: 64) {
                            PersonAvatar(name: name, colorSeed: member.user?.userId ?? name, url: member.user?.avatarUrl.flatMap(URL.init(string:)),
                                         userID: member.user?.userId, size: 40, characterHint: member.user?.character)
                            VStack(alignment: .leading, spacing: 1) {
                                PersonName(name, isMe: member.user?.userId?.lowercased() == me)
                                Text(YutTugLobbyText.memberLine(isHost: member.isHost == true, state: member.state))
                                    .font(MobileTheme.rowSubtitle)
                                    .foregroundStyle(MobileTheme.label2)
                            }
                            .accessibilityElement(children: .combine)
                            Spacer(minLength: 0)
                        }
                    }
                    ForEach(0..<empties, id: \.self) { index in
                        GroupRow(divider: index == empties - 1 ? .none : .inset(MobileTheme.cardPadding + 40 + MobileTheme.space3), minHeight: 64) {
                            Circle()
                                .strokeBorder(MobileTheme.label3Text, style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
                                .frame(width: 40, height: 40)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(YutTugLobbyText.emptySeat)
                                    .font(MobileTheme.rowTitle)
                                    .foregroundStyle(MobileTheme.label3Text)
                                Text(YutTugLobbyText.emptySeatLine)
                                    .font(MobileTheme.rowSubtitle)
                                    .foregroundStyle(MobileTheme.label2)
                            }
                            .accessibilityElement(children: .combine)
                            Spacer(minLength: 0)
                        }
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label3Text)
                        .accessibilityHidden(true)
                    Text(isHost ? YutTugLobbyText.hostHint(isPublic: room?.isPublic ?? false, full: joined >= seats) : YutNoticeText.waitingForHost)
                        .font(MobileTheme.type12Regular)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 4)
                if isHost {
                    HStack(spacing: 10) {
                        AingButton(YutTugLobbyText.closeRoom, kind: .gray, size: .lg, fillsWidth: true) {
                            Task { await yut.leaveRoom() }
                        }
                        AingButton(YutTugLobbyText.start, kind: .filled, size: .lg, fillsWidth: true, isBusy: yut.isWorking) {
                            Task { await yut.start() }
                        }
                        .disabled(joined < 2 || yut.isWorking)
                    }
                } else {
                    AingButton(YutTugLobbyText.leaveRoom, kind: .gray, size: .lg, fillsWidth: true) {
                        Task { await yut.leaveRoom() }
                    }
                }
                if isHost {
                    let users = yut.visibleUsers
                    SectionHeader(YutTugLobbyText.roomInviteHeading,
                                  trailing: users.isEmpty ? .none : .text(YutTugLobbyText.peopleCount(users.count)))
                    InsetGroup {
                        if users.isEmpty {
                            Text(TugNoticeText.noPeople)
                                .font(.footnote)
                                .foregroundStyle(MobileTheme.label2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(MobileTheme.cardPadding)
                        }
                        ForEach(Array(users.enumerated()), id: \.offset) { offset, user in
                            let called = user.userId.map { taken.contains($0.lowercased()) } ?? false
                            GroupRow(divider: offset == users.count - 1 ? .none : .inset(MobileTheme.cardPadding + 40 + MobileTheme.space3), minHeight: 64) {
                                PersonAvatar(name: user.name, colorSeed: user.userId ?? user.name, status: user.isWorking == true ? .working : nil,
                                             url: user.avatarUrl.flatMap(URL.init(string:)), userID: user.userId, size: 40,
                                             characterHint: user.character)
                                VStack(alignment: .leading, spacing: 1) {
                                    PersonName(user.name)
                                    GamesYutTugStatusLine(text: YutTugLobbyText.yutUserStatus(user), working: user.isWorking == true && user.canBeInvited)
                                }
                                .accessibilityElement(children: .combine)
                                Spacer(minLength: 8)
                                if called {
                                    AingButton(YutTugLobbyText.invitedButton, kind: .gray, size: .sm) {}
                                        .disabled(true)
                                        .fixedSize()
                                } else if let id = user.userId {
                                    AingButton(YutTugLobbyText.invite, kind: user.canBeInvited ? .tinted : .gray, size: .sm) {
                                        Task { await yut.invite(userID: id) }
                                    }
                                    .disabled(!user.canBeInvited || yut.isWorking)
                                    .fixedSize()
                                }
                            }
                            .opacity(GamesYutPhoneText.userOpacity(user))   // 〔GGL §6-1〕 이 게임을 못 하는 사람 — 줄째 흐리게(맨 뒤 정렬은 코어 `visibleUsers`)
                        }
                    }
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .refreshable { await yut.refreshAll() }
        .toolbar {
            ToolbarItem(placement: .principal) {
                GamesNavTitle(title: YutNoticeText.title) {
                    Text(YutTugLobbyText.roomSubtitle(isMine: isHost, hostName: room?.host?.name ?? YutNoticeText.someone, joined: joined, max: seats))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                GamesRulesBookButton(label: YutTugLobbyText.yutRulesTitle) { showsRules = true }
            }
        }
        .sheet(isPresented: $showsRules) {
            GamesRulesListSheet(title: YutTugLobbyText.yutRulesTitle, lines: YutTugLobbyText.yutRules())
        }
    }
}

// 판 화면은 `GamesYutMatch.swift`(1.0.26 새 디자인).
#endif
