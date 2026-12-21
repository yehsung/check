import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · 기능 조사 12-18 2번 · 대표 #d_xFMCxcpAnMct '지금 하기'〕 '아직 근무 중이에요?' 알림을 눌렀는데 인터넷이 약해 신호가 안 갔으면
/// 5 · 15 · 30초에 다시 보내고, 연결이 돌아오거나 앱이 다시 앞에 올 때도 보낸다. 그래도 못 보내면 근무 단추 아래 경고 한 줄
/// '근무 확인을 보내지 못했어요. 연결되면 다시 보낼게요' — 성공하거나 근무가 끝나면 지운다(안드로이드와 같은 글 · 차례).
/// 알림 단추 · 시간 민감 알림은 만들지 않는다.
@MainActor
@Suite("1.0.27 — 근무 확인 신호 다시 보내기 · 끝내 못 보내면 경고 한 줄", .serialized)
struct V1027WorkCheckRetryTests {
    static let touchPhone = NowPhoneWorkTests.touchPhone

    /// 폰이 연 근무 중(legacy 팀 상태 — 나는 근무 중)으로 세운다.
    private func workingHarness() async -> NowHarness {
        let h = NowHarness()
        h.server.override("rpc.work_phone_touch", .json(Self.touchPhone))
        await h.launch()
        await h.activate()
        await h.store.phoneTouchTask?.value
        await h.settle()
        return h
    }

    private func touches(_ h: NowHarness) -> Int { h.requests("rpc.work_phone_touch").count }

    private func pushAndSettle(_ h: NowHarness) async {
        h.store.didReceiveWorkCheckPush()
        await h.store.phoneTouchTask?.value
        await h.settle()
    }

    private func advance(_ h: NowHarness, _ seconds: Double) async {
        h.scheduler.advance(seconds)
        await h.store.phoneTouchTask?.value
        await h.settle()
    }

    private func line(_ h: NowHarness) -> (text: String, warning: Bool)? {
        NowWorkLines.notice(hasNoTeam: false, working: h.store.isMyWorkOpen, origin: h.store.myWorkOrigin, pushDenied: false,
                            result: h.store.visibleWorkNotice, autoEnd: h.store.autoEndLine, checkUndelivered: h.store.workCheckUndelivered)
    }

