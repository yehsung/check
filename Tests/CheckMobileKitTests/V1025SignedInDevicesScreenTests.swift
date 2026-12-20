import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · A45 화면〕 설정 '로그인한 기기 · N대' 줄 · 기기 화면(동작은 V1025SignedInDevicesTests — 여기는 자리 · 갈래만).
@MainActor
@Suite("1.0.25 A45 로그인한 기기 화면")
struct V1025SignedInDevicesScreenTests {
    private static func code(_ path: String) throws -> String {
        try IntegrationContractTests.code("Sources/CheckMobileKit/" + path)
    }

    @Test("설정 줄: 목록을 받은 뒤에만 · 이메일 아래 · 로그아웃 위 · 누르면 기기 화면")
    func settingsRow() throws {
        let settings = try Self.code("Me/MeSettingsView.swift")
        let account = try GamesChessSpectateTests.block(of: "private var accountSection: some View", in: settings)
        let emailAt = try #require(account.range(of: "Text(email)")?.lowerBound)
        let rowAt = try #require(account.range(of: "if let count = store.signedInDevicesCountText")?.lowerBound)
        let signOutAt = try #require(account.range(of: "confirmingSignOut = true")?.lowerBound)
        #expect(emailAt < rowAt && rowAt < signOutAt)
        #expect(account.contains("store.context.router.push(MeDestination.signedInDevices, on: .me)"))
        let tab = try Self.code("Me/MeTab.swift")
        #expect(tab.contains("case .signedInDevices: MeSignedInDevicesView(store: store)"))
    }

    @Test("기기 화면: 열 때 한 번 읽기 · 이 기기는 [로그아웃](서버 빼기 없음) · 다른 기기는 확인 시트 뒤 [빼기] · 한 번에 하나")
    func screen() throws {
        let view = try Self.code("Me/MeSignedInDevicesView.swift")
        #expect(view.contains(".onAppear { store.signedInDevicesDidAppear() }"))
        let remove = try GamesChessSpectateTests.block(of: ".sheet(item: $pendingRemove)", in: view)
        #expect(remove.contains("SignedInDeviceRules.confirmBody(device)") && remove.contains("await store.removeSignedInDevice(device)"))
        #expect(!remove.contains("destructive: false"), "빼기가 위험 단추가 아니다")
        let signOut = try GamesChessSpectateTests.block(of: ".sheet(isPresented: $confirmingSignOut)", in: view)
        // 〔1.0.27 · 9번〕 설정과 같은 확인 시트(`MeSignOutConfirm` — 근무 중이면 세 갈래). 시트 몸은 설정 파일에 한 벌.
        #expect(signOut.contains("MeSignOutConfirm(store: store, cancelTitle: SignedInDeviceText.cancel)") && !signOut.contains("removeSignedInDevice"),
                "이 기기 로그아웃이 설정과 같은 확인을 지나지 않는다")
        let confirm = try GamesChessSpectateTests.block(of: "struct MeSignOutConfirm: View", in: try Self.code("Me/MeSettingsView.swift"))
        #expect(confirm.contains("await store.signOut()") && !confirm.contains("removeSignedInDevice"), "이 기기 로그아웃이 서버 빼기를 불렀다")
        let row = try GamesChessSpectateTests.block(of: "private func row(_ device: SignedInDevice, isLast: Bool)", in: view)
        #expect(row.contains("if device.isCurrent {") && row.contains(".disabled(store.removingDeviceID != nil || store.isSigningOut)"))
        #expect(!view.contains("colorScheme"), "두 모드가 다른 구성이 됐다(#r_HxsSbcUerv2o)")
    }
}
