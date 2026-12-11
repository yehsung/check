import SwiftUI
import CheckCore

// MARK: - 아잉 큐브 내 탁자 · 탁자 열기 · 규칙 · 나가기 확인 · 못 여는 때 (0.4.7 인계 §5.1 · §5.4 · §5.5 · §12 · 시안 st-room · cube-*)
//
// 탁자를 열거나 들면 대기창이 '아잉 큐브 · 내 탁자'(손님이면 '<방장>님의 탁자')가 된다. 왼쪽 칸 = 탁자 사람(자리 줄 — 방장 · 들어옴 ·
// 부른 사람(흐리게) · 빈 자리 점선 원) + 판돈 카드('판돈 💎5 × 2명 = 10' · 등수 분배) + 안내 한 줄 + [나가기][N명으로 시작].
// 오른쪽 칸 = 부를 사람(방장만 — 손님은 큐브 순위). 옛 타원 탁자 그림(의자 넷)은 쓰지 않는다(마작 · 윷 내 방과 같은 자리 줄).
// 받은 반응은 그 사람 줄의 딱지 왼쪽 말풍선(의자 자리 대신 — 줄 앵커 `rummyReactionAnchor`).

/// 탁자 사람 자리 하나.
struct RummyRoomSeatLine: Identifiable, Equatable {
    let id: String
    let state: DuelSeatState
    let seat: RummyRoomSeat?
    let isMe: Bool
}

enum RummyRoomSeats {
    /// 자리 줄 — 앉은 사람(자리 번호 차례 · 방장 먼저) → 부른 사람(서버 차례) → 빈 자리(최대 자리 수까지).
    static func lines(room: RummyRoom, myUserID: UUID?) -> [RummyRoomSeatLine] {
        let seats = room.seats ?? []
        let hostID = room.host?.id
        let joined = seats.filter { $0.state == .joined }
            .sorted { ($0.userId == hostID ? -1 : ($0.seatNo ?? 99)) < ($1.userId == hostID ? -1 : ($1.seatNo ?? 99)) }
        let invited = seats.filter { $0.state == .invited }
        var lines = (joined + invited).map { seat in
            RummyRoomSeatLine(id: seat.userId.uuidString, state: seat.userId == hostID ? .host : (seat.state == .joined ? .joined : .invited),
                              seat: seat, isMe: myUserID != nil && seat.userId == myUserID)
        }
        while lines.count < room.seatLimit {
            lines.append(RummyRoomSeatLine(id: "empty-\(lines.count)", state: .empty, seat: nil, isMe: false))
        }
        return lines
    }

    /// 자리 줄 둘째 줄(시안 st-room · cube-guest).
    static func line(_ state: DuelSeatState) -> String {
        switch state {
        case .host: RummyLobbyText.seatHostLine
        case .joined: RummyLobbyText.seatJoinedLine
        case .invited: RummyLobbyText.seatInvitedLine
        case .empty: RummyLobbyText.seatEmptyLine
        }
    }

    /// 자리 줄 오른쪽 딱지(지금 글 — '방장' · '참가' · '초대 중', 빈 자리는 없음).
    static func badge(_ state: DuelSeatState) -> String? {
        switch state {
        case .host: RummyText.hostTag
        case .joined: RummyText.joinedTag
        case .invited: RummyText.invitedTag
        case .empty: nil
        }
    }

    /// 대기창 머리 — 탁자 없음 '아잉 큐브' · 방장 '아잉 큐브 · 내 탁자' · 손님 '아잉 큐브 · 구름빵님의 탁자'.
    static func title(room: RummyRoom?, amHost: Bool) -> String {
        guard let room else { return RummyText.title }
        let tail = amHost ? RummyLobbyText.myTable : RummyLobbyText.hostTable(of: room.host?.displayName ?? "?")
        return "\(RummyText.title) · \(tail)"
    }
}

/// 내 탁자 왼쪽 칸 — 탁자 사람 · 판돈 카드 · 안내 한 줄 · [나가기][N명으로 시작](손님은 [나가기] 하나).
struct RummyRoomPeople: View {
    let store: RummyStore
    let scene: RummyScene
    let room: RummyRoom
    let me: ChessPlayerFace
    let onLeave: () -> Void

