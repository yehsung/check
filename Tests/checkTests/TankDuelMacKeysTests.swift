import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 아잉 탱크 1:1 맥 — 키 규칙 · 키 뗌 안전망 · 받은 신청 띠(12-18 · #d_n2D4WxXkAbNo). 맥 앱은 어두운 모습 하나다.
// 12-12 대표 제보 '쏜 뒤 위아래가 안 되고 저절로 위로 간다'의 후보 하나가 '키 뗌 놓침'이다. 1:1 창은 세 출구에서 눌림을 놓는다:
// ① 뗌은 판이 아니어도(결과 · 준비) 받는다 ② ⌘ · ⌃ · ⌥ 가 눌리는 순간 이동을 놓는다(그 사이 뗌이 사라져도 혼자 안 간다)
// ③ 창이 키를 잃거나 · 접히거나 · 닫히면 다 놓는다(창 위임 — 여기선 스토어 출구를 잰다).

@MainActor
@Suite("탱크 1:1 맥 — 키 규칙 · 안전망 · 신청 띠", .serialized)
struct TankDuelMacKeysTests {
    private typealias Rule = TankDuelKeyRule

    /// 없으면: 누름 · 뗌 · 반복 · 스페이스 · esc · ⌘ 조합 중 하나가 엉뚱한 명령이 되거나 남의 창 키를 삼켜도 초록이다.
    @Test
    func keyRuleMapsEachStroke() {
        // W A S D · 방향키 — 한글 입력기에서도 같은 물리 keyCode.
        #expect(Rule.moveBit(forKeyCode: 13) == TankInput.up && Rule.moveBit(forKeyCode: 126) == TankInput.up)
        #expect(Rule.moveBit(forKeyCode: 1) == TankInput.down && Rule.moveBit(forKeyCode: 125) == TankInput.down)
        #expect(Rule.moveBit(forKeyCode: 0) == TankInput.left && Rule.moveBit(forKeyCode: 123) == TankInput.left)
        #expect(Rule.moveBit(forKeyCode: 2) == TankInput.right && Rule.moveBit(forKeyCode: 124) == TankInput.right)
        #expect(Rule.moveBit(forKeyCode: 12) == nil, "Q 는 이동이 아니다")

        let down = Rule.handle(keyCode: 13, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: true)
        #expect(down.consumed && down.command == .move(bit: TankInput.up, down: true))
        let repeatDown = Rule.handle(keyCode: 13, isUp: false, isRepeat: true, hasModifier: false, belongs: true, live: true)
        #expect(repeatDown.consumed && repeatDown.command == nil, "자동 반복은 삼키기만(이미 눌림)")
        let up = Rule.handle(keyCode: 13, isUp: true, isRepeat: false, hasModifier: false, belongs: true, live: true)
        #expect(up.consumed && up.command == .move(bit: TankInput.up, down: false))
        // ⌘ 를 단 뗌도 놓는다(←를 잡은 채 ⌘ 를 누르면 그 keyUp 이 수식키를 달고 온다).
        let upWithCommand = Rule.handle(keyCode: 123, isUp: true, isRepeat: false, hasModifier: true, belongs: true, live: true)
        #expect(upWithCommand.command == .move(bit: TankInput.left, down: false))
        // ⌘W 같은 단축키는 흘린다.
        let shortcut = Rule.handle(keyCode: 13, isUp: false, isRepeat: false, hasModifier: true, belongs: true, live: true)
        #expect(!shortcut.consumed && shortcut.command == nil, "⌘ 단축키를 삼켰다")
        let space = Rule.handle(keyCode: MiniGameSpaceKey.spaceKeyCode, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: true)
        #expect(space.consumed && space.command == .mine)
        let esc = Rule.handle(keyCode: MiniGameSpaceKey.escapeKeyCode, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: true)
        #expect(esc.consumed && esc.command == .swallow, "1:1 에는 정지가 없다 — esc 는 삼키기만")
        // 남의 창 · 판 아님은 흘린다.
        #expect(Rule.handle(keyCode: 13, isUp: false, isRepeat: false, hasModifier: false, belongs: false, live: true) == (false, nil))
        #expect(Rule.handle(keyCode: 13, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: false) == (false, nil))
        #expect(Rule.handle(keyCode: 12, isUp: false, isRepeat: false, hasModifier: false, belongs: true, live: true) == (false, nil))
    }

    /// 없으면: 판이 끝나는 찰나(결과 · 키 안 받는 단계)에 뗀 키를 흘려 다음 판까지 눌림이 남거나, ⌘ 누름이 이동을 안 놓거나,
    /// 창 출구(키 잃음 · 숨김 · 닫힘)가 눌림을 남겨도 초록이다. 기준선: 같은 스토어에 누름이 실제로 들어간다.
    @Test
    func heldMovesAreReleasedOnEveryExit() async throws {
        // 전역 `TankDuelSlot` 은 건드리지 않는다 — 렌더 시험(다른 스위트 · 함께 돈다)이 그 값으로 대기창을 연다.
        let clock = TDDClock()
        let server = TDDServer(clock: clock)
        let (store, _, _) = tddStore(server: server, clock: clock, hub: nil, userID: tddUserA, label: "keys-a")
        defer { store.reset() }

        // 기준선: 판이 없으면 키를 아예 안 본다(로비 · 남의 화면).
        #expect(TankDuelKeys.receive(.key(keyCode: 13, isUp: false, isRepeat: false, hasModifier: false, windowNumber: 0),
                                     eventWindow: nil, gameWindow: nil, duel: store) == false)

        func hold(_ bit: Int) {
            store.latch.key(bit, down: true)   // 판 중 누름과 같은 자리(setMove 는 키 받는 단계에서만 연다)
        }

        hold(TankInput.up)
        hold(TankInput.left)
        #expect(store.latch.move.bits == TankInput.up | TankInput.left, "기준선: 누름이 안 들어갔다")
        TankDuelKeys.receive(.modifiers(releasesHeld: true), eventWindow: nil, gameWindow: nil, duel: store)
        #expect(store.latch.move.bits == 0, "⌘ 누름이 이동을 안 놓았다")

        hold(TankInput.down)
        TankDuelKeys.receive(.modifiers(releasesHeld: false), eventWindow: nil, gameWindow: nil, duel: store)
        #expect(store.latch.move.bits == TankInput.down, "⇧ · fn 은 놓지 않는다")

        store.releaseKeys()   // 창이 키를 잃음 · 접힘(창 위임이 부른다)
        #expect(store.latch.move.bits == 0, "키 잃음 · 접힘이 눌림을 남겼다")

        hold(TankInput.right)
        store.windowDidClose()
        #expect(store.latch.move.bits == 0, "창 닫힘이 눌림을 남겼다")

        // 안전망(폰 막대가 프레임마다 부르는 길 — 맥은 키 사건이 같은 일을 한다): 실제로 눌린 비트만 남긴다.
        hold(TankInput.up)
        hold(TankInput.right)
        store.syncMoves(physicallyDown: TankInput.right)
        #expect(store.latch.move.bits == TankInput.right, "실제로 뗀 위쪽이 남았다")
        store.releaseKeys()
    }

    /// 없으면: 팝오버의 받은 신청 띠가 높이 예산(92pt)을 넘어 팝오버를 밀거나, 막힌 띠가 크기를 바꿔도 초록이다. PNG 는 사람이 본다.
    /// 맥 앱은 어두운 모습 하나다(창은 darkAqua · `CheckTheme` 은 고정 어두운 색) — 축구 띠 렌더와 같이 어두운 장만 찍는다.
    @Test
    func inviteBannerFitsThePopoverBudget() throws {
        let row = TankDuelInviteRow(matchId: "dddddddd-0000-4000-8000-0000000000e7",
                                    from: TankDuelPeerRow(id: tddUserB, displayName: "구름빵", platform: "ios"),
                                    stake: 0, expiresAtMs: nil)
        var sizes: [CGSize] = []
        for dark in [true] {
            let view = TankDuelInviteBanner(room: row, onJoin: {}, onDecline: {}, onOpen: {})
                .frame(width: CheckMenuView.contentColumnWidth)
                .padding(8)
                .background(dark ? Color(red: 0.11, green: 0.12, blue: 0.15) : Color(red: 0.96, green: 0.96, blue: 0.98))
                .environment(\.colorScheme, dark ? .dark : .light)
            let rep = try #require(CheckRenderSettle.bitmap(view, scale: 2), "띠를 못 그렸다")
            let dir = ProcessInfo.processInfo.environment["CHECK_TANK_DUEL_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
                ?? MiniGameSnapshots.directory("tank-mac-duel")
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: dir.appendingPathComponent("05-invite-banner-\(dark ? "dark" : "light").png"))
            }
            let height = Double(rep.pixelsHigh) / 2 - 16
            #expect(height <= Double(CheckMenuView.gomokuInviteBannerHeight) + 1, "띠가 \(height)pt — 팝오버 높이 예산(92pt)을 넘는다")
            sizes.append(CGSize(width: rep.pixelsWide, height: rep.pixelsHigh))
        }
        // 막힌 그룹이면 [수락]을 빼고 자물쇠 까닭 — 높이는 그대로.
        let blocked = try #require(CheckRenderSettle.bitmap(
            TankDuelInviteBanner(room: row, onJoin: {}, onDecline: {}, onOpen: {}, blockReason: "그룹에서 막은 게임이에요")
                .frame(width: CheckMenuView.contentColumnWidth).padding(8)
                .background(Color(red: 0.11, green: 0.12, blue: 0.15)).environment(\.colorScheme, .dark), scale: 2))
        // 0.4.8 셋째 판 띠(DuelInviteBannerCard · decl-03): 둘째 줄(판돈 · 막힌 까닭 · 외 N건)이 있을 때만 한 줄 높다 —
        // 막힌 띠는 둘째 줄이 생겨 판돈 없는 띠보다 높을 수 있다. 폭은 같고, 높이는 팝오버가 같은 술어(hasSecondLine)로 잡는다.
        #expect(blocked.pixelsWide == Int(sizes[0].width), "막힘 띠의 폭이 달라졌다(\(blocked.pixelsWide) vs \(sizes[0].width))")
        #expect(DuelInviteBannerCard<EmptyView>.hasSecondLine(stake: row.stake, moreCount: 0, blockReason: "그룹에서 막은 게임이에요"))
        #expect(Double(blocked.pixelsHigh) / 2 - 16 <= Double(CheckMenuView.gomokuInviteBannerHeight) + 1, "막힘 띠가 높이 예산을 넘는다")
    }
}
