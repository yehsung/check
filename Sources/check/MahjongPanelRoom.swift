import SwiftUI
import CheckCore

// MARK: - 아잉 마작 내 방 · 방 만들기 · 연습 시작 · 방 띠 (SPEC §5.8 · 카드 ③ · 0.4.7 인계 §5.4 · §12 · 시안 st-room)
//
// 방을 만들거나 들면 대기창이 '아잉 마작 · 내 방'이 된다. 왼쪽 칸 = 방 사람(자리 줄 넷 — 방장 '방장' · 들어옴 '참가' · 부른 사람
// '초대 중'(흐리게) · 빈 자리 점선 원) + 판돈 카드(판돈 · 판 길이 · 공개 + 나눔 줄) + 안내 한 줄 + [나가기][시작] + '기다리며 혼자 연습'.
// 오른쪽 칸 = 부를 사람(방장만 — 손님은 마작 순위). 옛 큐브 타원 탁자(`RummyTableStage`) 그림은 쓰지 않는다.
// **[시작]은 방장이고 4명일 때만**(카드 ③ — 스토어 `canStart` 하나), "4명이 모여야 시작해요" · "앱을 끈 사람은 시작할 때 빠져요"(D34).
// 방에서도 혼자 연습 — 연습 탁자 위에 방 띠(`store.roomBand`)가 서고, 넷째가 앉으면 띠가 "4명이 모였어요 [시작]"(방장)으로 바뀐다.

/// 내 방 화면 값 — 판 state 의 forming 방이 먼저, 없으면 로비 `me.room`(옛 방 카드와 같은 차례). 방에 안 들었으면 nil.
struct MahjongRoomSummary {
    struct Seat: Identifiable, Equatable {
        let id: String
        let state: DuelSeatState
        let peer: MahjongPeer?
        let isMe: Bool
    }

    /// 자리 넷 — 들어온 사람(서버 차례) → 부른 사람 → 빈 자리.
    let seats: [Seat]
    let stake: Int
    let format: MahjongFormat?
    let isPublic: Bool
    let joined: Int
    let expiresMs: Double?
    /// 내가 방장이다(부를 사람 칸 · [시작] 자리).
    let iAmHost: Bool
    /// 방에 든 사람(소문자 id → 들어옴?) — 부를 사람 줄 딱지('참가' · '초대함').
    let members: [String: Bool]

    func membership(of id: UUID) -> Bool? { members[id.uuidString.lowercased()] }

    @MainActor
    static func of(_ store: MahjongStore) -> MahjongRoomSummary? {
        let myID = store.host?.session?.userID.lowercased()
        var people: [(peer: MahjongPeer?, joined: Bool, host: Bool)] = []
        let stake: Int, format: MahjongFormat?, isPublic: Bool, expiresMs: Double?, iAmHost: Bool
        if let match = store.match?.match, match.matchStatus == .forming {
            for member in store.match?.members ?? [] {
                people.append((member.user, member.state == "joined", member.isHost == true))
            }
            stake = match.stake ?? 0
            format = match.formatKind
            isPublic = match.isPublic ?? false
            expiresMs = match.roomExpiresMs
            iAmHost = store.isHost
        } else if let room = store.lobbyRoom {
            let hostID = room.host?.id?.lowercased()
            for seat in room.seats ?? [] {
                let id = seat.user?.id?.lowercased()
                people.append((seat.user, seat.isJoined, id != nil && id == hostID))
            }
            stake = room.stake ?? 0
            format = room.formatKind
            isPublic = room.isPublic ?? false
            expiresMs = room.expiresAtMs
            iAmHost = myID != nil && hostID == myID
        } else {
            return nil
        }
        // 앉은 사람 먼저(앉은 순서), 초대 중은 뒤 — 옛 탁자 의자 차례 그대로.
        let ordered = people.filter(\.joined) + people.filter { !$0.joined }
        var seats = ordered.prefix(4).enumerated().map { index, person -> Seat in
            let id = person.peer?.id?.lowercased()
            return Seat(id: id ?? "seat-\(index)", state: person.host ? .host : (person.joined ? .joined : .invited),
                        peer: person.peer, isMe: id != nil && id == myID)
        }
        while seats.count < 4 { seats.append(Seat(id: "empty-\(seats.count)", state: .empty, peer: nil, isMe: false)) }
        var members: [String: Bool] = [:]
        for person in people { if let id = person.peer?.id?.lowercased() { members[id] = person.joined } }
        return MahjongRoomSummary(seats: seats, stake: stake, format: format, isPublic: isPublic,
                                  joined: people.filter(\.joined).count, expiresMs: expiresMs, iAmHost: iAmHost, members: members)
    }

