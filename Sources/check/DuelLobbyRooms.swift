// 맥 1:1 대기창(0.4.7) — ⑤ 기다리는 방 칸(인계 §3 · §4 '방 줄 60').
//
// 서버가 방 문을 열었을 때만 선다(지금 `DuelRoomsLobbyColumn` 조건 그대로 — `store.doorOpen == true`). 열려 있으면 비어도
// 머리 + '+ 방 만들기' + 지금 빈 글. 방 만들기는 판돈 시트와 같은 꼴의 시트(`DuelCreateRoomSheet`)다 — 창 루트(게임 패널)가 띄운다.
// [방 | 상대 고르기] 탭은 없앴다: 방 칸과 상대 칸이 오른쪽 칸에 차례로 선다.
import CheckCore
import SwiftUI

/// ⑤ 기다리는 방 칸. 문이 닫혀 있거나 스토어가 없으면 아무것도 그리지 않는다(문을 모르면 한 번 묻는다).
struct DuelRoomsSection: View {
    let game: DuelRoomGame
    var store: DuelRoomStore? = DuelRoomsHub.store
    /// '+ 방 만들기' — 창 루트가 방 만들기 시트를 띄운다.
    let onCreate: () -> Void
    /// 렌더 시험은 부르지 않는다(시험 스토어에 값을 심는다).
    var loadsRooms = true
    var isFirst = false

    var body: some View {
        Group {
            if let store, store.doorOpen == true {
                DuelRoomsSectionBody(store: store, game: game, onCreate: onCreate, isFirst: isFirst)
                    .task(id: loadsRooms) {
                        guard loadsRooms else { return }
                        while !Task.isCancelled {
                            await store.refresh(game)
                            do { try await Task.sleep(for: .seconds(15)) } catch { return }
                        }
                    }
            } else {
                Color.clear.frame(height: 0)
                    .task(id: loadsRooms) {
                        // 문을 아직 모르면 한 번 물어본다(열려 있으면 칸이 선다).
                        guard loadsRooms, let store, store.doorOpen == nil else { return }
                        await store.refresh(game)
                    }
            }
        }
    }

    /// 방 칸의 안내(열기 · 참가 · 닫기의 실패) — 창 아래 알림으로 띄운다. 문이 닫혀 있으면 nil.
    @MainActor
    static func notice(_ store: DuelRoomStore? = DuelRoomsHub.store) -> DuelLobbyNotice? {
        guard let store, store.doorOpen == true, let text = store.notice else { return nil }
        let blocked = text.contains(GameBlockText.blockedFallback) || text.hasSuffix("사람끼리는 할 수 없는 게임이에요")
        return DuelLobbyNotice(text: text, kind: blocked ? .warning : .info)
    }

    /// 방 문이 열려 있나(칸을 세울지 — 게임 패널이 칸 순서를 정할 때 묻는다).
    @MainActor
    static func isAvailable(_ store: DuelRoomStore? = DuelRoomsHub.store) -> Bool { store?.doorOpen == true }
}

/// 방 칸 본문(머리 + 카드).
struct DuelRoomsSectionBody: View {
    let store: DuelRoomStore
    let game: DuelRoomGame
    let onCreate: () -> Void
    var isFirst = false

    private var rubyBalance: Int? { store.rubyBalance }

