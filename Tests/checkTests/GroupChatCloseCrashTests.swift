import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 12-01 맥 0.4.0(142) 강제 종료 — 그룹 대화방에서 ‹(뒤로) · 다른 패널 단추 · 그룹 바꾸기를 누르면 앱이 꺼졌다
// (대표 "뒤로 가기버튼 누르면 100퍼센트 튕겨" · 제보 4건 · DiagnosticReports 4건: "Index out of range" ←
// closure #2 in closure #1 in GroupChatContent.messages(_:) CheckGroupChatView.swift:135).
//
// 원인: 글 목록 ForEach 의 행 클로저가 **살아 있는** `chat.messages`(@Observable 클래스)를 `index - 1` 로 읽었다.
// 방을 닫는 쪽(`closeRoom()` — 뒤로 · 다른 패널 열기 · 그룹 바꾸기 · 로그아웃)이 같은 갱신 안에서 `messages = []` 로 비우면,
// SwiftUI 가 앞 그림의 ForEach 자식(옛 index)을 한 번 더 갱신하면서 빈 배열을 읽어 범위 밖 접근으로 죽는다.
// 고침: 행 재료(앞 글과 같은 사람인가)를 한 번에 값으로 만들어 넘긴다 — 행 클로저는 살아 있는 배열을 읽지 않는다.
//
// 시험은 창을 화면에 띄우지 않는다(테두리 없는 창 · orderFront 없음) — 레이아웃만 돌린다.

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture
private typealias Reply = GroupStoreStubProtocol.Reply

/// 앱의 메뉴 뷰와 같은 갈림: 그룹 화면 깃발이 서 있을 때만 `GroupPanel` 을 세운다.
private struct ChatHostRoot: View {
    let store: WorkTimerStore

    var body: some View {
        VStack(spacing: 0) {
            if store.isGroupPanelVisible {
                GroupPanel(store: store, extraChromeHeight: 0, clipsOverflowInsteadOfScroll: false,
                           onBack: { store.closeGroupPanel() })
            } else {
                Text("home")
            }
        }
        .frame(width: 360, height: 640)
    }
}

@MainActor
private final class OffscreenHost {
    let window: NSWindow
    let host: NSView

    init(_ view: some View) {
        _ = NSApplication.shared
        let host = NSHostingView(rootView: AnyView(view))
        host.frame = NSRect(x: 0, y: 0, width: 360, height: 640)
        window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        self.host = host
        settle()
    }

    func settle() {
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        }
        host.layoutSubtreeIfNeeded()
    }
}

@MainActor
@Suite("그룹 대화방을 닫는 단추들이 앱을 죽이지 않는다(12-01 강제 종료)", .serialized)
struct GroupChatCloseCrashTests {

    /// 방을 열고 첫 쪽(글 6개)을 받은 뒤 화면을 붙인다.
    private func openedRoom(_ host: String) async throws -> (WorkTimerStore, OffscreenHost) {
        let store = groupScreenStore(host, bootstrap: F.bootstrap(teamChat: true)) { call, _ in
            switch call.rpc {
            case "team_chat_page": return Reply(body: G2.page(G2.roomItems))
            case "team_chat_mark_read": return Reply(body: #"{"status":"ok"}"#)
            default: return nil
            }
        }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "owner"),
                                                 F.row(F.teamB, "알고리즘", role: "member")]))
        store.openGroupChat()
        for _ in 0..<300 where !store.groupChat.loaded {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(store.groupChat.messages.count == 6)
        let screen = OffscreenHost(ChatHostRoot(store: store))
        #expect(store.isGroupPanelVisible && store.groupState.panelPage == .chat)
        return (store, screen)
    }

    @Test("‹ 뒤로 — 글이 여럿인 방에서 눌러도 죽지 않고 방이 빈다")
    func backButtonDoesNotCrash() async throws {
        let (store, screen) = try await openedRoom("chat-close-back")
        defer { groupScreenStopLoops(store) }
        store.closeGroupPanel()   // GroupPanel 의 onBack 과 같은 길
        screen.settle()
        #expect(!store.isGroupPanelVisible && store.groupChat.messages.isEmpty)
    }

    @Test("방이 열린 채 다른 패널(메시지 · 제보)을 열어도 죽지 않는다")
    func otherPanelDoesNotCrash() async throws {
        let (store, screen) = try await openedRoom("chat-close-other")
        defer { groupScreenStopLoops(store) }
        store.openFeedbackPanel()
        screen.settle()
        #expect(!store.isGroupPanelVisible && store.groupChat.messages.isEmpty)
    }

    @Test("방이 열린 채 같은 그룹 화면의 다른 쪽(설정)으로 가도 죽지 않는다")
    func otherGroupPageDoesNotCrash() async throws {
        let (store, screen) = try await openedRoom("chat-close-settings")
        defer { groupScreenStopLoops(store) }
        store.openGroupPanel(.hub(.find))
        screen.settle()
        #expect(store.isGroupPanelVisible && store.groupChat.messages.isEmpty)
    }

    @Test("방이 열린 채 고른 그룹이 바뀌어(내보내짐 · 해체) 방을 새로 읽어도 죽지 않는다")
    func roomSwitchDoesNotCrash() async throws {
        let (store, screen) = try await openedRoom("chat-close-switch")
        defer { groupScreenStopLoops(store) }
        store.currentTeamID = F.teamB          // 그룹 목록이 바뀌어 다른 그룹이 골라졌다
        await store.loadGroupChat()            // 신호 · 다시 시도 · 보낸 뒤 읽기 — 앞 방을 비우고(closeRoom) 새로 읽는다
        screen.settle()
        #expect(store.isGroupPanelVisible && store.groupChat.teamID == F.teamB)
    }

    @Test("방이 열린 채 글 목록이 줄어도(합침 · 다시 읽기) 죽지 않는다")
    func shrinkingListDoesNotCrash() async throws {
        let (store, screen) = try await openedRoom("chat-close-shrink")
        defer { groupScreenStopLoops(store) }
        store.groupChat.messages = Array(store.groupChat.messages.prefix(1))
        screen.settle()
        store.groupChat.messages = []
        screen.settle()
        #expect(store.isGroupPanelVisible)
    }
}
