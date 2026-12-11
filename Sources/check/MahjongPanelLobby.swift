import SwiftUI
import CheckCore

// MARK: - 아잉 마작 대기창(0.4.7 — 공용 틀 820×600 · 두 칸, 인계 HANDOFF-0407-lobby §3 · §10 마작 줄 · 시안 m-mahjong)
//
// 방이 없을 때 — 왼쪽 칸 = 나: ① 그림 띠(내 전적 '평균 N.NN등 · M판' · 내 루비) → ② 받은 초대(있을 때만) → ④ 연습('혼자 연습' 줄 ›).
//                오른쪽 칸 = 상대: ⑤ 기다리는 방(공개 방 · '+ 방 만들기') → ⑧ 마작 순위('평균 등수 순 · 10판 이상').
// 방에 들면 대기창이 '아잉 마작 · 내 방'이 된다(MahjongPanelRoom.swift) — 오른쪽 칸 = 부를 사람(이 파일의 `MahjongRoomInvitees`).
// 옛 [사람 │ 순위] 탭은 없앴다: 사람 부르기는 내 방에서만(방 없이 [초대]를 누르면 방 만들기가 먼저 뜨던 길이 '+ 방 만들기' 하나로).
// 관전 없음(카드 ④) · 보낸 신청 칸 없음(부른 사람은 내 방 자리 줄 '초대 중').

// MARK: 얼굴(사진 → 캐릭터 → 머리글자) — 자리마다 그 사람의 id · 사진 · 착용값

@MainActor
func mahjongLobbyFace(_ user: MahjongLobbyUser, showsWorking: Bool = false) -> DuelLobbyFace {
    DuelLobbyFace(name: user.displayName ?? "?", userID: user.id.uuidString.lowercased(),
                  avatarURL: user.avatarUrl.flatMap(URL.init(string:)), characterHint: user.character,
                  isWorking: showsWorking && user.isWorking == true)
}

@MainActor
func mahjongLobbyFace(peer: MahjongPeer?) -> DuelLobbyFace {
    DuelLobbyFace(name: peer?.displayName ?? "?", userID: peer?.id,
                  avatarURL: peer?.avatarUrl.flatMap(URL.init(string:)), characterHint: peer?.character)
}

@MainActor
func mahjongLobbyFace(rank row: MahjongRankRow) -> DuelLobbyFace {
    DuelLobbyFace(name: row.displayName ?? "?", userID: row.userId,
                  avatarURL: row.avatarUrl.flatMap(URL.init(string:)), characterHint: row.character)
}

/// 내 얼굴 — 대국 전 대기 자리 = 줄 얼굴 → **나도 사진 먼저**(12-06 결재 #d_ZyQZSTg31DEm 판정 J1): 내 사진(없으면 서버가 실어 준
/// 사진) · 이 맥에서 고른 캐릭터 · 내 id. 개인 모드처럼 사진을 모르면 캐릭터.
@MainActor
func mahjongMyFace(_ me: ChessPlayerFace, userID: String?, server: MahjongPeer? = nil) -> DuelLobbyFace {
    DuelLobbyFace(name: me.name, userID: userID, avatarURL: MahjongRoomSummary.myAvatarURL(me: me, server: server),
                  characterHint: me.characterID)
}

// MARK: - 왼쪽 칸(나)

/// 대기창 왼쪽 칸(방 없음) — ① 그림 띠 → ② 받은 초대(있을 때만 · 여러 건이면 한 카드에 줄로, 머리 오른쪽 'N건') → ④ 연습.
struct MahjongLobbyMine: View {
    let store: MahjongStore
    /// '혼자 연습' 줄 › — 지금 연습 시작 시트를 연다(고를 것이 시트 안에 있다).
    let onPractice: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbyHeroBand(art: .mahjong,
                              record: MahjongText.record(avg: store.record?.avgRank, games: store.record?.games ?? 0),
                              trailing: .ruby(store.rubyBalance ?? store.host?.rubyBalance))
            let invites = store.visibleInvites
            if !invites.isEmpty {
                DuelLobbySectionHeader(title: DuelLobbyText.receivedInvites,
                                       trailing: invites.count > 1 ? .caption(DuelLobbyText.count(items: invites.count)) : .none)
                DuelLobbyList(data: invites, id: \.id) { room in
                    MahjongInviteRow(store: store, room: room)
                }
            }
            DuelLobbySectionHeader(title: DuelLobbyText.practice)
            DuelLobbyCard {
                DuelLobbyLinkRow(title: MahjongText.practice, line: MahjongText.practiceLine,
                                 face: { DuelLobbySymbolFace(systemImage: "cpu") }, action: onPractice)
            }
        }
    }
}