    /// 판돈 카드 옆 작은 글 — '동풍전 · 초대한 사람만'(지금 글).
    var detail: String { "\(MahjongText.format(format)) · \(isPublic ? MahjongText.publicOn : MahjongText.publicOff)" }

    /// 자리 줄 둘째 줄(시안 st-room).
    static func line(_ state: DuelSeatState) -> String {
        switch state {
        case .host: MahjongText.seatHostLine
        case .joined: MahjongText.seatJoinedLine
        case .invited: MahjongText.seatInvitedLine
        case .empty: MahjongText.seatEmptyLine
        }
    }

    /// 자리 줄 오른쪽 딱지(지금 글 — '방장' · '참가' · '초대 중', 빈 자리는 없음).
    static func badge(_ state: DuelSeatState) -> String? {
        switch state {
        case .host: MahjongText.hostTag
        case .joined: MahjongText.joinedTag
        case .invited: MahjongText.invitedTag
        case .empty: nil
        }
    }

    /// 내 자리 사진 — 내 사진이 먼저, 없으면 서버가 실어 준 사진(판정 J1 — 큐브 빈 탁자 · 마작 결과 내 줄과 같은 꼴).
    static func myAvatarURL(me: ChessPlayerFace, server: MahjongPeer?) -> URL? {
        me.avatarURL ?? server?.avatarUrl.flatMap(URL.init(string:))
    }

    /// 방 사람 칸 머리 오른쪽 — '2/4명 · 남은 4분 12초'(남은 시간을 모르면 사람 수만).
    static func caption(joined: Int, seconds: Int?) -> String {
        [MahjongText.seats(joined), seconds.map(DuelLobbyText.remainingLong(seconds:))].compactMap { $0 }.joined(separator: " · ")
    }

    /// 안내 한 줄 — 넷이 모이면 방장 '4명이 모였어요' · 손님 '방장이 시작하기를 기다리고 있어요', 아니면 '4명이 모여야 시작해요'.
    /// 뒤에 늘 '앱을 끈 사람은 시작할 때 빠져요'(지금 글 둘을 한 줄로).
    static func status(joined: Int, isHost: Bool) -> (text: String, ready: Bool) {
        let head = joined == 4 ? (isHost ? MahjongNoticeText.fourGathered : MahjongText.waitingHost) : MahjongText.needFour
        return ("\(head) · \(MahjongText.unseenDrop)", joined == 4)
    }
}

/// 내 방 왼쪽 칸 — 방 사람 · 판돈 카드 · 안내 · [나가기][시작] · '기다리며 혼자 연습'(연습판이 있으면 '연습판 보기').
struct MahjongRoomPeople: View {
    let store: MahjongStore
    let room: MahjongRoomSummary
    let me: ChessPlayerFace
    let onPractice: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            DuelLobbyCard {
                ForEach(Array(room.seats.enumerated()), id: \.element.id) { index, seat in
                    if index > 0 { DuelLobbyRowDivider() }
                    DuelSeatRow(state: seat.state, name: seat.state == .empty ? MahjongText.emptySeat : (seat.peer?.displayName ?? "?"),
                                isMe: seat.isMe, line: MahjongRoomSummary.line(seat.state), badge: MahjongRoomSummary.badge(seat.state)) {
                        if seat.isMe {
                            mahjongMyFace(me, userID: seat.peer?.id, server: seat.peer)
                        } else {
                            mahjongLobbyFace(peer: seat.peer)
                        }
                    }
                }
            }
            DuelRoomStakeCard(stake: room.stake, detail: room.detail, split: MahjongText.split(stake: room.stake))
                .padding(.top, 12)
            MahjongRoomStatusLine(status: MahjongRoomSummary.status(joined: room.joined, isHost: room.iAmHost))
            HStack(spacing: 10) {
                DuelLobbyButton(title: MahjongText.leave, kind: .secondary, height: DuelLobbyLayout.largeButtonHeight,
                                fillsWidth: true, isEnabled: !store.isWorking) {
                    Task { await store.leaveRoom() }
                }
                if room.iAmHost {
                    DuelLobbyButton(title: MahjongText.start, kind: .primary, height: DuelLobbyLayout.largeButtonHeight,
                                    fillsWidth: true, isEnabled: store.canStart && !store.isWorking) {
                        Task { await store.start() }
                    }
                }
            }
            .padding(.top, 14)
            if store.practice != nil {
                // 방 띠의 [방 보기]로 나왔으면 하던 연습판으로 돌아가는 길(CC-02).
                DuelLobbyTextButton(title: MahjongText.practiceViewButton) { store.showPractice() }
                    .padding(.top, 6)
            } else {
                DuelLobbyTextButton(title: MahjongText.practiceWhileWaiting, action: onPractice)
                    .padding(.top, 6)
            }
        }
    }

    /// '방 사람' · '2/4명 · 남은 4분 12초' — 남은 초는 이 머리만 매초 다시 그린다.
    @ViewBuilder
    private var header: some View {
        if let expires = MahjongClockMath.local(room.expiresMs, store: store) {
            MahjongTick(store: store, interval: 1) { now in
                DuelLobbySectionHeader(title: DuelLobbyText.roomPeople,
                                       trailing: .caption(MahjongRoomSummary.caption(joined: room.joined,
                                                                                     seconds: Int(expires.timeIntervalSince(now)))),
                                       isFirst: true)
            }
        } else {
            DuelLobbySectionHeader(title: DuelLobbyText.roomPeople,
                                   trailing: .caption(MahjongRoomSummary.caption(joined: room.joined, seconds: nil)), isFirst: true)
        }
    }
}