    @Test("한 줄 차례: 알림 꺼짐 경고 → 이 경고 → 방금 누른 결과 → 자동 종료 → 무소속 · 근무 안 함이면 이 경고 없음")
    func lineOrder() {
        #expect(NowWorkLines.notice(hasNoTeam: false, working: true, origin: .phone, pushDenied: true, result: nil, checkUndelivered: true)?.text
                == NowText.pushOffWarning)
        let warn = NowWorkLines.notice(hasNoTeam: false, working: true, origin: .phone, pushDenied: false, result: NowText.workStarted, checkUndelivered: true)
        #expect(warn?.text == "근무 확인을 보내지 못했어요. 연결되면 다시 보낼게요" && warn?.warning == true)
        #expect(NowWorkLines.notice(hasNoTeam: false, working: false, origin: .unknown, pushDenied: false, result: nil,
                                    autoEnd: "연결이 끊겨 13:20에 자동 종료됐어요", checkUndelivered: true)?.text == "연결이 끊겨 13:20에 자동 종료됐어요")
        #expect(NowWorkLines.notice(hasNoTeam: false, working: true, origin: .phone, pushDenied: false, result: nil, checkUndelivered: false) == nil)
    }

    @Test("확인 알림 → 신호 실패 → 5초 뒤 다시 → 닿으면 빚을 지우고 경고 없음")
    func retryThenSucceeds() async throws {
        let h = await workingHarness()
        defer { h.tearDown() }
        #expect(h.store.isMyWorkOpen)
        h.server.override("rpc.work_phone_touch", .networkFailure())
        let before = touches(h)
        await pushAndSettle(h)
        #expect(touches(h) == before + 1)
        #expect(h.store.workCheckOwed && !h.store.workCheckUndelivered)

        h.server.override("rpc.work_phone_touch", .json(Self.touchPhone))
        await advance(h, 4)
        #expect(touches(h) == before + 1, "5초 전에 다시 보냈다")
        await advance(h, 1)
        #expect(touches(h) == before + 2, "5초 뒤 다시 보내지 않았다")
        #expect(!h.store.workCheckOwed && !h.store.workCheckUndelivered)
        #expect(line(h) == nil, "\(String(describing: line(h)))")
    }

    @Test("5 · 15 · 30초 다시 보내도 못 닿으면 경고 한 줄 · 연결이 돌아오면 바로 다시 보내 닿으면 지운다")
    func exhaustedShowsWarningThenNetworkReturnClears() async throws {
        let h = await workingHarness()
        defer { h.tearDown() }
        h.server.override("rpc.work_phone_touch", .networkFailure())
        let before = touches(h)
        await pushAndSettle(h)
        await advance(h, 5)
        await advance(h, 15)
        #expect(!h.store.workCheckUndelivered, "다 쓰기 전에 경고가 섰다")
        await advance(h, 30)
        #expect(touches(h) == before + 4, "처음 + 세 번이 아니다: \(touches(h) - before)")
        #expect(h.store.workCheckUndelivered)
        let warn = try #require(line(h))
        #expect(warn.text == NowText.workCheckUndelivered && warn.warning)
        await advance(h, 9)   // 60초 틱 전까지 — 다 쓴 뒤로는 몇 초마다 두드리지 않는다
        #expect(touches(h) == before + 4, "다 쓴 뒤에도 몇 초마다 두드린다")

        // 연결이 돌아옴(앱 모델 `networkDidReturn` 이 지금 탭의 이 문을 부른다 — 배선은 아래 소스 계약).
        h.server.override("rpc.work_phone_touch", .json(Self.touchPhone))
        h.store.resendWorkCheckIfOwed()
        await h.store.phoneTouchTask?.value
        await h.settle()
        #expect(!h.store.workCheckOwed && !h.store.workCheckUndelivered, "연결이 돌아와 닿았는데 경고가 남았다")
        #expect(line(h) == nil)
    }

    @Test("앱이 다시 앞에 오면 못 닿은 신호를 보낸다 · 근무가 이미 끝났다고 답하면 빚 · 경고를 지운다")
    func activationResendsAndEndedClears() async throws {
        let h = await workingHarness()
        defer { h.tearDown() }
        h.server.override("rpc.work_phone_touch", .networkFailure())
        await pushAndSettle(h)
        await advance(h, 5)
        await advance(h, 15)
        await advance(h, 30)
        #expect(h.store.workCheckUndelivered)
        let before = touches(h)
        h.server.override("rpc.work_phone_touch", .json(NowPhoneWorkTests.notWorking))
        h.server.override("work_statuses", .json(NowHarness.idleStatuses))
        h.store.appDidEnterBackground()
        await h.activate()
        await h.store.phoneTouchTask?.value
        await h.settle()
        #expect(touches(h) > before, "앞으로 와도 다시 보내지 않았다")
        #expect(!h.store.workCheckOwed && !h.store.workCheckUndelivered)
    }

    @Test("확인 알림이 아닌 신호(앞으로 옴)가 실패하면 다시 걸지 않는다(지금 그대로) · 로그아웃은 빚을 지운다")
    func onlyWorkCheckRetries() async throws {
        let h = await workingHarness()
        defer { h.tearDown() }
        h.server.override("rpc.work_phone_touch", .networkFailure())
        h.store.touchPhoneWorkIfNeeded(minimumInterval: 0)
        await h.store.phoneTouchTask?.value
        let before = touches(h)
        await advance(h, 50)
        #expect(touches(h) == before, "알림이 아닌 신호 실패에 다시 보내기를 걸었다")
        #expect(!h.store.workCheckOwed && !h.store.workCheckUndelivered)

        await pushAndSettle(h)
        #expect(h.store.workCheckOwed)
        h.store.reset()
        #expect(!h.store.workCheckOwed && !h.store.workCheckUndelivered)
    }

    @Test("소스 계약: 연결이 돌아오면 다시 보낸다 · 60초 틱 · 화면이 경고를 넘긴다 · 신호 왕복을 시스템 마무리 시간으로 감싼다")
    func wiring() throws {
        let connectivity = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileAppModel+Connectivity.swift").filter { !$0.isWhitespace }
        #expect(connectivity.contains("now.resendWorkCheckIfOwed()"))
        let store = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowStore.swift").filter { !$0.isWhitespace }
        #expect(store.contains("self.resendWorkCheckIfOwed()"))
        let tab = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowTab.swift").filter { !$0.isWhitespace }
        #expect(tab.contains("checkUndelivered:store.workCheckUndelivered"))
        let work = try IntegrationContractTests.code("Sources/CheckMobileKit/Now/NowStorePhoneWork.swift").filter { !$0.isWhitespace }
        #expect(work.contains("workCheckOwed?NowBackgroundTask.begin(\"aing.work-check\"):nil"))
        #expect(NowStore.workCheckRetrySeconds == [5, 15, 30])
    }
}
