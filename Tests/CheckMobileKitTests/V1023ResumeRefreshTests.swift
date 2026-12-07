import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 대표 12-06 원문(총괄 전달): "다른창에 있다가 돌아와보면 메세지 바로 최신껄로 갱신되는게 아니라 이전 내역들만 보이고 새롭게 온 대화들이
/// 바로 로딩이 안돼. 대화창에 계속 머물러 있으면 새로운 대화들 바로바로 뜨긴하는데. 다른거하다가 돌아오면 안떠".
///
/// 재는 것: 대화 화면(1:1 · 그룹 대화방)을 띄운 채 다른 앱으로 갔다(scene background) 돌아오면(active) — 화면 `onAppear` 는 다시 오지 않는다 —
/// 그 사이 서버에 쌓인 새 글을 **곧바로** 다시 읽는가. 그리고 앱 안에 머문 채 소켓이 끊겼다 다시 붙으면(조인 따라잡기 `.catchUp`) 끊긴 동안의
/// 새 글을 다시 읽는가. 실시간 신호(team_chat · ring)는 소켓이 내려가 있던 동안 재생되지 않는다 — 서버 표를 다시 읽는 수밖에 없다.
///
/// 1:1 은 이미 두 길(앞으로 올 때 `MessagesStore.appDidBecomeActive` · 조인 따라잡기 → 메시지 활동)로 읽는다 — 그대로인지 지킨다.
/// 그룹 대화방은 1.0.20 에 붙은 뒤로 두 길 모두 빠져 있었다(이 파일의 빨강 → 초록).
@MainActor
@Suite(.serialized) struct V1023ResumeRefreshTests {
    static let peerA = "peer-a"
    static let room = "g-w"

    // MARK: - 그룹 스텁(메시지 하네스 위 — 실시간 가짜 전송이 있는 앱 모델)

    nonisolated static let groupBoot = """
    {"status":"ok","contract":1,"mode":"group","gate":"off","features":{"groups_ui":true,"team_chat":true},
     "release":{"terms_version":"2026-12-01"},"me":{"can_create_team":false,"age_confirmed":true,"terms_version":"2026-12-01"},
     "limits":{"teams_max":4}}
    """

    nonisolated static let teamMine = """
    {"status":"ok","mode":"group","teams":[
     {"team_id":"g-w","name":"주말 스터디","role":"member","visibility":"public","join_policy":"open","admin_managed":false,
      "member_count":6,"weekly_goal_hours":20,"prefs":{"show_work":true,"notify_muted":false,"chat_muted":false},"pending_requests":0,"chat_unread":0}]}
    """

    nonisolated static func unread(_ count: Int, last: Int64) -> String {
        """
        {"status":"ok","items":[{"team_id":"g-w","unread":\(count),"last":{"message_id":\(last),"from_display_name":"다나","preview":"글 \(last)","created_at":"2026-09-17T05:00:00Z"}}]}
        """
    }

    /// 대화방 최근 쪽(id 오름차순 글들).
    nonisolated static func page(_ ids: [Int64]) -> String {
        let items = ids.map { id in
            #"{"message_id":\#(id),"from":{"user_id":"u-dana","display_name":"다나"},"body":"글 \#(id)","created_at":"2026-09-17T05:00:00Z"}"#
        }
        return #"{"status":"ok","items":[\#(items.joined(separator: ","))]}"#
    }

    /// 그룹 문이 열린 메시지 하네스 + 대화방 서버(글 목록은 `Box` 로 바꾼다).
    final class RoomServer: @unchecked Sendable {
        let ids = BaseLockedBox<[Int64]>([8, 9])
        let pageCalls = BaseLockedBox<Int>(0)
    }

