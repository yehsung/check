import Foundation
import Testing
@testable import CheckMobileKit

/// 〔B5 · 새 디자인 동작 바뀜 — 대표 #d_4ipI2nzxoLHP · #d_UZXsEuAZkARC · COMPONENTS C20〕 가운데 확인 창(`.alert` · `.confirmationDialog`)을
/// 단계마다 아래 확인 시트(`AingConfirmSheet`)로 바꾼다 — 고르는 것 · 결과 · 문구는 그대로, 창만. 안드로이드 735c367e(`CenterDialogsLeftStructureTest`)와
/// 같은 생각: '아직 남은 곳'을 정확히 적는다 — 바꾼 화면에 가운데 창이 다시 생기면 빨강 · 다음 단계에서 바꾸면 목록에서 뺀다.
/// 화면은 `#if os(iOS)` 라 맥 스위트가 못 그린다 — 소스 계약(주석 걷고)으로 잰다.
@MainActor
@Suite("새 디자인 B5 — 확인 창은 아래 확인 시트")
struct V1025DesignConfirmSheetTests {
    @Test("남은 시스템 가운데 창은 손대지 않는 윷 · 줄다리기뿐 — 나머지는 아래 시트, 기권은 판 위 가운데 상자(AingCenterConfirm)")
    func onlyLaterStagesKeepCenterDialogs() throws {
        let left = [
            // 〔1.0.25 출시 전 · 대표 12-12〕 언덕 1:1 기권도 판 위 가운데 상자(`AingCenterConfirm`)로 옮겨 목록에서 뺐다.
            // 대표 12-09: 1.0.25 의 윷 · 줄다리기 코드는 손대지 않는다.
            "Sources/CheckMobileKit/Games/GamesTugMatch.swift",
            "Sources/CheckMobileKit/Games/GamesYutScreen.swift",
        ].sorted()
        let found = try IntegrationContractTests.files(containing: [".alert(", ".confirmationDialog("], under: "Sources/CheckMobileKit")
        #expect(found == left, "가운데 확인 창이 남은 곳: \(found)")
    }

    @Test("바꾼 자리 — 위험한 확인(근무 종료 · 나가기 · 해산 · 내보내기 · 넘기기)은 빨강, 사기 · 교환 · 공개 · 차단 풀기는 주 단추")
    func sitesAndTone() throws {
        func code(_ path: String) throws -> String { try IntegrationContractTests.code("Sources/CheckMobileKit/" + path) }
        func sheet(_ marker: String, in source: String) throws -> String { try GamesChessSpectateTests.block(of: marker, in: source) }

        let now = try code("Now/NowTab.swift")
        let stop = try sheet(".sheet(isPresented: $isConfirmingStop)", in: now)
        #expect(stop.contains("AingConfirmSheet(") && stop.contains("title: NowText.workStopConfirmTitle") && stop.contains("cancelTitle: NowText.close"))
        #expect(stop.contains("await store.clockOut()") && !stop.contains("destructive: false"), "근무 종료가 위험 단추가 아니다")

        let shop = try sheet(".sheet(isPresented: $confirming)", in: try code("Me/MeCharacterViews.swift"))
        #expect(shop.contains("confirmTitle: MeText.buyAction") && shop.contains("destructive: false") && shop.contains("store.confirmPurchase()"))
        let skin = try sheet(".sheet(isPresented: Binding(get: { buying != nil }, set: { if !$0 { buying = nil } }))", in: try code("Me/MeOmokSkinViews.swift"))
        #expect(skin.contains("confirmTitle: MeText.buyAction") && skin.contains("destructive: false") && skin.contains("store.buyOmokSkin(skin)"))
        let exchange = try sheet(".sheet(isPresented: confirmingBinding)", in: try code("Me/MeGachaViews.swift"))
        #expect(exchange.contains("confirmTitle: MeText.exchangeAction") && exchange.contains("destructive: false")
                && exchange.contains("store.exchangeShards(for: row.characterID)"))
        let avatar = try sheet(".sheet(isPresented: $confirmingAvatarRemoval)", in: try code("Me/MeProfileView.swift"))
        #expect(avatar.contains("await store.removeAvatar()") && !avatar.contains("destructive: false"))

