#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 윷놀이 1:1 폰 화면(맥 feat/aing-yut 와 같은 서버 · 같은 규칙 — 대표 #d_Z2rb2dQABrTX "1대1만" · 판돈 없음 · 순위 = 이긴 판).
// 로비(받은 초대 · 연습 · 방 만들기 · 들어갈 수 있는 방 · 전적 · 순위) → 방(멤버 · 부르기 · 시작) → 판(말판 · 윷 · 결과 줄 · 자리) → 결과.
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

struct GamesYutLobby: View {
    let store: GamesStore
    @State private var isPublic = true

    var body: some View {
        let yut = store.yut
        let blockedBy = store.yutEntryBlock
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                Text(YutNoticeText.noStake)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                if let notice = yut.notice {
                    InlineNotice(text: notice, kind: .info)
                }
                if let blockedBy, let line = ChessPhoneText.entryBlockNotice(playing: blockedBy.text, blocked: .yut) {
                    InlineNotice(text: line, kind: .info)
                }
                if yut.updateRequired {
                    InlineNotice(text: YutNoticeText.updateRequired, kind: .error)
                }
                if !yut.visibleInvites.isEmpty {
                    SectionHeader(YutNoticeText.invitesTitle)
                    InsetGroup {
                        ForEach(Array(yut.visibleInvites.enumerated()), id: \.element.id) { offset, room in
                            roomRow(room, last: offset == yut.visibleInvites.count - 1, canDecline: true, blockedBy: blockedBy)
                        }
                    }
                }
                SectionHeader(YutNoticeText.practiceTitle)
                InsetGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(YutNoticeText.practiceDetail)
                            .font(.footnote)
                            .foregroundStyle(MobileTheme.label2)
                        AingButton(GamesYutPhoneText.startPractice, kind: .tinted, size: .md, fillsWidth: true) {
                            yut.startPractice()
                        }
                    }
                    .padding(MobileTheme.cardPadding)
                }
                SectionHeader(YutNoticeText.roomTitle)
                InsetGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(YutNoticeText.roomDetail)
                            .font(.footnote)
                            .foregroundStyle(MobileTheme.label2)
                        Toggle(GamesYutPhoneText.publicToggle, isOn: $isPublic)
                            .font(.subheadline)
                        AingButton(GamesYutPhoneText.makeRoom, kind: .filled, size: .md, fillsWidth: true, isBusy: yut.isWorking) {
                            Task { await yut.createRoom(isPublic: isPublic) }
                        }
                        .disabled(yut.isWorking || yut.updateRequired || blockedBy != nil)
                    }
                    .padding(MobileTheme.cardPadding)
                }
                SectionHeader(YutNoticeText.publicRoomsTitle)
                InsetGroup {
                    let rooms = yut.visiblePublicRooms
                    if rooms.isEmpty {
                        Text(YutNoticeText.noPublicRooms)
                            .font(.footnote)
                            .foregroundStyle(MobileTheme.label2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(MobileTheme.cardPadding)
                    } else {
                        ForEach(Array(rooms.enumerated()), id: \.element.id) { offset, room in
                            roomRow(room, last: offset == rooms.count - 1, canDecline: false, blockedBy: blockedBy)
                        }
                    }
                }
                // 순위 응답의 내 줄(전적 + 등수, 한 응답이라 서로 맞다)을 먼저, 없으면 로비 전적.
                if let record = yut.ranking?.me ?? yut.lobby?.me?.record {
                    SectionHeader(GamesYutPhoneText.recordTitle)
                    InsetGroup {
                        Text(GamesYutPhoneText.record(record))
                            .font(.title3.monospacedDigit())
                            .foregroundStyle(MobileTheme.label)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(MobileTheme.cardPadding)
                    }
                }
                if let rows = yut.ranking?.rows, !rows.isEmpty {
                    SectionHeader(GamesYutPhoneText.rankingTitle)
                    InsetGroup {
                        let shown = Array(rows.prefix(10))
                        ForEach(Array(shown.enumerated()), id: \.offset) { offset, row in
                            GroupRow(divider: offset == shown.count - 1 ? .none : .inset(MobileTheme.cardPadding + 28 + 36 + MobileTheme.space3), minHeight: 52) {
                                Text("\(row.rank)")
                                    .font(.subheadline.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(MobileTheme.label2)
                                    .frame(width: 24, alignment: .trailing)
                                PersonAvatar(name: row.user?.name ?? YutNoticeText.someone, colorSeed: row.user?.userId ?? "\(row.rank)",
                                             url: row.user?.avatarUrl.flatMap(URL.init(string:)), userID: row.user?.userId, size: 36,
                                             characterHint: row.user?.character)
                                PersonName(row.user?.name ?? YutNoticeText.someone)
                                    .fontWeight(row.isMe == true ? .bold : .regular)
                                Spacer(minLength: 8)
                                Text(GamesYutPhoneText.rankRow(wins: row.wins, games: row.games))
                                    .font(.footnote.monospacedDigit())
                                    .foregroundStyle(MobileTheme.label2)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .refreshable { await yut.refreshAll() }
        .task { await yut.loadRanking() }
    }

    @ViewBuilder
    private func roomRow(_ room: YutRoom, last: Bool, canDecline: Bool, blockedBy: GamesBusyGame?) -> some View {
        let yut = store.yut
        let hostName = room.host?.name ?? YutNoticeText.someone
        let enabled = blockedBy == nil && !yut.isWorking && !yut.updateRequired
        GroupRow(divider: last ? .none : .inset(MobileTheme.cardPadding + 36 + MobileTheme.space3), minHeight: 60) {
            PersonAvatar(name: hostName, colorSeed: room.host?.userId ?? room.id, url: room.host?.avatarUrl.flatMap(URL.init(string:)),
                         userID: room.host?.userId, size: 36, characterHint: room.host?.character)
            VStack(alignment: .leading, spacing: 1) {
                PersonName(GamesYutPhoneText.roomOf(hostName))
                Text("\(YutNoticeText.roomCount(room.joinedCount ?? 1, room.seatsMax ?? 2)) · \(YutNoticeText.oneOnOne)")
                    .font(MobileTheme.rowSubtitle)
                    .foregroundStyle(MobileTheme.label2)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if canDecline {
                AingButton(GamesYutPhoneText.decline, kind: .gray, size: .sm) {
                    Task { await yut.decline(roomID: room.id) }
                }
                .fixedSize()
            }
            AingButton(GamesYutPhoneText.join, kind: enabled ? .tinted : .gray, size: .sm) {
                Task { await yut.join(roomID: room.id) }
            }
            .disabled(!enabled)
            .fixedSize()
        }
    }
}

// MARK: - 방

struct GamesYutRoomView: View {
    let store: GamesStore

    var body: some View {
        let yut = store.yut
        let room = yut.shownRoom
        let members = room?.members ?? []
        let joined = members.filter { $0.state == "joined" }.count
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                if let notice = yut.notice {
                    InlineNotice(text: notice, kind: .info)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(GamesYutPhoneText.roomOf(room?.host?.name ?? YutNoticeText.someone))
                        .font(.title3.bold())
                        .foregroundStyle(MobileTheme.label)
                    Text("\(YutNoticeText.roomCount(joined, room?.seatsMax ?? 2)) · \(YutNoticeText.oneOnOne)"
                         + ((room?.isPublic ?? false) ? " · 공개 방" : " · 초대한 사람만"))
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                }
                .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                InsetGroup {
                    ForEach(Array(members.enumerated()), id: \.offset) { offset, member in
                        let name = member.user?.name ?? YutNoticeText.someone
                        GroupRow(divider: offset == members.count - 1 ? .none : .inset(MobileTheme.cardPadding + 36 + MobileTheme.space3), minHeight: 52) {
                            PersonAvatar(name: name, colorSeed: member.user?.userId ?? name, url: member.user?.avatarUrl.flatMap(URL.init(string:)),
                                         userID: member.user?.userId, size: 36, characterHint: member.user?.character)
                            PersonName(name)
                            if member.isHost == true {
                                Text(GamesYutPhoneText.host)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(MobileTheme.accent)
                            }
                            Spacer(minLength: 8)
                            Text(GamesYutPhoneText.memberState(member.state))
                                .font(.footnote)
                                .foregroundStyle(MobileTheme.label2)
                        }
                    }
                }
                if yut.isHostOfRoom {
                    AingButton(GamesYutPhoneText.start, kind: .filled, size: .lg, fillsWidth: true, isBusy: yut.isWorking) {
                        Task { await yut.start() }
                    }
                    .disabled(joined < 2 || yut.isWorking)
                } else {
                    Text(YutNoticeText.waitingForHost)
                        .font(.subheadline)
                        .foregroundStyle(MobileTheme.label2)
                        .frame(maxWidth: .infinity)
                }
                AingButton(yut.isHostOfRoom ? GamesYutPhoneText.closeRoom : GamesYutPhoneText.leaveRoom, kind: .gray, size: .md, fillsWidth: true) {
                    Task { await yut.leaveRoom() }
                }
                if yut.isHostOfRoom {
                    SectionHeader(YutNoticeText.inviteTitle)
                    InsetGroup {
                        let users = yut.visibleUsers
                        ForEach(Array(users.enumerated()), id: \.offset) { offset, user in
                            GroupRow(divider: offset == users.count - 1 ? .none : .inset(MobileTheme.cardPadding + 36 + MobileTheme.space3), minHeight: 52) {
                                PersonAvatar(name: user.name, colorSeed: user.userId ?? user.name, status: user.isWorking == true ? .working : nil,
                                             url: user.avatarUrl.flatMap(URL.init(string:)), userID: user.userId, size: 36,
                                             characterHint: user.character)
                                PersonName(user.name)
                                Spacer(minLength: 8)
                                if let lock = GamesYutPhoneText.inviteLock(user) {
                                    Text(lock)
                                        .font(.footnote)
                                        .foregroundStyle(MobileTheme.label2)
                                } else if let id = user.userId {
                                    AingButton(GamesYutPhoneText.invite, kind: user.canBeInvited ? .tinted : .gray, size: .sm) {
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
    }
}

// 판 화면은 `GamesYutMatch.swift`(1.0.26 새 디자인).
#endif
