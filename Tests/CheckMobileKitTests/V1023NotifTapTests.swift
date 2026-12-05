import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 대표 12-06 원문(총괄 전달): "일단 내 폰 기준으로 아잉체크 특히 메세지 알림와서 누르면 안들어가지고 튕기는 문제 있어."
///
/// ① 알림 응답의 **완료 처리기가 메인 스레드에서** 불리는가. UIKit 은 그 완료 블록 안에서, 장면이 아직 앞에서 활성이 아니면
///    (잠금 화면 · 알림 센터에서 누름, 콜드 실행 복원 중) 메인 스레드를 단언한다 — 아니면 'Call must be made on main thread' 로 앱이 꺼진다.
///    예전 어댑터의 `nonisolated … async` 증인은 Swift 썽크가 일반 실행자 스레드에서 완료를 불렀다(build 39 바이너리 · 시뮬레이터 5/5).
///    iOS 전용 어댑터는 맥 스위트가 컴파일하지 않으므로, 다리(`PushCompletionRelay`)의 스레드를 재고 어댑터 모양은 소스 계약으로 잰다.
/// ② 같은 그룹 대화방을 알림으로 다시 열면(경로를 비우고 다시 쌓기) 새 화면이 옛 화면의 사라짐보다 먼저 선다 — 그래도 '보이는 방'이
///    지워지지 않아야 새 글 신호가 그 방을 다시 읽는다(1:1 대화의 화면 표식과 같은 규칙).
@MainActor
@Suite(.serialized) struct V1023NotifTapTests {

    // MARK: - ① 완료 처리기는 메인 스레드에서

    @Test("다리: 시스템이 배경 큐에서 부르고 일이 다른 실행자를 거쳐도, 완료는 메인 스레드에서 한 번 불린다")
    func relayCompletesOnMainThread() async {
        let calls = BaseLockedBox<[Bool]>([])
        await withCheckedContinuation { (finished: CheckedContinuation<Void, Never>) in
            // 시스템은 알림 콜백을 배경 큐에서 부른다(UNUserNotificationCenter 의 대리자 큐).
            DispatchQueue.global(qos: .userInitiated).async {
                PushCompletionRelay.run({ () -> Int in
                    // 응답 처리 중 서버 · 대기처럼 다른 실행자로 건너간다.
                    await Task.detached { try? await Task.sleep(for: .milliseconds(5)) }.value
                    return 7
                }, completion: { value in
                    calls.mutate { $0.append(Thread.isMainThread && value == 7) }
                    finished.resume()
                })
            }
        }
        #expect(calls.get() == [true], "완료가 메인 스레드가 아닌 곳에서(또는 다른 값으로) 불렸다: \(calls.get())")
    }

    /// 대조군: 예전 꼴(`nonisolated async` 함수가 메인 액터 일을 기다린 뒤 완료를 부름)은 완료가 메인 밖에서 불린다.
    /// 이 시험이 빨강이면 위 시험이 무엇을 가르는지 알 수 없다 — 두 꼴이 정말 다르게 재진다는 증거다.
    nonisolated static func oldShape(_ work: @MainActor @Sendable () async -> Void, completion: () -> Void) async {
        await work()
        completion()
    }

    @Test("대조군: 예전 nonisolated async 꼴은 완료를 메인 밖에서 부른다(위 시험이 가르는 차이)")
    func oldShapeCompletesOffMain() async {
        let onMain = await Task.detached { () -> Bool in
            var main = true
            await Self.oldShape({ _ = 1 }, completion: { main = Thread.isMainThread })
            return main
        }.value
        #expect(onMain == false)
    }