        let group = try code("Groups/GroupHomeViews.swift")
        #expect(!(try sheet(".sheet(isPresented: $showsDisband)", in: group)).contains("destructive: false"), "해산이 위험 단추가 아니다")
        // 〔1.0.25 · 만들 때 사진 필수 §4〕 그룹 사진 [지우기] 확인은 없어졌다.
        #expect(!group.contains("showsRemovePhoto") && !group.contains("removeGroupPhoto"))
        #expect(try sheet(".sheet(isPresented: $showsVisibility)", in: group).contains("destructive: false"), "공개 바꾸기가 빨강이다")
        let leave = try sheet(".sheet(isPresented: $showsLeave)", in: group)
        #expect(leave.contains("destructive: leave.destructive") && leave.contains("leave.action()"))
        let rule = try sheet("private func leaveConfirm(_ card: GroupCardState)", in: group)
        #expect(rule.contains("return (GroupsText.transferOwner, false,") && rule.contains("return (GroupsText.leaveButton, true,"),
                "나가기 갈래: 넘겨야 하면 주 단추(고르기로) · 나가기는 빨강")
        let kick = try sheet(".sheet(isPresented: Binding(get: { pendingKick != nil }, set: { if !$0 { pendingKick = nil } }))", in: group)
        #expect(kick.contains("confirmTitle: GroupsText.kick") && !kick.contains("destructive: false") && kick.contains(".kick)"))
        let transfer = try sheet(".sheet(isPresented: Binding(get: { pendingTransfer != nil }, set: { if !$0 { pendingTransfer = nil } }))", in: group)
        #expect(transfer.contains("confirmTitle: GroupsText.transferButton") && !transfer.contains("destructive: false") && transfer.contains(".transferOwner)"))

        let profile = try sheet(".sheet(isPresented: $confirmsUnblock)", in: try code("Groups/GroupPersonSheet.swift"))
        #expect(profile.contains("confirmTitle: BlockReportText.unblockConfirm") && profile.contains("destructive: false"))
    }

    @Test("시트 한 벌 — 제목(머리) → 설명 → 확인(위험 = destructive, 아니면 주 단추) → 취소(.gray) · 불투명 면 · 위 모서리 24 · 높이는 내용만큼")
    func sheetShape() throws {
        let chrome = try IntegrationContractTests.code("Sources/CheckMobileKit/Components/SheetChrome.swift")
        let body = try GamesChessSpectateTests.block(of: "package struct AingConfirmSheet: View", in: chrome)
        let order = ["Text(title)", ".accessibilityAddTraits(.isHeader)", "Text(message)", "AingButton(confirmTitle", "AingButton(cancelTitle, kind: .gray"]
            .map { body.range(of: $0)?.lowerBound }
        #expect(order.allSatisfy { $0 != nil }, "확인 시트 조각이 빠졌다")
        #expect(zip(order, order.dropFirst()).allSatisfy { $0.0! < $0.1! }, "읽는 차례가 제목 → 설명 → 확인 → 취소가 아니다")
        #expect(body.contains("kind: destructive ? .destructive : .filled") && body.contains("destructive: Bool = true"))
        #expect(body.contains(".presentationBackground(MobileTheme.surface)") && body.contains(".presentationCornerRadius(MobileTheme.radiusCard)")
                && body.contains(".presentationDetents([.height(measured)])"))
    }

    @Test("§10 바꾼 자리 — 로그아웃 · 알까기 · 1:1 길건너 기권 · 마작 나가기 · 확성기 가리기 = 빨강, 그룹 대화 다시 보이기 = 주 단추, 큐브 나가기 = 단추로만 닫힘")
    func stage10Sites() throws {
        func code(_ path: String) throws -> String { try IntegrationContractTests.code("Sources/CheckMobileKit/" + path) }
        func sheet(_ marker: String, in source: String) throws -> String { try GamesChessSpectateTests.block(of: marker, in: source) }

        // 〔1.0.27 · 9번〕 로그아웃 시트는 `MeSignOutConfirm` 한 벌(근무 중이면 세 갈래 · 아니면 예전 두 갈래 그대로).
        #expect(try sheet(".sheet(isPresented: $confirmingSignOut)", in: try code("Me/MeSettingsView.swift")).contains("MeSignOutConfirm(store: store"))
        let signOut = try sheet("struct MeSignOutConfirm: View", in: try code("Me/MeSettingsView.swift"))
        #expect(signOut.contains("AingConfirmSheet(") && signOut.contains("confirmTitle: MeText.signOut") && signOut.contains("await store.signOut()")
                && !signOut.contains("destructive: false"))
        // 〔1.0.25 출시 전 · 대표 12-12〕 알까기 · 1:1 길건너 기권은 판 위 가운데 상자(문구 · 결과 그대로).
        let alkkagi = try sheet(".aingCenterConfirm(isPresented: $confirmingResign)", in: try code("Games/GamesAlkkagiMatch.swift"))
        #expect(alkkagi.contains("AingCenterConfirm(") && alkkagi.contains("confirmTitle: AlkkagiPhoneText.confirmResign")
                && alkkagi.contains("await alkkagi.resign()") && !alkkagi.contains("destructive: false"))
        let crossy = try sheet(".aingCenterConfirm(isPresented: $confirmingResign)", in: try code("Games/GamesCrossyDuelMatch.swift"))
        #expect(crossy.contains("AingCenterConfirm(") && crossy.contains("confirmTitle: CrossyDuelPhoneText.confirmResign")
                && crossy.contains("await duel.resign()") && !crossy.contains("destructive: false"))
        let mahjong = try sheet(".sheet(isPresented: $confirmingLeave)", in: try code("Games/GamesMahjongTable.swift"))
        #expect(mahjong.contains("message: GamesMahjongPhoneText.leaveDetail") && mahjong.contains("leave()"))
        let megaphone = try sheet(".sheet(item: $hideTarget)", in: try code("Messages/MessagesMegaphoneFeedView.swift"))
        #expect(megaphone.contains("store.hideGroupMegaphone(item)") && !megaphone.contains("destructive: false"))
        let groupChat = try sheet(".sheet(item: $hideTarget)", in: try code("Groups/GroupChatViews.swift"))
        #expect(groupChat.contains("destructive: target.hiding") && groupChat.contains("hidden: target.hiding"))
        let rummy = try sheet(".sheet(isPresented: exitPromptBinding)", in: try code("Games/GamesRummyScreen.swift"))
        #expect(rummy.contains("onConfirm: { confirmExit(asked) }") && rummy.contains("onCancel: { cancelExit() }")
                && rummy.contains(".interactiveDismissDisabled()"), "큐브 나가기 확인을 끌어 내리면 스토어 쪽 확인이 남는다")
    }
}