/// 안내 한 줄 — 넷이 모이면 근무 초록(인계 §12 M3 — 뜻 색), 아니면 공용 풀이 줄.
private struct MahjongRoomStatusLine: View {
    let status: (text: String, ready: Bool)

    var body: some View {
        if status.ready {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 15, height: 15)
                Text(status.text)
                    .font(.system(size: 12, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(DuelLobbyTheme.working)
            .padding(.horizontal, 4)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            DuelLobbyNoteLine(text: status.text)
        }
    }
}

// MARK: - 방 만들기 시트

/// 방 만들기 — 판돈 시트와 같은 꼴(머리 아래 420 · 인계 §5.1). 안의 고르기 · 글은 지금 그대로: 판돈(서버가 0 을 줄 때만 '판돈 없이') ·
/// 판 길이 · 공개 · 나눔 + '판돈은 시작할 때 …' · [닫기][만들기].
struct MahjongCreateRoomSheet: View {
    let store: MahjongStore
    let onClose: () -> Void

    var body: some View {
        DuelLobbySheet(title: MahjongText.createTitle) {
            VStack(alignment: .leading, spacing: 8) {
                MahjongSheetLabel(text: MahjongText.stakeLabel)
                DuelStakePicker(
                    options: store.offeredStakes.map { DuelStakeOption(stake: $0.rawValue) },
                    selection: Binding(get: { store.selectedStake.rawValue },
                                       set: { if let value = $0, let stake = MahjongStake(rawValue: value) { store.selectedStake = stake } })
                )
                MahjongSheetLabel(text: MahjongText.formatLabel)
                DuelLobbyLevelPicker(choices: MahjongSheetChoices.formats,
                                     selection: Binding(get: { MahjongSheetChoices.formatIndex(store.selectedFormat) },
                                                        set: { store.selectedFormat = MahjongSheetChoices.format(at: $0) }),
                                     height: DuelLobbyLayout.largeButtonHeight)
                MahjongSheetLabel(text: MahjongText.publicLabel)
                DuelLobbyLevelPicker(choices: [DuelLobbyChoice(title: MahjongText.publicOff), DuelLobbyChoice(title: MahjongText.publicOn)],
                                     selection: Binding(get: { store.selectedPublic ? 1 : 0 }, set: { store.selectedPublic = $0 == 1 }),
                                     height: DuelLobbyLayout.largeButtonHeight)
                Text(MahjongText.split(stake: store.selectedStake.rawValue) + " · " + MahjongText.createHint)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DuelLobbyTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        } actions: {
            DuelLobbySheetActions(cancelTitle: MahjongText.close, confirmTitle: MahjongText.createButton,
                                  isConfirmEnabled: !store.isWorking, onCancel: onClose) {
                onClose()
                Task { await store.createRoom() }
            }
        }
    }
}

// MARK: - 연습 시작 시트

/// 혼자 연습 — 판돈 시트와 같은 420 시트(인계 §12 M7). 판 길이 · 생각 시간 · '내 자리는 무작위예요' · '연습판은 루비·기록이 없어요' ·
/// [닫기][연습 시작]. 여는 일은 창 루트가 한다 — 처음이면 '처음이에요' 4장 뒤에(§5.7).
struct MahjongPracticeStartSheet: View {
    let store: MahjongStore
    let onClose: () -> Void
    var onStart: (MahjongPracticeLaunch) -> Void = { _ in }
    @State private var format: MahjongFormat = .tonpuu

