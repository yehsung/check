import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · B44 · 대표 #d_xxaXcoQz8DFj〕 인터넷이 돌아오면 바로 다시 연결 · 끊긴 동안 '연결 끊김' 한 줄 — 안드로이드 판 14(f4a4b872)와 같은 규칙 · 같은 글자.
/// 한 줄(2초 뒤 · 돌아오면 곧바로 내림 · 깜박임 없음 · 모르면 없음) · 돌아옴(바뀐 순간에만 · 첫 보고는 아님) ·
/// 실시간(다시 붙기 기다림이면 바로 · 붙어 있으면 그대로 · 뒤에서는 안 함) · 앱 모델(앞 · 로그인일 때만 실시간 + 지금 탭) · 화면 소스 계약.
@MainActor
@Suite(.serialized) struct V1025ConnectivityTests {
    /// 한 줄 기다림을 문으로 바꾼 칸 + 돌아옴 횟수.
    @MainActor
    private final class Rig {
        let connectivity = MobileConnectivity()
        var gates: [BaseGate] = []
        var returns = 0
        /// 참이면 새 기다림은 곧바로 끝난다(`endGrace` 가 기다리는 동안 새로 시작된 기다림에 묶이지 않게).
        private var released = false
        init() {
            connectivity.graceSleep = { [unowned self] _ in
                if self.released { return }
                let gate = BaseGate()
                self.gates.append(gate)
                await gate.wait()
            }
            connectivity.onReturn = { [unowned self] in self.returns += 1 }
        }
        func endGrace() async {
            released = true
            for gate in gates { gate.open() }
            await connectivity.pendingGrace?.value
            for _ in 0..<3 { await Task.yield() }
            released = false
        }
    }

    @Test("글자 · 시간: 안드로이드와 같은 값")
    func words() {
        #expect(MobileConnectivityText.offline == "인터넷 연결이 끊겼어요")
        #expect(MobileConnectivityRules.offlineGraceSeconds == 2)
    }

    @Test("한 줄: 모르면 없음 · 끊긴 뒤 기다림(2초)이 지나야 서고 · 돌아오면 곧바로 내린다 · 같은 값 거듭은 기다림을 새로 세지 않는다")
    func lineAfterGrace() async {
        let rig = Rig()
        #expect(rig.connectivity.isOnline == nil && !rig.connectivity.showsOfflineLine)
        rig.connectivity.networkDidChange(online: true)
        rig.connectivity.networkDidChange(online: false)
        #expect(await baseWaitUntil { rig.gates.count == 1 })
        #expect(!rig.connectivity.showsOfflineLine, "기다림 전에 한 줄을 띄웠다")
        rig.connectivity.networkDidChange(online: false)
        for _ in 0..<5 { await Task.yield() }
        #expect(rig.gates.count == 1, "같은 값에 기다림을 새로 셌다")
        await rig.endGrace()
        #expect(rig.connectivity.showsOfflineLine)
        rig.connectivity.networkDidChange(online: true)
        #expect(!rig.connectivity.showsOfflineLine, "돌아왔는데 한 줄이 남았다")
    }

    @Test("잠깐 끊김(기다림 안에 돌아옴): 한 줄이 깜박이지 않고 · 그래도 돌아옴으로 친다(갈아탄 망으로 다시 붙는다)")
    func briefDropNoFlicker() async {
        let rig = Rig()
        rig.connectivity.networkDidChange(online: true)
        rig.connectivity.networkDidChange(online: false)
        #expect(await baseWaitUntil { rig.gates.count == 1 })
        rig.connectivity.networkDidChange(online: true)
        #expect(rig.returns == 1)
        rig.gates.last?.open()
        for _ in 0..<5 { await Task.yield() }
        #expect(!rig.connectivity.showsOfflineLine, "이미 돌아왔는데 늦게 끝난 기다림이 한 줄을 띄웠다")
    }