/// ② 받은 초대 줄 — '민수님이 초대했어요' · '동풍전 · 💎5 · 2/4명 · 남은 4분 12초' · [거절][참가].
private struct MahjongInviteRow: View {
    let store: MahjongStore
    let room: MahjongRoom

    var body: some View {
        MahjongLobbyRoomRow(title: MahjongText.inviteFrom(room.host?.displayName ?? "?"), store: store, room: room,
                            face: mahjongLobbyFace(peer: room.host)) {
            HStack(spacing: 6) {
                DuelLobbyButton(title: MahjongText.decline, kind: .secondary) {
                    Task { await store.decline(roomID: room.id) }
                }
                DuelLobbyButton(title: MahjongText.join, kind: .primary, isEnabled: !store.isWorking) {
                    Task { await store.join(roomID: room.id) }
                }
            }
        }
    }
}

// MARK: - 오른쪽 칸(상대)

/// 대기창 오른쪽 칸(방 없음) — ⑤ 기다리는 방(공개 방 · 머리 '+ 방 만들기' = 방 만들기 시트) → ⑧ 마작 순위.
struct MahjongLobbyOthers: View {
    let store: MahjongStore
    let me: ChessPlayerFace
    let onCreate: () -> Void

    var body: some View {
        let rooms = Self.publicRooms(store)
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(
                title: DuelLobbyText.waitingRooms,
                trailing: .action(title: MahjongText.createTitle, isEnabled: !store.isWorking, action: onCreate),
                isFirst: true
            )
            DuelLobbyCard {
                if rooms.isEmpty {
                    // 지금 빈 글 — 받은 초대가 왼쪽 칸에 있으면 그 몫을 뺀 말.
                    DuelLobbyEmptyRow(text: store.visibleInvites.isEmpty ? MahjongText.noJoinables : MahjongText.noPublicRooms)
                } else {
                    ForEach(Array(rooms.enumerated()), id: \.element.id) { index, room in
                        if index > 0 { DuelLobbyRowDivider() }
                        MahjongLobbyRoomRow(title: MahjongText.roomOf(room.host?.displayName ?? "?"), store: store, room: room,
                                            face: mahjongLobbyFace(peer: room.host)) {
                            DuelLobbyButton(title: MahjongText.join, kind: .tint, isEnabled: !store.isWorking) {
                                Task { await store.join(roomID: room.id) }
                            }
                        }
                    }
                }
            }
            MahjongLobbyRanking(store: store, me: me)
        }
    }

    /// 공개 방 — 받은 초대(왼쪽 칸)와 내가 든 판을 뺀다(옛 '받은 초대 · 공개 방' 줄의 거르기 그대로).
    @MainActor
    static func publicRooms(_ store: MahjongStore) -> [MahjongRoom] {
        let mine = store.match?.match?.id.lowercased()
        let invited = Set(store.visibleInvites.map(\.id))
        return store.publicRooms.filter { !invited.contains($0.id) && $0.id.uuidString.lowercased() != mine }
    }
}