    var body: some View {
        let lines = RummyRoomSeats.lines(room: room, myUserID: scene.myUserID)
        let joined = room.joinedCount
        VStack(alignment: .leading, spacing: 0) {
            RummyRoomHeader(store: store, scene: scene, room: room)
            DuelLobbyCard {
                ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                    if index > 0 { DuelLobbyRowDivider() }
                    DuelSeatRow(state: line.state,
                                name: line.state == .empty ? RummyLobbyText.emptySeat : (line.seat?.displayName ?? "?"),
                                isMe: line.isMe, line: RummyRoomSeats.line(line.state), badge: RummyRoomSeats.badge(line.state)) {
                        if line.isMe {
                            rummyMyFace(me, userID: scene.myUserID, server: line.seat)
                        } else if let seat = line.seat {
                            rummyLobbyFace(seat: seat)
                        }
                    }
                    // 받은 반응 — 그 사람 줄의 딱지 왼쪽에 말풍선(인계 §12 #6 · 앉은 사람만 자리 번호가 있다).
                    .overlay(alignment: .trailing) {
                        Color.clear
                            .frame(width: 1, height: 40)
                            .padding(.trailing, 86)
                            .rummyReactionAnchor(seatNo: line.state == .invited ? nil : line.seat?.seatNo, edge: .leading)
                    }
                }
            }
            RummyRoomStakeCard(stake: room.stake ?? 0, joined: joined, isPublic: room.isPublic == true)
                .padding(.top, 12)
            DuelLobbyNoteLine(text: scene.amHost ? RummyText.startHintHost : RummyText.startHintGuest)
            HStack(spacing: 10) {
                DuelLobbyButton(title: RummyText.leave, kind: .secondary, height: DuelLobbyLayout.largeButtonHeight,
                                fillsWidth: true, isEnabled: !scene.isWorking, action: onLeave)
                if scene.amHost {
                    DuelLobbyButton(title: RummyLobbyText.startWith(joined), kind: .primary, height: DuelLobbyLayout.largeButtonHeight,
                                    fillsWidth: true, isEnabled: joined >= 2 && !scene.isWorking) { store.startGame() }
                }
            }
            .padding(.top, 14)
        }
    }
}

/// '탁자 사람' · '2/4명 · 8분 42초 뒤 닫혀요' — 남은 초는 이 머리만 매초 다시 그린다. 60초 아래면 빨강(지금 문턱 그대로).
private struct RummyRoomHeader: View {
    let store: RummyStore
    let scene: RummyScene
    let room: RummyRoom

    var body: some View {
        if let fixedNow = scene.fixedNow {
            header(at: fixedNow)
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { context in header(at: context.date) }
        }
    }

    private func header(at date: Date) -> some View {
        let seconds = scene.roomRemaining(store)(date).map { max(0, Int($0.rounded(.up))) }
        let urgent = (seconds ?? Int.max) <= 60
        return HStack(alignment: .center, spacing: 8) {
            Text(RummyLobbyText.tablePeople)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DuelLobbyTheme.label2)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Text(RummyLobbyText.roomCaption(joined: room.joinedCount, max: room.seatLimit, seconds: seconds))
                .font(.system(size: 12, weight: urgent ? .semibold : .medium))
                .foregroundStyle(urgent ? DuelLobbyTheme.danger : DuelLobbyTheme.label3Text)
                .monospacedDigit()
                .lineLimit(1)
        }
        .padding(.horizontal, 4)
        .frame(height: 20)
        .padding(.bottom, DuelLobbyLayout.sectionBottom)
    }
}

/// 판돈 카드(내 탁자) — '판돈 💎5 × 2명 = 10 · 초대한 사람만' + 오른쪽 등수 분배('1등 10' · '1등 10 · 2등 5' — 지금 글).
struct RummyRoomStakeCard: View {
    let stake: Int
    let joined: Int
    let isPublic: Bool