    @Test("돌아옴: 첫 보고(이어짐)는 돌아옴이 아니다 · 끊김 → 이어짐으로 바뀐 순간에만 · 같은 값 거듭은 한 번 · 끊긴 채 시작해도 돌아오면 한 번")
    func returnOnlyOnTransition() async {
        let rig = Rig()
        rig.connectivity.networkDidChange(online: true)
        rig.connectivity.networkDidChange(online: true)
        #expect(rig.returns == 0, "앱이 막 켜진 첫 보고를 돌아옴으로 쳤다")
        rig.connectivity.networkDidChange(online: false)
        rig.connectivity.networkDidChange(online: true)
        rig.connectivity.networkDidChange(online: true)
        #expect(rig.returns == 1)

        let cold = Rig()
        cold.connectivity.networkDidChange(online: false)
        #expect(await baseWaitUntil { cold.gates.count == 1 })
        await cold.endGrace()
        #expect(cold.connectivity.showsOfflineLine, "끊긴 채 켜진 앱에 한 줄이 안 섰다")
        cold.connectivity.networkDidChange(online: true)
        #expect(cold.returns == 1 && !cold.connectivity.showsOfflineLine)
    }

    // MARK: - 실시간

    @Test("실시간: 다시 붙기를 기다리는 중이면 기다리지 않고 지금 붙는다 · 붙어 있으면 건드리지 않는다 · 뒤에서는 아무것도 안 한다")
    func realtimeRetriesNow() async throws {
        let h = await BaseRealtimeRunnerTests().makeHarness()
        defer { h.tearDown() }
        h.runner.appDidBecomeActive()
        #expect(h.transport.connects.count == 1)
        h.transport.emit(.opened)
        h.transport.emit(.joined)
        guard case .subscribed = h.runner.state else {
            Issue.record("붙지 않았다: \(h.runner.state)")
            return
        }
        h.runner.networkDidReturn()
        #expect(h.transport.connects.count == 1 && h.transport.disconnectCount == 0, "붙어 있는 연결을 다시 붙였다")

        h.transport.emit(.closed(code: nil))
        guard case .reconnecting(let backoff) = h.runner.state else {
            Issue.record("다시 붙기 기다림이 아니다: \(h.runner.state)")
            return
        }
        #expect(backoff.retryAt > h.clock.now, "기준선: 닫힌 직후 다시 붙기는 뒤로 미뤄져 있어야 한다")
        h.runner.networkDidReturn()
        #expect(h.runner.effectLog.last == .scheduleRetry(at: h.clock.now), "돌아왔는데 백오프를 그대로 기다린다")
        #expect(await baseWaitUntil { h.transport.connects.count == 2 }, "돌아왔는데 바로 붙지 않았다")

        h.runner.appDidEnterBackground()
        let before = h.runner.effectLog.count
        h.runner.networkDidReturn()
        #expect(h.runner.effectLog.count == before, "뒤에 있는데 실시간을 움직였다")
    }

    // MARK: - 앱 모델