    var body: some View {
        DuelLobbySheet(title: MahjongText.practiceTitle) {
            VStack(alignment: .leading, spacing: 8) {
                MahjongSheetLabel(text: MahjongText.formatLabel)
                DuelLobbyLevelPicker(choices: MahjongSheetChoices.formats,
                                     selection: Binding(get: { MahjongSheetChoices.formatIndex(format) },
                                                        set: { format = MahjongSheetChoices.format(at: $0) }),
                                     height: DuelLobbyLayout.largeButtonHeight)
                MahjongSheetLabel(text: MahjongText.practiceTimeLabel)
                DuelLobbyLevelPicker(choices: [DuelLobbyChoice(title: MahjongText.practiceTimedOff),
                                               DuelLobbyChoice(title: MahjongText.practiceTimedOn)],
                                     selection: Binding(get: { store.practiceTimed ? 1 : 0 }, set: { store.practiceTimed = $0 == 1 }),
                                     height: DuelLobbyLayout.largeButtonHeight)
                VStack(alignment: .leading, spacing: 3) {
                    Text(MahjongText.practiceSeatNote)
                    Text(MahjongText.practiceNoRuby)
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DuelLobbyTheme.label2)
                .padding(.top, 4)
            }
        } actions: {
            DuelLobbySheetActions(cancelTitle: MahjongText.close, confirmTitle: MahjongText.practiceStart, onCancel: onClose) {
                onStart(MahjongPracticeLaunch(format: format, timed: store.practiceTimed))
            }
        }
    }
}

/// 시트 안 작은 머리(12/600 `label2`) — 고르기 칸 이름('판돈' · '판 길이' · '공개' · '생각 시간').
private struct MahjongSheetLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(DuelLobbyTheme.label2)
            .padding(.top, 2)
    }
}

/// 시트 고르기 칸 값(판 길이 — 동풍전 │ 반장전).
enum MahjongSheetChoices {
    static var formats: [DuelLobbyChoice] {
        [DuelLobbyChoice(title: MahjongText.format(.tonpuu)), DuelLobbyChoice(title: MahjongText.format(.hanchan))]
    }

    static func formatIndex(_ format: MahjongFormat) -> Int { format == .hanchan ? 1 : 0 }
    static func format(at index: Int) -> MahjongFormat { index == 1 ? .hanchan : .tonpuu }
}

// MARK: - 연습 탁자 위 방 띠

/// "방 3/4 · 남은 7:12 · [방 보기]" — 넷째가 앉으면 "4명이 모였어요 [시작]"(방장).
struct MahjongRoomBandView: View {
    let store: MahjongStore
    let band: MahjongRoomBand

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "person.3.fill").foregroundStyle(band.readyToStart ? CheckTheme.working : CheckTheme.accent)
            if band.readyToStart {
                Text(MahjongText.roomBandReady).font(.callout.weight(.bold)).foregroundStyle(CheckTheme.working)
            } else {
                MahjongTick(store: store, interval: 1) { now in
                    Text(MahjongText.roomBand(joined: band.joined, seconds: max(0, Int(band.expiresAt.timeIntervalSince(now)))))
                        .font(.callout.weight(.semibold).monospacedDigit())
                }
            }
            Spacer(minLength: 6)
            if band.readyToStart, store.isHost {
                MahjongCapsuleButton(title: MahjongText.start, tint: CheckTheme.working, height: 28,
                                     isEnabled: store.canStart && !store.isWorking) {
                    Task { await store.start() }
                }
                .frame(width: 90)
            }
            MahjongCapsuleButton(title: MahjongText.roomViewButton, filled: false, height: 28) { store.showRoom() }
                .frame(width: 90)
        }
        .padding(.horizontal, 14)
        .frame(height: 40)
        .background(Capsule().fill(CheckTheme.panelElevated))
        .overlay(Capsule().stroke(band.readyToStart ? CheckTheme.working : CheckTheme.accent.opacity(0.6),
                                  lineWidth: band.readyToStart ? 2 : 1))
    }
}
