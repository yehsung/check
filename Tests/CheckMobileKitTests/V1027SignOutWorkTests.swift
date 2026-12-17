import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · 9번 · 대표 #d_io31pa62n43h "지금 하기"〕 폰에서 근무 중에 로그아웃하면 한 번 묻는다 — 맥 B08(#d_flu65MoolPhL)과 같은 세 갈래
/// '근무도 끝내고 로그아웃 · 근무는 두고 로그아웃 · 취소'. 근무를 끝낼 때는 지금 쓰는 근무 종료(`NowStore.clockOut`)로 서버 근무를 먼저 닫고 로그아웃.
/// 못 닫으면 로그아웃하지 않고 한 줄. 판정 · 흐름은 `#if os(iOS)` 밖(`MeStoreSettings.swift`)이라 값으로 재고, 시트는 소스 계약으로 본다.
@MainActor
@Suite("1.0.27 — 근무 중 로그아웃 세 갈래(9번)", .serialized)
struct V1027SignOutWorkTests {
    private typealias Fixture = V1025WorkStartStateTests

    /// 그룹 모드 · 내 근무가 열린(또는 닫힌) 현황을 받은 지금 탭.
    private func harness(meWorking: Bool) async -> NowHarness {
        let h = NowHarness()
        h.server.override("rpc.app_bootstrap", Fixture.groupBoot)
        h.server.override("rpc.team_mine", Fixture.teamMine)
        h.server.override("rpc.team_status_board", .json(Fixture.boardJSON(meWorking: meWorking)))
        h.server.override("rpc.work_phone_touch", .json(#"{"status":"not_working","last":null,"server_now":"2026-09-17T05:05:00+00:00"}"#))
        await h.launch()
        await h.model.session.pendingBootstrap?.value
        _ = await baseWaitUntil { h.model.session.serverMode.isGroup }
        h.store.refresh()
        await h.settle()
        h.store.adoptGroupBoard(groupID: Fixture.groupID, members: Fixture.members(meWorking: meWorking), at: h.clock.now)
        // 이 묶음은 시험이 쥔 지금 탭 스토어를 따로 만든다 — 나 탭이 그 스토어를 보게 잇는다(앱 조립의 `links.now` 와 같은 자리).
        h.model.context.links.now = h.store
        return h
    }

    private func index(_ h: NowHarness, _ key: String) -> Int? {
        h.requests.firstIndex { NowStubServer.key(for: $0) == key }
    }

    @Test("규칙 — 근무가 열려 있고 맥 · PC 가 연 근무가 아니면 묻는다(이 폰 · 아직 모름) · 근무 안 함이면 예전 두 갈래")
    func rule() {
        #expect(MeSignOutRules.asksAboutWork(isWorkOpen: true, origin: .phone))
        #expect(MeSignOutRules.asksAboutWork(isWorkOpen: true, origin: .unknown))
        #expect(!MeSignOutRules.asksAboutWork(isWorkOpen: true, origin: .mac), "맥이 연 근무는 그 맥에서 이어진다")
        #expect(!MeSignOutRules.asksAboutWork(isWorkOpen: true, origin: .windows))
        #expect(!MeSignOutRules.asksAboutWork(isWorkOpen: false, origin: .phone))
        #expect(MeText.signOutEndingWork == "근무도 끝내고 로그아웃" && MeText.signOutKeepingWork == "근무는 두고 로그아웃")
    }

    @Test("근무도 끝내고 — 근무 종료를 먼저 보내고(서버 근무 닫힘) 그다음 로그아웃")
    func endingWorkStopsThenSignsOut() async throws {
        let h = await harness(meWorking: true)
        defer { h.tearDown() }
        let me = h.model.me
        #expect(h.store.isMyWorkOpen && me.signOutAsksAboutWork, "기준선: 근무 중이면 묻는다")
        h.server.override("rpc.team_status_board", .json(Fixture.boardJSON(meWorking: false)))
        h.server.override("rpc.work_phone_stop", Fixture.stopped)
        await me.signOut(endingWork: true)
        await h.settle()
        let stop = try #require(index(h, "rpc.work_phone_stop"), "근무 종료를 보내지 않았다")
        let logout = try #require(index(h, "auth.logout"), "로그아웃하지 않았다")
        #expect(stop < logout, "로그아웃이 근무 종료보다 먼저 나갔다")
        #expect(!h.model.session.isSignedIn && me.signOutNotice == nil && !me.isSigningOut)
    }

    @Test("근무는 두고 — 근무 종료 없이 로그아웃(예전 그대로)")
    func keepingWorkSignsOutOnly() async {
        let h = await harness(meWorking: true)
        defer { h.tearDown() }
        await h.model.me.signOut()
        await h.settle()
        #expect(h.requests("rpc.work_phone_stop").isEmpty, "근무를 두기로 했는데 끝냈다")
        #expect(!h.model.session.isSignedIn)
    }

    @Test("근무를 못 끝내면(연결 끊김) 로그아웃하지 않고 한 줄 — 다시 누르면 줄이 걷힌다")
    func stopFailureKeepsSession() async {
        let h = await harness(meWorking: true)
        defer { h.tearDown() }
        let me = h.model.me
        #expect(h.store.isMyWorkOpen && me.signOutAsksAboutWork, "기준선: 근무 중이면 묻는다")
        h.server.override("rpc.work_phone_stop", .networkFailure())
        await me.signOut(endingWork: true)
        await h.settle()
        #expect(!h.requests("rpc.work_phone_stop").isEmpty, "기준선: 근무 종료를 보내 봤다")
        #expect(h.model.session.isSignedIn, "근무가 열린 채 로그아웃했다")
        #expect(h.requests("auth.logout").isEmpty)
        #expect(me.signOutNotice == MeText.signOutWorkStopFailed && !me.isSigningOut)
        // 연결이 돌아와 다시 누르면 줄을 걷고 끝까지 간다.
        h.server.override("rpc.team_status_board", .json(Fixture.boardJSON(meWorking: false)))
        h.server.override("rpc.work_phone_stop", Fixture.stopped)
        await me.signOut(endingWork: true)
        await h.settle()
        #expect(!h.model.session.isSignedIn && me.signOutNotice == nil)
    }

    @Test("근무 안 함이면 묻지 않는다(예전 두 갈래)")
    func notWorkingKeepsTwoWay() async {
        let h = await harness(meWorking: false)
        defer { h.tearDown() }
        #expect(!h.store.isMyWorkOpen && !h.model.me.signOutAsksAboutWork)
    }

    @Test("화면 — 설정 · 로그인한 기기가 같은 시트 · 근무 중이면 세 갈래(위험 · 틴트 · 취소) · 멈춘 줄은 로그아웃 줄 아래")
    func viewContracts() throws {
        func code(_ path: String) throws -> String { try IntegrationContractTests.code("Sources/CheckMobileKit/" + path) }
        let settings = try code("Me/MeSettingsView.swift")
        let confirm = try GamesChessSpectateTests.block(of: "struct MeSignOutConfirm: View", in: settings).filter { !$0.isWhitespace }
        #expect(confirm.contains("ifstore.signOutAsksAboutWork{AingConfirmSheet(title:MeText.signOutConfirmTitle,message:MeText.signOutWorkingMessage,confirmTitle:MeText.signOutEndingWork"))
        #expect(confirm.contains("secondaryTitle:MeText.signOutKeepingWork"))
        #expect(confirm.contains("awaitstore.signOut(endingWork:true)") && confirm.contains("onSecondary:{dismiss()Task{awaitstore.signOut()}}"))
        #expect(try code("Me/MeSignedInDevicesView.swift").contains("MeSignOutConfirm(store: store, cancelTitle: SignedInDeviceText.cancel)"))
        // 같은 부품: 둘째 단추는 확인과 취소 사이 · 틴트(새 부품 · 새 색 없음).
        let sheet = try GamesChessSpectateTests.block(of: "package struct AingConfirmSheet: View", in: try code("Components/SheetChrome.swift"))
        let confirmAt = try #require(sheet.range(of: "AingButton(confirmTitle")?.lowerBound)
        let secondaryAt = try #require(sheet.range(of: "AingButton(secondaryTitle, kind: .tinted")?.lowerBound)
        let cancelAt = try #require(sheet.range(of: "AingButton(cancelTitle, kind: .gray")?.lowerBound)
        #expect(confirmAt < secondaryAt && secondaryAt < cancelAt)
        let account = settings.filter { !$0.isWhitespace }
        let rowAt = try #require(account.range(of: "Text(store.isSigningOut?MeText.signingOut:MeText.signOut)")?.lowerBound)
        let noticeAt = try #require(account.range(of: "ifletnotice=store.signOutNotice{")?.lowerBound)
        #expect(rowAt < noticeAt, "멈춘 줄이 로그아웃 줄 아래가 아니다")
    }
}