    @Test("소스 계약: 알림 어댑터의 두 콜백은 완료 처리기 판이고, 완료는 다리(메인 액터)를 지난다 — async 증인으로 되돌아가지 않는다")
    func adapterUsesCompletionHandlersOnMain() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Push/PushNotificationCenterAdapter.swift")
        let flat = code.filter { !$0.isWhitespace }
        #expect(!flat.contains("didReceiveresponse:UNNotificationResponse)async"), "didReceive 가 다시 async 증인이다 — 완료가 메인 밖에서 불린다")
        #expect(!flat.contains("willPresentnotification:UNNotification)async"), "willPresent 가 다시 async 증인이다")
        #expect(flat.contains("didReceiveresponse:UNNotificationResponse,withCompletionHandlercompletionHandler:@escaping()->Void"))
        #expect(flat.contains("willPresentnotification:UNNotification,withCompletionHandlercompletionHandler:@escaping(UNNotificationPresentationOptions)->Void"))
        #expect(code.components(separatedBy: "PushCompletionRelay.run(").count - 1 == 2, "두 콜백 모두 다리를 지나야 한다")
        // 완료 처리기를 다리 밖에서 곧바로 부르지 않는다(부르는 곳은 다리의 완료 클로저 안 둘뿐).
        #expect(flat.components(separatedBy: "completionHandler(").count - 1 == 2)
        let relay = try IntegrationContractTests.code("Sources/CheckMobileKit/Push/PushCompletionRelay.swift").filter { !$0.isWhitespace }
        #expect(relay.contains("Task{@MainActorin"), "다리가 메인 액터에서 일과 완료를 돌려야 한다")
    }

    // MARK: - ② 같은 방을 다시 열어도 '보이는 방'이 남는다

    @Test("라우터: 같은 방의 새 화면이 먼저 서고 옛 화면이 뒤에 내려가도 보이는 방은 그 방이다 · 다 내려가면 비운다")
    func sameRoomReopenKeepsVisibleRoom() {
        let router = MobileRouter()
        let old = UUID(), new = UUID()
        router.groupChatDidAppear("g-w", token: old)
        router.groupChatDidAppear("g-w", token: new)   // 알림 탭 → 경로 비우고 다시 쌓은 새 화면
        router.groupChatDidDisappear(token: old)        // 옛 화면의 사라짐이 뒤에 온다
        #expect(router.visibleGroupChatID == "g-w")
        router.groupChatDidDisappear(token: new)
        #expect(router.visibleGroupChatID == nil)
    }

    @Test("라우터: 방 위에 다른 방이 섰다 내려가면 아래 방이 다시 보이는 방 · 로그아웃(reset)은 표식까지 비운다")
    func stackedRoomsAndReset() {
        let router = MobileRouter()
        let a = UUID(), b = UUID()
        router.groupChatDidAppear("g-a", token: a)
        router.groupChatDidAppear("g-b", token: b)
        #expect(router.visibleGroupChatID == "g-b")
        router.groupChatDidDisappear(token: b)
        #expect(router.visibleGroupChatID == "g-a")
        router.reset()
        #expect(router.visibleGroupChatID == nil)
        router.groupChatDidDisappear(token: a)   // reset 뒤 늦게 온 사라짐이 되살리지 않는다
        #expect(router.visibleGroupChatID == nil)
        router.groupChatDidAppear("g-c", token: UUID())
        #expect(router.visibleGroupChatID == "g-c")
    }

    @Test("같은 방을 알림으로 다시 연 뒤(옛 화면이 늦게 내려감) 새 글 신호가 오면 그 방을 다시 읽는다")
    func sameRoomReopenStillReloadsOnSignal() async throws {
        let (h, room) = await V1023ResumeRefreshTests.groupHarness()
        defer { h.tearDown() }
        let groups = h.model.groups
        let id = V1023ResumeRefreshTests.room
        #expect(await baseWaitUntil { groups.isVisible && groups.chatRow(id) != nil }, "전제: 그룹 문 · 대화방 줄이 서야 한다")
        let old = UUID(), new = UUID()
        h.model.router.groupChatDidAppear(id, token: old)
        await groups.loadRoom(id, markRead: true)
        #expect(groups.roomMessages[id]?.map(\.id) == [8, 9])

        // 알림 탭: 라우터가 경로를 비우고 같은 방을 다시 쌓는다 — 새 화면이 서고, 옛 화면은 내려가는 애니메이션 뒤에 사라진다.
        h.model.router.open(.groupChat(teamID: id))
        h.model.router.groupChatDidAppear(id, token: new)
        await groups.loadRoom(id, markRead: true)
        h.model.router.groupChatDidDisappear(token: old)
        #expect(h.model.router.visibleGroupChatID == id, "방이 떠 있는데 '보이는 방'이 지워졌다")

        room.ids.mutate { $0 = [8, 9, 10] }
        h.model.groupsSync?.handle(.teamChat)   // 실시간 team_chat 신호와 같은 문
        #expect(await baseWaitUntil(turns: 2_000) { groups.roomMessages[id]?.map(\.id) == [8, 9, 10] },
                "새 글 신호가 왔는데 떠 있는 방을 다시 읽지 않았다(\(groups.roomMessages[id]?.map(\.id) ?? []))")
        h.expectNoForbiddenCalls()
    }
}