/// 방 줄 60(받은 초대 · 공개 방) — 공용 사람 줄과 같은 자리 · 같은 글 크기. 둘째 줄만 루비 그림이 가운데라(판 길이 · 💎 판돈 · 사람 ·
/// 남은 시간) 이 안에서 짓는다.
private struct MahjongLobbyRoomRow<Trailing: View>: View {
    let title: String
    let store: MahjongStore
    let room: MahjongRoom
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
                MahjongRoomLine(store: store, room: room)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.horizontal, DuelLobbyLayout.rowInset)
        .frame(height: DuelLobbyLayout.rowHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 방 줄 둘째 줄 — '동풍전 · 💎5 · 2/4명 · 남은 4분 12초'(판돈 없는 방은 루비 그림 없이 '판돈 없이'). 남은 초는 이 잎에서만 흐른다.
private struct MahjongRoomLine: View {
    let store: MahjongStore
    let room: MahjongRoom

    var body: some View {
        if let expires = MahjongClockMath.local(room.expiresAtMs, store: store) {
            MahjongTick(store: store, interval: 1) { now in
                line(seconds: Int(expires.timeIntervalSince(now)))
            }
        } else {
            line(seconds: nil)
        }
    }

    private func line(seconds: Int?) -> some View {
        let stake = room.stake ?? 0
        return HStack(spacing: 4) {
            Text("\(MahjongText.format(room.formatKind)) ·")
            if DuelGroupText.showsRuby(stake: stake) { RubyIcon(size: 12) }
            Text(MahjongText.roomLineTail(stake: stake, joined: room.joinedCount, seconds: seconds))
                .truncationMode(.tail)
        }
        .font(.system(size: 13, weight: .regular))
        .foregroundStyle(DuelLobbyTheme.label2)
        .monospacedDigit()
        .lineLimit(1)
    }
}

extension MahjongText {
    /// 방 줄 둘째 줄의 판 길이 뒤(루비 그림 뒤) — '5 · 2/4명 · 남은 4분 12초' · '판돈 없이 · 1/4명'(남은 시간을 모르면 뺀다).
    static func roomLineTail(stake: Int, joined: Int, seconds: Int?) -> String {
        [DuelGroupText.stakeAmount(stake), seats(joined), seconds.map(DuelLobbyText.remainingLong(seconds:))]
            .compactMap { $0 }
            .joined(separator: " · ")
    }
}

// MARK: - ⑧ 마작 순위

/// 마작 순위 칸 — 서버 순서 그대로(1~3위 라벤더 · 내 줄 옅은 틴트). 10판 전이라 순위에 없는 나는 맨 아래 한 줄('7판 · 3판 더 하면
/// 순위에 올라요'). 옛 [순위] 탭과 같은 값 — 탭이 없어져 늘 보인다(새로 읽기는 스토어 60초 폴링 그대로).
struct MahjongLobbyRanking: View {
    let store: MahjongStore
    let me: ChessPlayerFace
    var isFirst = false

    var body: some View {
        let myID = store.host?.session?.userID.lowercased()
        let rows = store.ranking?.rows ?? []
        let mine = store.ranking?.me
        let listed = myID != nil && rows.contains { $0.userId?.lowercased() == myID }
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: MahjongText.rankingTitle, trailing: .caption(MahjongText.rankHeader), isFirst: isFirst)
            DuelLobbyCard {
                if rows.isEmpty {
                    DuelLobbyEmptyRow(text: MahjongText.emptyRanking)
                }
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        DuelLobbyRankRow(rank: row.rank, name: row.displayName ?? "?",
                                         isMe: myID != nil && row.userId?.lowercased() == myID,
                                         line: DuelLobbyText.count(matches: row.games ?? 0), value: MahjongText.avgRank(row.avgRank)) {
                            mahjongLobbyFace(rank: row)
                        }
                    }
                    if let mine, !listed {
                        DuelLobbyRankRow(rank: mine.rank, name: me.name, isMe: true,
                                         line: MahjongText.myRankLine(games: mine.games ?? 0, untilRanked: mine.gamesUntilRanked),
                                         value: mine.gamesUntilRanked > 0 ? "—" : MahjongText.avgRank(mine.avgRank)) {
                            mahjongMyFace(me, userID: myID)
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: DuelLobbyLayout.cardRadius, style: .continuous))
            }
        }
    }
}

// MARK: - 부를 사람(내 방 오른쪽 칸 — 방장만)

/// 내 방 오른쪽 칸 — '부를 사람'(머리 오른쪽 'N명') + 사람 줄 + (같이 못 하는 사람이 있으면) 풀이 한 줄.
/// 서버 차례 그대로 · 못 하는 사람은 맨 뒤(스토어 `visibleOrder`).
struct MahjongRoomInvitees: View {
    let store: MahjongStore
    let room: MahjongRoomSummary