    static func groupHarness() async -> (MessagesHarness, RoomServer) {
        let room = RoomServer()
        let h = await MessagesHarness.make { server in
            server.override("app_bootstrap") { _ in .json(Self.groupBoot) }
            server.override("team_mine") { _ in .json(Self.teamMine) }
            server.override("team_chat_unread") { _ in
                let ids = room.ids.get()
                return .json(Self.unread(0, last: ids.last ?? 0))
            }
            server.override("team_chat_page") { _ in
                room.pageCalls.mutate { $0 += 1 }
                return .json(Self.page(room.ids.get()))
            }
            server.override("team_chat_mark_read") { _ in .json(#"{"status":"ok"}"#) }
        }
        return (h, room)
    }

    /// 그룹 대화방 화면이 서는 것과 같은 두 줄(`GroupChatRoomView` — `.onAppear` 보이는 방 적기 · `.task` 최근 쪽 읽기).
    static func openRoom(_ h: MessagesHarness) async {
        h.model.router.visibleGroupChatID = room
        await h.model.groups.loadRoom(room, markRead: true)
    }

    // MARK: - 그룹 대화방

    @Test("그룹 대화방을 띄운 채 다른 앱에 갔다 돌아오면(background → active) 그 사이 온 새 글을 곧바로 다시 읽는다 — 소켓 조인을 기다리지 않는다")
    func groupRoomReloadsWhenAppComesBack() async throws {
        let (h, room) = await Self.groupHarness()
        defer { h.tearDown() }
        let groups = h.model.groups
        #expect(await baseWaitUntil { groups.isVisible && groups.chatRow(Self.room) != nil }, "전제: 그룹 문 · 대화방 줄이 서야 한다")
        await Self.openRoom(h)
        #expect(groups.roomMessages[Self.room]?.map(\.id) == [8, 9])

        h.model.sceneDidEnterBackground()
        #expect(h.model.router.visibleGroupChatID == Self.room, "전제: background 는 화면 onDisappear 를 부르지 않는다 — 방은 그대로 떠 있다")
        room.ids.mutate { $0 = [8, 9, 10, 11] }   // 나가 있는 동안 두 글
        let pagesBefore = room.pageCalls.get()

        h.model.sceneDidBecomeActive()
        #expect(await baseWaitUntil(turns: 2_000) { groups.roomMessages[Self.room]?.map(\.id) == [8, 9, 10, 11] },
                "돌아왔는데 떠 있는 대화방이 예전 글(\(groups.roomMessages[Self.room]?.map(\.id) ?? []))만 보인다 — team_chat_page \(room.pageCalls.get() - pagesBefore)회")
        #expect(groups.chatRow(Self.room)?.unread == 0, "보고 있는 방인데 안 읽은 수가 남았다")
        h.expectNoForbiddenCalls()
    }

    @Test("그룹 대화방에 머문 채 소켓이 끊겼다 다시 붙으면(조인 따라잡기) 끊긴 동안 온 글을 다시 읽는다 — 신호는 재생되지 않는다")
    func groupRoomCatchesUpAfterRejoin() async throws {
        let (h, room) = await Self.groupHarness()
        defer { h.tearDown() }
        let groups = h.model.groups
        #expect(await baseWaitUntil { groups.isVisible && groups.chatRow(Self.room) != nil })
        h.transport.emit(.joined)
        await h.settle()
        await Self.openRoom(h)
        #expect(groups.roomMessages[Self.room]?.map(\.id) == [8, 9])

        // 앞에 둔 채 소켓만 끊긴다(엘리베이터 · Wi-Fi ↔ LTE). 그 사이 온 글의 team_chat 신호는 사라진다.
        h.transport.emit(.closed(code: 1006))
        room.ids.mutate { $0 = [8, 9, 10] }
        h.model.realtime.apply(.backoffElapsed)
        h.transport.emit(.joined)
        #expect(h.model.realtime.effectLog.contains(.catchUp), "전제: 다시 붙은 조인이 따라잡기를 내야 한다")
        h.model.realtime.flushCoalescedSignals()
        #expect(await baseWaitUntil(turns: 2_000) { groups.roomMessages[Self.room]?.map(\.id) == [8, 9, 10] },
                "다시 붙었는데 끊긴 동안 온 글을 안 읽었다(\(groups.roomMessages[Self.room]?.map(\.id) ?? []))")
        h.expectNoForbiddenCalls()
    }