    var body: some View {
        HStack(spacing: 6) {
            if stake > 0 {
                Text(DuelLobbyText.stakeWord).font(.system(size: 15, weight: .semibold))
                RubyIcon(size: 14)
            }
            Text(RummyLobbyText.pot(stake: stake, players: max(joined, 1)))
                .font(.system(size: 15, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .layoutPriority(1)
            Text("· \(isPublic ? RummyText.publicOn : RummyText.publicOff)")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DuelLobbyTheme.label2)
                .lineLimit(1)
            Spacer(minLength: 6)
            let split = RummyText.split(seatCount: max(joined, 2), stake: stake)
            if !split.isEmpty {
                Text(split)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DuelLobbyTheme.label2)
                    .monospacedDigit()
                    .lineLimit(1)
                    .layoutPriority(1)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .frame(maxWidth: .infinity)
        .background(DuelLobbyCardBackground(radius: 22))
    }
}

/// 내 탁자 오른쪽 칸(방장) — 부를 사람.
struct RummyRoomInvitees: View {
    let scene: RummyScene
    let calling: [UUID]
    let onInvite: (UUID) -> Void
    var startsExpanded = false

    var body: some View {
        RummyInviteesSection(scene: scene, calling: calling, onInvite: onInvite, startsExpanded: startsExpanded, isFirst: true)
    }
}

// MARK: - 탁자 열기 시트

/// 탁자 열기 — 판돈 시트와 같은 꼴(머리 아래 420 · 인계 §5.1). 안의 고르기 · 글은 지금 그대로: 판돈(서버 목록 그대로 — 0 이면 맨 앞
/// '판돈 없이') + '판돈 5 · 끝나면 등수대로 · 한 차례 60초' · 공개(초대한 사람만 │ 누구나 참가) · '판돈은 시작할 때 …' · [닫기][탁자 열기].
struct RummyOpenTableSheet: View {
    let store: RummyStore
    let scene: RummyScene
    var scrolls = true
    let onClose: () -> Void

    var body: some View {
        DuelLobbySheet(title: RummyLobbyText.openTable, scrolls: scrolls) {
            VStack(alignment: .leading, spacing: 8) {
                RummySheetLabel(text: RummyText.stakeLabel)
                DuelStakePicker(
                    options: DuelStakeInts.offered(serverStakes: scene.lobby?.stakes).map { DuelStakeOption(stake: $0) },
                    selection: Binding(get: { store.selectedStake }, set: { if let value = $0 { store.selectedStake = value } })
                )
                Text(RummyLobbyText.stakeCaption(store.selectedStake))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DuelLobbyTheme.label)
                    .monospacedDigit()
                RummySheetLabel(text: RummyText.publicLabel)
                DuelLobbyLevelPicker(choices: [DuelLobbyChoice(title: RummyText.publicOff), DuelLobbyChoice(title: RummyText.publicOn)],
                                     selection: Binding(get: { store.createPublic ? 1 : 0 }, set: { store.createPublic = $0 == 1 }),
                                     height: DuelLobbyLayout.largeButtonHeight)
                Text(RummyText.createHint)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DuelLobbyTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        } actions: {
            DuelLobbySheetActions(cancelTitle: RummyText.close, confirmTitle: RummyLobbyText.openTable,
                                  isConfirmEnabled: scene.canOpenTable, onCancel: onClose) {
                onClose()
                store.createRoom()
            }
        }
    }
}

/// 시트 안 작은 머리(12/600 `label2`) — 고르기 칸 이름('판돈' · '공개 방').
private struct RummySheetLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(DuelLobbyTheme.label2)
            .padding(.top, 2)
    }
}

// MARK: - 규칙 시트

/// 규칙 — 머리 책 단추 → 시트(784 폭 · 두 칸 격자에 예시 타일). 맨 위에 로비에서 뺀 머리 부제. 판 화면 [규칙]은 980 덮개 그대로.
struct RummyRulesSheet: View {
    static let width: CGFloat = 784
    var scrolls = true
    let onClose: () -> Void

    var body: some View {
        DuelRulesSheet(title: RummyText.rulesTitle, maxBodyHeight: 400, width: Self.width, scrolls: scrolls) {
            VStack(alignment: .leading, spacing: 10) {
                DuelRulesParagraph(text: RummyText.subtitle)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10, alignment: .top),
                                    GridItem(.flexible(), spacing: 10, alignment: .top)],
                          alignment: .leading, spacing: 10) {
                    ForEach(RummyText.rules, id: \.title) { rule in
                        RummyRuleCard(title: rule.title, detail: rule.detail, example: rule.example)
                    }
                }
            }
        } onClose: {
            onClose()
        }
    }
}

/// 규칙 한 칸 — 제목(강조) · 글 · 예시 타일(그림은 우리 것).
private struct RummyRuleCard: View {
    let title: String
    let detail: String
    let example: [String]

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DuelLobbyTheme.accent)
                Text(detail)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DuelLobbyTheme.label2)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !example.isEmpty {
                HStack(spacing: 2) {
                    ForEach(Array(example.enumerated()), id: \.offset) { _, text in
                        if let face = RummyFace(text: text) {
                            RummyTileView(face: face, size: .table)
                        }
                    }
                }
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(DuelLobbyTheme.fill2))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
        .background(DuelLobbyCardBackground(radius: 14, fill: DuelLobbyTheme.surface))
    }
}

// MARK: - 나가기 · 창 닫기 확인 시트