    var body: some View {
        let users = store.visibleUsers
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(title: DuelLobbyText.invitePeople,
                                   trailing: users.isEmpty ? .none : .caption(DuelLobbyText.count(people: users.count)),
                                   isFirst: true)
            DuelLobbyCard {
                if users.isEmpty {
                    DuelLobbyEmptyRow(text: MahjongText.emptyUsers)
                } else {
                    ForEach(Array(users.enumerated()), id: \.element.id) { index, user in
                        if index > 0 { DuelLobbyRowDivider() }
                        MahjongUserRow(store: store, user: user, membership: room.membership(of: user.id))
                    }
                }
            }
            // 〔GGL v2 · 인계 §6〕 같이 못 하는 사람이 하나라도 있으면 목록 아래 풀이 한 줄.
            if users.contains(where: { $0.gameBlocked == true }) {
                DuelLobbyNoteLine(text: DuelLobbyText.blockedLegend)
            }
        }
    }
}

/// 부를 사람 줄 60 — 얼굴(+ 근무 점) · 이름 · 상태 · [초대] 틴트. 이미 방에 든 사람은 단추 대신 딱지('참가' · '초대함').
/// 못 부르는 사람(대국 중 · 업데이트 · 집중 모드 · 같은 그룹)은 **같은 [초대] 꺼진 꼴** + 둘째 줄이 까닭(옛 자물쇠 단추 — 인계 §12 M6).
/// 〔GGL v2 · 인계 §6〕 같이 못 하는 사람 = 상태 자리 '이 게임 못 함' · 흐림 0.55 · 맨 뒤(스토어) · 단추 글 '초대' 그대로 꺼짐.
struct MahjongUserRow: View {
    let store: MahjongStore
    let user: MahjongLobbyUser
    /// 이미 방에 든 사람 — true = 들어옴('참가'), false = 부름('초대함'), nil = 아직(단추).
    let membership: Bool?

    private var locked: Bool { user.inMatch == true || user.capable == false || user.focusMode == true || blocked }
    /// 〔GGL〕 그룹이 막아 마작을 못 하는 사람.
    private var blocked: Bool { user.gameBlocked == true }
    /// 내 루비가 고른 판돈보다 모자라다(옛 줄과 같은 판정 — 단추를 끄고 줄을 흐린다).
    private var short: Bool {
        guard let balance = store.rubyBalance ?? store.host?.rubyBalance else { return false }
        return balance < store.selectedStake.rawValue
    }

    var body: some View {
        DuelLobbyRow(title: user.displayName ?? "?", line: Self.statusLine(user),
                     dimmed: membership == nil && (blocked || short),
                     face: { mahjongLobbyFace(user, showsWorking: true) }) {
            if let membership {
                DuelLobbyBadge(text: membership ? MahjongText.joinedTag : MahjongText.invited)
            } else {
                DuelLobbyButton(title: MahjongText.invite, kind: .tint, isEnabled: !locked && !short && !store.isWorking,
                                accessibilityLabel: locked ? MahjongText.lockedLabel : MahjongText.invite) {
                    Task { await store.invite(userID: user.id) }
                }
            }
        }
    }

    /// 상태 한 줄(같은 상태는 같은 글 — 인계 §9): 이 게임 못 함 > 대국 중 > 앱 업데이트가 필요해요 > 집중 모드 > 근무 중 / 근무 안 함.
    static func statusLine(_ user: MahjongLobbyUser) -> DuelLobbyRowLine {
        if user.gameBlocked == true { return .muted(DuelLobbyText.blockedStatus) }
        if user.inMatch == true { return .plain(MahjongText.inMatchChip) }
        if user.capable == false { return .plain(DuelLobbyText.updateRequired) }
        if user.focusMode == true { return .plain(DuelLobbyText.focused) }
        return user.isWorking == true ? .working(MahjongText.workingChip) : .plain(MahjongText.notWorkingChip)
    }
}