    var body: some View {
        let mine = store.myOpenRoom(for: game)
        let other = mine == nil ? store.myOpenRoom(otherThan: game) : nil
        let rooms = store.rooms(for: game)
        VStack(alignment: .leading, spacing: 0) {
            DuelLobbySectionHeader(
                title: DuelRoomText.roomsTitle,
                trailing: (mine == nil && other == nil)
                    ? .action(title: DuelRoomText.create, isEnabled: !store.isBusy, action: onCreate)
                    : .none,
                isFirst: isFirst
            )
            DuelLobbyCard {
                if let mine {
                    DuelLobbyRow(
                        title: DuelRoomText.myRoomTitle,
                        line: .ruby(stake: mine.stake, text: "\(DuelRoomText.stakeLine(mine.stake)) · \(DuelRoomText.waiting(seconds: store.waitedSeconds(mine)))"),
                        face: { DuelLobbySymbolFace(systemImage: "door.left.hand.open") }
                    ) {
                        DuelLobbyButton(title: DuelRoomText.closeRoom, kind: .secondary, isEnabled: !store.isBusy) {
                            Task { await store.closeMyRoom() }
                        }
                    }
                } else if let other, let otherGame = other.game {
                    DuelLobbyRow(
                        title: DuelRoomText.otherGameRoom(otherGame),
                        titleWeight: .medium,
                        line: .ruby(stake: other.stake, text: DuelRoomText.stakeLine(other.stake)),
                        face: { DuelLobbySymbolFace(systemImage: "door.left.hand.open") }
                    ) {
                        DuelLobbyButton(title: DuelRoomText.closeRoom, kind: .secondary, isEnabled: !store.isBusy) {
                            Task { await store.closeMyRoom() }
                        }
                    }
                }
                if rooms.isEmpty {
                    if mine != nil || other != nil { DuelLobbyRowDivider() }
                    DuelLobbyEmptyRow(text: store.loadedGames.contains(game) ? DuelRoomText.emptyRooms : DuelRoomText.loading,
                                      isLoading: !store.loadedGames.contains(game))
                } else {
                    ForEach(Array(rooms.enumerated()), id: \.element.id) { index, room in
                        if index > 0 || mine != nil || other != nil { DuelLobbyRowDivider() }
                        DuelRoomSectionRow(
                            room: room,
                            waited: store.waitedSeconds(room),
                            affordable: (rubyBalance ?? Int.max) >= room.stake,
                            isEnabled: !store.isBusy && mine == nil
                        ) {
                            Task { await store.join(room) }
                        }
                    }
                }
            }
            if mine != nil {
                DuelLobbyNoteLine(text: DuelRoomText.myRoomHint)
            }
        }
    }
}

/// 방 줄 60 — 얼굴 · 방장 이름 · '판돈 없이 · 2분째 기다림' · [참가] 틴트(루비가 모자라면 '루비 부족' 꺼짐).
struct DuelRoomSectionRow: View {
    let room: DuelRoom
    let waited: Int
    let affordable: Bool
    let isEnabled: Bool
    let onJoin: () -> Void

    var body: some View {
        let name = room.host?.displayName ?? "사용자"
        DuelLobbyRow(
            title: name,
            line: .ruby(stake: room.stake, text: "\(room.stake > 0 ? String(room.stake) : DuelGroupText.stakeFree) · \(DuelRoomText.waiting(seconds: waited))"),
            face: {
                DuelLobbyFace(name: name, userID: room.host?.userID,
                              avatarURL: room.host?.avatarURL.flatMap(URL.init(string:)),
                              characterHint: room.host?.character)
            }
        ) {
            DuelLobbyButton(title: affordable ? DuelRoomText.join : DuelRoomText.notEnough, kind: .tint,
                            isEnabled: affordable && isEnabled,
                            accessibilityLabel: "\(name)님 방에 \(DuelRoomText.join)", action: onJoin)
        }
    }
}

/// 방 만들기 시트 — 판돈 시트와 같은 꼴(안의 고르기 · 글은 지금 그대로: '방 만들기' · 도움말 · 판돈 칩 · [만들기]).
struct DuelCreateRoomSheet: View {
    let store: DuelRoomStore
    let game: DuelRoomGame
    var scrolls = true
    let onClose: () -> Void
    @State private var selection: Int?

    var body: some View {
        let balance = store.rubyBalance
        let options = store.stakes.map { DuelStakeOption(stake: $0, isAffordable: $0 <= 0 || (balance ?? Int.max) >= $0) }
        DuelStakeSheet(
            title: DuelRoomText.createTitle,
            subtitle: DuelRoomText.createHint,
            options: options,
            selection: Binding(get: { selection ?? store.selectedStake }, set: { selection = $0; if let s = $0 { store.selectedStake = s } }),
            summary: { DuelRoomText.stakeLine($0) },
            confirmTitle: { _ in DuelRoomText.createButton },
            isConfirmEnabled: !store.isBusy,
            scrolls: scrolls,
            onCancel: onClose,
            onConfirm: { stake in
                Task {
                    await store.open(game, stake: stake)
                    onClose()
                }
            }
        )
    }
}