    private func makeModel(_ label: String) async -> (model: MobileAppModel, transport: BaseFakeTransport, host: String, storage: AingSharedStorage, clock: BaseTestClock) {
        let host = BaseStub.makeHost(label)
        let fresh = BaseStub.jwt(exp: MobileClock.demoInstant.addingTimeInterval(3600))
        MobileStubURLProtocol.register(host: host) { request in
            switch request.rpcName {
            case "client_release": return BaseStub.releaseOK
            case "register_device": return BaseStub.registerOK
            case "unregister_device": return .json(#"{"status":"ok","removed":true}"#)
            default: break
            }
            if request.path == "/auth/v1/token" { return BaseStub.authResponse(access: fresh, refresh: "r", userID: "u-net") }
            if request.path == "/auth/v1/logout" { return .json("{}") }
            if request.path == "/rest/v1/memberships" { return BaseStub.membershipOK }
            return .missingFunction(request.path)
        }
        let storage = BaseStub.makeStorage()
        let transport = BaseFakeTransport()
        let clock = BaseTestClock()
        let environment = MobileEnvironment(
            service: BaseStub.makeService(host: host),
            vault: InMemoryTokenVault(),
            storage: storage,
            appInfo: BaseStub.appInfo,
            clock: clock.clock,
            installationID: "11111111-2222-4333-8444-555555555555",
            realtimeTransport: transport,
            runsTimers: false,
            reloadWidgetTimelines: {}
        )
        let model = MobileAppModel(environment: environment)
        model.session.clientReleaseTimeoutSeconds = 0
        model.connectivity.graceSleep = { _ in }
        model.start()
        _ = await baseWaitUntil { model.session.phase == .signedOut }
        model.sceneDidBecomeActive()
        await model.session.signIn(email: "a@b.c", password: "pw")
        await model.now.refreshTask?.value
        return (model, transport, host, storage, clock)
    }

    @Test("앱 모델: 앞 · 로그인에서 돌아오면 실시간을 바로 다시 붙이고 지금 탭을 새로 받는다 · 첫 보고는 아무것도 안 한다")
    func modelReconnectsOnReturn() async {
        let (model, transport, host, storage, clock) = await makeModel("net-return")
        defer { BaseStub.tearDown(host: host, storage: storage) }
        #expect(transport.connects.count == 1)
        transport.emit(.opened)
        transport.emit(.joined)
        await model.now.refreshTask?.value
        let refreshes = model.now.refreshCount

        model.connectivity.networkDidChange(online: true)
        await model.now.refreshTask?.value
        #expect(model.now.refreshCount == refreshes, "앱이 막 켜진 첫 보고에 지금 탭을 다시 받았다")

        model.connectivity.networkDidChange(online: false)
        transport.emit(.closed(code: nil))
        guard case .reconnecting(let backoff) = model.realtime.state else {
            Issue.record("다시 붙기 기다림이 아니다: \(model.realtime.state)")
            return
        }
        #expect(backoff.retryAt > clock.now, "기준선: 닫힌 직후 다시 붙기는 백오프만큼 뒤로 미뤄져 있어야 한다")
        model.connectivity.networkDidChange(online: true)
        #expect(model.realtime.effectLog.last == .scheduleRetry(at: clock.now), "돌아왔는데 실시간이 백오프를 그대로 기다린다")
        #expect(await baseWaitUntil { transport.connects.count == 2 }, "돌아왔는데 실시간을 바로 붙이지 않았다")
        await model.now.refreshTask?.value
        #expect(model.now.refreshCount == refreshes + 1, "돌아왔는데 지금 탭을 새로 받지 않았다")
    }

    @Test("앱 모델: 뒤에 있으면 · 로그아웃이면 돌아와도 아무것도 안 한다")
    func modelIgnoresReturnInBackgroundOrSignedOut() async {
        let (model, transport, host, storage, _) = await makeModel("net-background")
        defer { BaseStub.tearDown(host: host, storage: storage) }
        model.connectivity.networkDidChange(online: true)
        model.sceneDidEnterBackground()
        let refreshes = model.now.refreshCount
        let connects = transport.connects.count
        model.connectivity.networkDidChange(online: false)
        model.connectivity.networkDidChange(online: true)
        for _ in 0..<5 { await Task.yield() }
        #expect(model.now.refreshCount == refreshes && model.now.refreshTask == nil, "뒤에 있는데 지금 탭을 받았다")
        #expect(transport.connects.count == connects)

        model.sceneDidBecomeActive()
        await model.now.refreshTask?.value
        await model.session.signOut()
        let afterSignOut = model.now.refreshCount
        model.connectivity.networkDidChange(online: false)
        model.connectivity.networkDidChange(online: true)
        for _ in 0..<5 { await Task.yield() }
        #expect(model.now.refreshCount == afterSignOut && model.now.refreshTask == nil, "로그아웃인데 지금 탭을 받았다")
    }

    @Test("화면 소스 계약: 루트가 망 어댑터를 한 번 걸고 · 탭 화면 위 safeAreaInset 에 한 줄 · 한 줄은 손을 안 받고 한 번 읽힌다 · 두 모드 구성 같음 — 주석을 걷고 본다")
    func viewContract() throws {
        let root = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileRootView.swift").filter { !$0.isWhitespace }
        #expect(root.contains("model.start()model.installNetworkMonitor()"))
        #expect(root.contains(".safeAreaInset(edge:.top,spacing:0){ifmodel.connectivity.showsOfflineLine{ConnectionLostLine()}}"))
        let monitor = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileNetworkMonitor.swift").filter { !$0.isWhitespace }
        #expect(monitor.contains("letonline=path.status==.satisfied"))
        #expect(monitor.contains("connectivity?.networkDidChange(online:online)"))
        #expect(monitor.contains("monitor.start(queue:.main)"))
        #expect(monitor.contains("guardnetworkMonitor==nil,!context.isDemoelse{return}"))
        #expect(monitor.contains("Image(systemName:\"icloud.slash.fill\")"))
        #expect(monitor.contains("Text(MobileConnectivityText.offline)"))
        #expect(monitor.contains(".allowsHitTesting(false)"))
        #expect(monitor.contains("AccessibilityNotification.Announcement(MobileConnectivityText.offline).post()"))
        #expect(!monitor.contains("colorScheme"), "모드에 따라 구성이 갈린다(#r_HxsSbcUerv2o)")
    }
}