/// [나가기] 확인 — 옛 가운데 덮개(400)를 머리 아래 시트(420)로(인계 §12 #4). 글은 지금 그대로(방장 '방을 닫을까요?' · 손님
/// '방에서 나갈까요?' · [계속하기][나가기]).
struct RummyLeaveSheet: View {
    let amHost: Bool
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        DuelLobbySheet(title: amHost ? RummyText.closeRoomTitle : RummyText.leaveRoomTitle) {
            RummySheetDetail(text: amHost ? RummyText.closeRoomDetail : RummyText.leaveRoomDetail)
        } actions: {
            DuelLobbySheetActions(cancelTitle: RummyText.keepPlaying, confirmTitle: RummyText.leave, confirmKind: .danger,
                                  onCancel: onCancel, onConfirm: onConfirm)
        }
    }
}

/// 창 닫기 확인(방장이 탁자에서 빨간 점 · ⌘W) — 같은 시트 꼴(인계 §12 #5). 글은 지금 그대로.
struct RummyExitSheet: View {
    let decision: RummyCloseDecision
    let onConfirm: () -> Void
    let onCancel: () -> Void

    private var copy: (title: String, detail: String, button: String) {
        decision == .confirmCloseRoom
            ? (RummyExitText.closeRoomTitle, RummyExitText.closeRoomDetail, RummyExitText.closeRoomButton)
            : (RummyExitText.closeForfeitTitle, RummyExitText.closeForfeitDetail, RummyExitText.closeForfeitButton)
    }

    var body: some View {
        DuelLobbySheet(title: copy.title) {
            RummySheetDetail(text: copy.detail)
        } actions: {
            DuelLobbySheetActions(cancelTitle: RummyExitText.keep, confirmTitle: copy.button, confirmKind: .danger,
                                  onCancel: onCancel, onConfirm: onConfirm)
        }
    }
}

/// 확인 시트 본문 한 줄(13/500 `label2` — 제목 바로 아래 4).
private struct RummySheetDetail: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(DuelLobbyTheme.label2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, -8)
    }
}

// MARK: - 반응 단추(내 탁자 머리)

/// 머리 오른쪽 책 단추 왼쪽의 원 단추(웃는 얼굴) — 누르면 이모티콘 여섯(인계 §12 #6 · 탁자(forming)에서만).
struct RummyReactionCircleButton: View {
    let store: RummyStore

    @State private var picking = false

    var body: some View {
        DuelLobbyCircleButton(systemImage: "face.smiling", accessibilityLabel: RummyText.reaction) { picking.toggle() }
            .popover(isPresented: $picking, arrowEdge: .bottom) {
                RummyReactionPicker { sticker in
                    store.sendReaction(sticker)
                    picking = false
                }
            }
    }
}

// MARK: - 못 여는 때

/// 서버가 아직 없거나 앱이 낡았다 — 대기창과 같은 창 · 같은 머리(게임 이름 · 책 단추), 몸통 가운데 그림 + 한 줄(지금 글 · 인계 §12 #9).
/// 공용 틀(`DuelLobbyFrame`)은 두 칸 몸통뿐이라 머리 · 시트 자리를 같은 토큰으로 이 안에서 잇는다(마작과 같은 꼴).
struct RummyUnavailableLobby: View {
    let scene: RummyScene
    let isLive: Bool
    let sheet: AnyView?
    let onRules: () -> Void
    let onDismissSheet: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            DuelLobbyTheme.background
            VStack(spacing: 0) {
                DuelLobbyHeader(title: RummyText.title, onRules: onRules, drawsWindowDots: !isLive, isLiveWindow: isLive)
                VStack(spacing: 14) {
                    RummyTileView(face: .joker, size: .table)
                        .scaleEffect(1.4)
                        .frame(width: 48, height: 64)
                    Text(Self.text(scene))
                        .font(.system(size: 17, weight: .semibold))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, DuelLobbyLayout.headerHeight)
                .blur(radius: sheet == nil ? 0 : 4)
            }
            if let sheet {
                VStack(spacing: 0) {
                    Color.clear.frame(height: DuelLobbyLayout.headerHeight)
                    DuelLobbyTheme.dim.contentShape(Rectangle()).onTapGesture(perform: onDismissSheet)
                }
                sheet.padding(.top, DuelLobbyLayout.headerHeight)
            }
        }
        .frame(width: DuelLobbyLayout.contentSize.width, height: DuelLobbyLayout.contentSize.height, alignment: .top)
        .foregroundStyle(DuelLobbyTheme.label)
        .environment(\.colorScheme, .dark)
    }

    /// 한 줄(지금 글) — 업데이트가 필요하면 스토어 안내(없으면 '앱을 업데이트해 주세요'), 서버가 없으면 '아잉 큐브를 아직 열 수 없어요'.
    static func text(_ scene: RummyScene) -> String {
        switch scene.availability {
        case .updateRequired: scene.notice ?? RummyText.updateRequired
        case .serverMissing, .available: RummyText.serverMissing
        }
    }
}