    @Test("보고 있는 방의 team_chat 푸시를 앞에서 받으면(배너는 숨김) 그 방을 다시 읽는다 — 소켓이 끊겨 신호가 없어도 새 글이 선다")
    func visibleRoomPushReloadsRoom() async throws {
        let (h, room) = await Self.groupHarness()
        defer { h.tearDown() }
        let groups = h.model.groups
        #expect(await baseWaitUntil { groups.isVisible && groups.chatRow(Self.room) != nil })
        await Self.openRoom(h)
        #expect(groups.roomMessages[Self.room]?.map(\.id) == [8, 9])

        room.ids.mutate { $0 = [8, 9, 10] }
        let payload = PushPayload(content: .groupChat(teamID: Self.room))
        #expect(h.model.push.presentation(for: payload) == .hidden, "전제: 보고 있는 방의 알림은 숨긴다")
        #expect(await baseWaitUntil(turns: 2_000) { groups.roomMessages[Self.room]?.map(\.id) == [8, 9, 10] },
                "보고 있는 방 알림을 숨기고 방도 안 읽었다 — 새 글이 배너도 화면도 없이 사라졌다(\(groups.roomMessages[Self.room]?.map(\.id) ?? []))")
        h.expectNoForbiddenCalls()
    }

    @Test("방이 떠 있지 않으면 앞으로 올 때 대화방 글을 읽지 않는다(안 읽은 수는 부트 → 내 그룹 길이 맡는다)")
    func noRoomNoPageOnForeground() async throws {
        let (h, room) = await Self.groupHarness()
        defer { h.tearDown() }
        let groups = h.model.groups
        #expect(await baseWaitUntil { groups.isVisible && groups.chatRow(Self.room) != nil })
        h.model.sceneDidEnterBackground()
        h.model.sceneDidBecomeActive()
        await h.settle()
        await baseYield(turns: 40)
        #expect(room.pageCalls.get() == 0, "떠 있는 방이 없는데 대화방 글을 읽었다")
    }

    // MARK: - 1:1 (지키기 — 이미 되는 길)

    @Test("1:1 대화를 띄운 채 다른 앱에 갔다 돌아오면 그 사이 온 말을 곧바로 다시 읽는다(소켓 조인 없이도)")
    func conversationReloadsWhenAppComesBack() async {
        let h = await MessagesHarness.make { server in
            server.setRows([.received("a1", from: Self.peerA, at: 0, unread: false)])
        }
        defer { h.tearDown() }
        h.store.conversationDidAppear(peerID: Self.peerA, token: UUID())
        await h.settle()
        #expect(h.store.conversationMessages(for: Self.peerA).map(\.id) == ["a1"])

        h.model.sceneDidEnterBackground()
        h.server.appendRow(.received("a2", from: Self.peerA, body: "나가 있는 동안 온 말", at: 60))
        h.model.sceneDidBecomeActive()
        await h.settle()
        #expect(h.store.conversationMessages(for: Self.peerA).map(\.id) == ["a1", "a2"],
                "돌아왔는데 떠 있는 대화가 예전 말만 보인다")
        #expect(!h.store.isHistoryStale)
        h.expectNoForbiddenCalls()
    }

    @Test("1:1 대화에 머문 채 소켓이 끊겼다 다시 붙으면 끊긴 동안 온 말을 다시 읽는다")
    func conversationCatchesUpAfterRejoin() async {
        let h = await MessagesHarness.make { server in
            server.setRows([.received("a1", from: Self.peerA, at: 0, unread: false)])
        }
        defer { h.tearDown() }
        h.transport.emit(.joined)
        await h.settle()
        h.store.conversationDidAppear(peerID: Self.peerA, token: UUID())
        await h.settle()
        h.transport.emit(.closed(code: 1006))
        h.server.appendRow(.received("a2", from: Self.peerA, at: 60))
        h.model.realtime.apply(.backoffElapsed)
        h.transport.emit(.joined)
        h.model.realtime.flushCoalescedSignals()
        await h.settle()
        #expect(h.store.conversationMessages(for: Self.peerA).map(\.id) == ["a1", "a2"])
        h.expectNoForbiddenCalls()
    }
}
