@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 폰 1.0.26 — 받은 확성기 배너 ···(신고 · 차단). 결재 #d_UMZl7FceLmbN('지난 확성기' 목록을 빼며 그 줄 ··· 의 신고 · 차단을 배너로) ·
// 대표 #d_XUlH4NKXHOvx "배너 ··· 는 신고 · 차단 두 줄만(세 기기 모두)" · 명세 모바일 디자인 megaphone-report-1212/SPEC.md §3 · §9 · §12.
// 뷰는 iOS 전용이라 맥 스위트가 못 그린다 — 소스 계약(주석을 걷고)과 앱 모델 흐름을 실제로 돌려 잰다.
@MainActor
@Suite("폰 1.0.26 — 받은 확성기 배너 ··· (신고 · 차단)", .serialized)
struct V1026MegaphoneBannerReportTests {
    nonisolated static let overlayPath = "Sources/CheckMobileKit/Messages/MegaphoneBannerOverlay.swift"
    nonisolated static let menuPath = "Sources/CheckMobileKit/Messages/MegaphoneBannerMenu.swift"
    nonisolated static let sheetPath = "Sources/CheckMobileKit/Messages/MessagesMegaphoneSheet.swift"
    nonisolated static let peer = MegaphoneBannerPhoneTests.peerMega
    nonisolated static let other = "p-other"

    static func squashed(_ code: String) -> String { code.filter { !$0.isWhitespace } }

    static func harness() async -> MessagesHarness {
        let h = await MessagesHarness.make { server in
            server.override("megaphone_inbox") { _ in .json("[]") }
            server.override("message_unread_summary_v2") { _ in .json(MessagesStubServer.summary([])) }
            server.override("block_user") { _ in .json("null") }
        }
        await MegaphoneBannerPhoneTests.settleBanner(h)
        return h
    }

    // MARK: 짝 — 문만 빠진 판을 막는다

    // 없으면: 작성 시트의 '지난 확성기 ›' 문만 빠지고 배너 ··· 가 없는 판(일반 그룹원이 받은 확성기를 글째 신고할 길이 없음)이 초록.
    @Test("짝: 작성 시트에 '지난 확성기 ›' 문이 없다 ∧ 받은 배너 파일에 신고 시트 · 차단 확인이 있다 — 하나만 들어가면 빨강")
    func pairDoorRemovedAndBannerReportPresent() throws {
        let sheet = Self.squashed(try IntegrationContractTests.code(Self.sheetPath))
        let overlay = Self.squashed(try IntegrationContractTests.code(Self.overlayPath))
        let doorGone = !sheet.contains("MessagesMegaphoneFeedView") && !sheet.contains("MegaphoneFeedText.entryLink")
        let bannerReports = overlay.contains("MessagesReportSheet(") && overlay.contains("MessagesBlockConfirmSheet(")
            && overlay.contains("model.pickBannerAction(opened:") && overlay.contains("MegaphoneBannerMenuButton(")
        #expect(doorGone && bannerReports, "문만 빠졌거나(배너 ··· 없음) 배너 ··· 만 있고 문이 남았다 — doorGone=\(doorGone) bannerReports=\(bannerReports)")
    }

    // MARK: 소스 계약

    @Test("배너 소스: ··· 는 ✕ 왼쪽 같은 원(사이 14) · 항목이 비면 안 그림 · 메뉴 순서 고정 · 열림/닫힘 → 그 배너 붙들기 · 시트는 카드 밖 · 차단은 확인 시트 한 곳")
    func bannerSourceContract() throws {
        let raw = try IntegrationContractTests.code(Self.overlayPath)
        let overlay = Self.squashed(raw)
        #expect(overlay.contains("HStack(spacing:MegaphoneBannerPhoneRules.menuToCloseSpacing){if!menuItems.isEmpty{MegaphoneBannerMenuButton(")
                && overlay.contains("MegaphoneBannerCloseButton(action:onClose)}"), "··· 가 ✕ 바로 왼쪽이 아니다")
        #expect(overlay.contains("menuItems:model.bannerMenuItems(for:banner)"))
        #expect(overlay.contains("onMenu:{openinstore.holdForMenu(open,megaphoneID:banner.megaphoneID)}"), "메뉴가 그 배너의 시계를 안 붙든다")
        let menu = Self.squashed(try IntegrationContractTests.code(Self.menuPath))
        #expect(menu.contains("button.preferredMenuElementOrder=.fixed") && menu.contains("button.showsMenuAsPrimaryAction=true"))
        #expect(menu.contains("willDisplayMenuFor") && menu.contains("onMenu?(true)") && menu.contains("willEndFor") && menu.contains("onMenu?(false)"))
        #expect(menu.contains("attributes:action==.block?.destructive:[]"), "차단하기가 빨강이 아니다")
        #expect(menu.contains(".frame(width:30,height:30).background(Circle().fill(MobileTheme.fill))"), "··· 원이 ✕ 원과 같은 30 이 아니다")
        #expect(menu.contains(".accessibilityHidden(true)") && menu.contains("MegaphoneBannerPhoneText.menuAccessibilityLabel(name:name)"))
        // 결과 한 줄: 규칙 값으로 자리 · 시간 · 보이스오버 바로 읽기 · 누르면 닫힘.
        #expect(menu.contains(".padding(.bottom,MegaphoneBannerPhoneRules.resultToastBottomInset)")
                && menu.contains("MegaphoneBannerPhoneRules.resultToastSeconds(isTwoLines:") && menu.contains("AccessibilityNotification.Announcement(text).post()")
                && menu.contains("messages.clearBannerActionNotice(text)"))
        // 시트는 카드가 아니라 늘 붙어 있는 오버레이에서(카드에 달면 카드가 빠지며 시트도 닫힌다).
        let card = try GamesChessSpectateTests.block(of: "private struct MegaphoneBannerCard: View", in: raw)
        #expect(!card.contains(".sheet("), "시트가 카드에 달렸다")
        #expect(overlay.contains(".sheet(item:$reportFor)") && overlay.contains(".sheet(item:$blockFor)"))
        #expect(overlay.contains("messageBody:target.messageID==nil?nil:target.body"), "메시지 id 없이 본문을 실었다(사람 신고로 접혀야 한다)")
        #expect(overlay.contains("model.bannerReportSent(target,blocked:blocked)"))
        #expect(overlay.components(separatedBy: "blockPeer(").count - 1 == 1
                && overlay.contains("onConfirm:{blockFor=nilmodel.messages.blockPeer(target.peerID){failureinmodel.bannerBlockFinished(target,failureNotice:failure)}}"),
                "배너의 차단이 확인 시트 한 곳을 지나지 않는다")
        let root = Self.squashed(try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileRootView.swift"))
        #expect(root.contains(".overlay(alignment:.bottom){MegaphoneBannerResultOverlay(messages:model.messages)}"), "결과 한 줄이 뿌리에 없다")
        // 알림을 **누른** 갈래만 reopen.
        let push = Self.squashed(try IntegrationContractTests.code("Sources/CheckMobileKit/Push/PushCoordinator.swift"))
        #expect(push.components(separatedBy: "reopen:true").count - 1 == 1
                && push.contains("presentMegaphone(banner,megaphoneID:megaphoneID,payload:payload,alert:alert,reopen:true)refreshStores(for:payload)return"))
        #expect(push.contains("createdAt:alert?.deliveredAt,reopen:reopen"))
        let adapter = Self.squashed(try IntegrationContractTests.code("Sources/CheckMobileKit/Push/PushNotificationCenterAdapter.swift"))
        #expect(adapter.contains("deliveredAt:response.notification.date"))
    }

    @Test("값: ··· · ✕ 사이 14 · 결과 한 줄 탭 막대 위 12(세이프에어리어에서 62) · 3초(두 줄 4초) · 읽는 이름 '{이름} 신고 · 차단' · 두 줄 글 · 기호")
    func values() {
        #expect(MegaphoneBannerPhoneRules.menuToCloseSpacing == 14)
        #expect(MegaphoneBannerPhoneRules.resultToastBottomInset == 62)
        #expect(MegaphoneBannerPhoneRules.resultToastSeconds(isTwoLines: false) == 3 && MegaphoneBannerPhoneRules.resultToastSeconds(isTwoLines: true) == 4)
        #expect(!MegaphoneBannerPhoneRules.resultToastIsTwoLines(height: 44) && MegaphoneBannerPhoneRules.resultToastIsTwoLines(height: 64))
        #expect(MegaphoneBannerPhoneText.menuAccessibilityLabel(name: "하늘") == "하늘 신고 · 차단")
        #expect(MegaphoneBannerAction.allCases.map(MegaphoneBannerPhoneText.menuTitle) == ["신고하기", "차단하기"])
        #expect(MegaphoneBannerAction.allCases.map(MegaphoneBannerPhoneText.menuSymbol) == ["exclamationmark.bubble", "nosign"])
    }

    // 12-12 모바일 디자인: 결과 한 줄 성공 기호는 두 폰 모두 checkmark.circle.fill(accent) — 앱의 다른 체크(시트 고르기 · 게임)와 같게.
    @Test("결과 한 줄 기호: 성공은 checkmark.circle.fill · 속 빈 checkmark.circle 아님")
    func resultToastSuccessSymbolIsFilled() throws {
        let menu = Self.squashed(try IntegrationContractTests.code(Self.menuPath))
        #expect(menu.contains("\"checkmark.circle.fill\""), "성공 기호가 채운 체크가 아니다")
        #expect(!menu.contains("\"checkmark.circle\""), "속 빈 체크가 남았다")
    }

    // MARK: 흐름 — 앱 모델

    // 없으면: 고른 뒤에도 배너가 남아 시트를 닫는 순간 같은 배너가 또 뜨거나, 신고에 메시지 id · 본문이 안 실리는 결함이 초록.
    @Test("고르기: 남의 배너는 [신고, 차단] · 내 배너는 [] · 고르면 그 배너가 먼저 닫히고 대상(보낸 사람 · 메시지 id · 본문)이 남는다")
    func pickClosesBannerAndKeepsTarget() async {
        let h = await Self.harness()
        defer { h.tearDown() }
        let store = h.model.megaphoneBanner
        store.presentFromPush(megaphoneID: "mgR", senderName: "확성기님", body: "📢 오늘 6시 저녁", senderID: Self.peer, messageID: "m-r")
        guard let banner = store.current else { Issue.record("배너가 안 떴다"); return }
        #expect(h.model.bannerMenuItems(for: banner) == [.report, .block])
        let target = h.model.pickBannerAction(opened: banner)
        #expect(store.current == nil, "고른 뒤에도 배너가 떠 있다")
        #expect(target == MegaphoneBannerTarget(megaphoneID: "mgR", peerID: Self.peer, peerName: "확성기님", messageID: "m-r", body: "오늘 6시 저녁"))
        #expect(store.hasSeen(megaphoneID: "mgR"))

        await h.settle()
        store.dismissCurrent()
        store.presentOwn(body: "내가 보낸 것", senderName: "나")
        _ = await baseWaitUntil { store.current?.isOwn == true }
        if let own = store.current { #expect(h.model.bannerMenuItems(for: own).isEmpty, "내 배너에 ··· 가 선다") }
    }

    // 없으면: 메뉴를 연 뒤 다음 장으로 바뀐 채 고르면 다른 사람이 신고 · 차단되는 결함이 초록(SPEC §12-3).
    @Test("고르기: 메뉴를 연 뒤 지금 배너가 다른 장으로 바뀌었으면 대상 = 연 배너 · 바뀐 배너는 그대로")
    func pickUsesOpenedBannerNotCurrent() async {
        let h = await Self.harness()
        defer { h.tearDown() }
        let store = h.model.megaphoneBanner
        store.presentFromPush(megaphoneID: "mgA", senderName: "앞사람", body: "📢 첫 글", senderID: Self.peer, messageID: "m-a")
        guard let opened = store.current else { Issue.record("배너가 안 떴다"); return }
        store.dismissCurrent()
        store.presentFromPush(megaphoneID: "mgB", senderName: "뒷사람", body: "📢 둘째 글", senderID: Self.other, messageID: "m-b")
        _ = await baseWaitUntil { store.current?.megaphoneID == "mgB" }
        #expect(store.current?.megaphoneID == "mgB")
        let target = h.model.pickBannerAction(opened: opened)
        #expect(target?.peerID == Self.peer && target?.messageID == "m-a", "바뀐 장의 사람을 대상으로 읽었다")
        #expect(store.current?.megaphoneID == "mgB", "다른 사람의 배너를 닫았다")
    }

    // 없으면: 신고하며 차단 · 차단한 뒤에도 그 사람의 기다리던 배너가 또 뜨거나, 결과 한 줄이 메시지 탭에만(또는 두 번) 서는 결함이 초록.
    @Test("결과: 신고(+차단) → 뿌리 한 줄 · 메시지 탭 한 줄은 비움 · 그 사람 남은 배너 빠짐 / 차단 성공 → '○○ 님을 차단했어요' · 남은 배너 빠짐 · 기준선: 다른 사람 것은 남음")
    func resultsDropSenderAndShowRootNotice() async {
        let h = await Self.harness()
        defer { h.tearDown() }
        let store = h.model.megaphoneBanner
        store.presentFromPush(megaphoneID: "mg1", senderName: "확성기님", body: "📢 하나", senderID: Self.peer, messageID: "m-1")
        guard let first = store.current, let target = h.model.pickBannerAction(opened: first) else { Issue.record("대상이 없다"); return }
        // 그 사람의 다음 확성기와 다른 사람 것이 줄에서 기다린다(시트가 떠 미룬 상태).
        store.isBannerDeferred = { true }
        store.presentFromPush(megaphoneID: "mg2", senderName: "확성기님", body: "📢 둘", senderID: Self.peer.uppercased())
        store.presentFromPush(megaphoneID: "mg3", senderName: "남", body: "📢 셋", senderID: Self.other)
        #expect(Set(store.queue.map(\.megaphoneID)) == ["mg2", "mg3"])
        h.store.noteProfileReported("앞 한 줄")   // 메시지 탭 한 줄이 서 있던 상태(기준선)
        h.model.bannerReportSent(target, blocked: true)
        #expect(store.queue.map(\.megaphoneID) == ["mg3"], "신고하며 차단한 사람의 배너가 줄에 남았다")
        #expect(h.store.bannerActionNotice == BlockReportText.reportSentNotice && !h.store.bannerActionNoticeIsError)
        #expect(h.store.blockNotice == nil, "같은 결과가 메시지 탭 한 줄에도 남았다")

        h.store.clearBannerActionNotice(BlockReportText.reportSentNotice)
        #expect(h.store.bannerActionNotice == nil)
        h.store.blockPeer(Self.other) { failure in h.model.bannerBlockFinished(
            MegaphoneBannerTarget(megaphoneID: "mg3", peerID: Self.other, peerName: "남", messageID: nil, body: "셋"), failureNotice: failure) }
        _ = await baseWaitUntil { h.store.bannerActionNotice != nil }
        #expect(h.store.bannerActionNotice == BlockReportText.blockedNotice("남") && h.count("block_user") == 1)
        #expect(store.queue.isEmpty, "차단한 사람의 배너가 줄에 남았다")
        #expect(h.store.blockNotice == nil)
    }

    @Test("차단 실패 → 뿌리 한 줄에 이유(빨강) · 메시지 탭 한 줄은 안 섬 · 숨김은 되돌림 · 기준선: onFinish 없이 부르면 지금처럼 메시지 탭 한 줄")
    func blockFailureGoesToRootNotice() async {
        let h = await MessagesHarness.make { server in
            server.override("megaphone_inbox") { _ in .json("[]") }
            server.override("block_user") { _ in .json(#"{"message":"boom"}"#, status: 500) }
        }
        defer { h.tearDown() }
        await MegaphoneBannerPhoneTests.settleBanner(h)
        let target = MegaphoneBannerTarget(megaphoneID: "mgF", peerID: Self.peer, peerName: "확성기님", messageID: nil, body: "x")
        h.store.blockPeer(Self.peer) { failure in h.model.bannerBlockFinished(target, failureNotice: failure) }
        _ = await baseWaitUntil { h.store.blockingPeerID == nil && h.store.bannerActionNotice != nil }
        #expect(h.store.bannerActionNoticeIsError && h.store.bannerActionNotice?.hasPrefix("차단하") == true, "\(h.store.bannerActionNotice ?? "nil")")
        #expect(h.store.blockNotice == nil && !h.store.isHiddenByBlock(Self.peer))

        h.store.blockPeer(Self.peer)
        _ = await baseWaitUntil { h.store.blockingPeerID == nil && h.store.blockNotice != nil }
        #expect(h.store.blockNotice != nil && h.store.blockNoticeIsError, "기준선: 다른 화면의 차단 실패는 지금처럼 메시지 탭 한 줄")
    }

    // 없으면: 시스템 메뉴 그릇을 1초 모달 탐지가 시트로 재어, 메뉴를 연 채 배너가 내려가는 결함이 초록.
    @Test("미룸: 메뉴가 붙든 동안은 모달 탐지를 안 본다 · 기준선: 붙들기 없으면 모달이 배너를 내린다")
    func menuHoldIgnoresModalProbe() async {
        let h = await Self.harness()
        defer { h.tearDown() }
        let store = h.model.megaphoneBanner
        let modal = MegaphoneModalSwitch()
        h.model.megaphoneModalProbe = { modal.on }
        store.presentFromPush(megaphoneID: "mgH", senderName: "확성기님", body: "📢 붙들기", senderID: Self.peer)
        #expect(store.current?.megaphoneID == "mgH")
        store.holdForMenu(true, megaphoneID: "mgH")
        modal.on = true
        h.model.syncMegaphoneBannerDeferral()
        #expect(store.current?.megaphoneID == "mgH", "메뉴를 연 채 배너가 내려갔다")
        store.holdForMenu(false, megaphoneID: "mgH")
        h.model.syncMegaphoneBannerDeferral()
        #expect(store.current == nil, "기준선: 붙들기가 풀리면 떠 있는 시트가 배너를 내린다")
    }

    // 없으면: 앱을 열어 이미 본 확성기 알림을 나중에 누르면 아무 일도 없어 그 글을 신고할 곳이 없는 결함이 초록(SPEC §12-1).
    @Test("알림을 누르면 본 확성기도 다시 뜬다 · 기준선: 앱 앞 푸시는 본 것이면 안 뜬다 · 차단한 사람 · 24시간 지난 알림은 눌러도 안 뜬다")
    func tappedNotificationReopensSeenMegaphone() async throws {
        let h = await Self.harness()
        defer { h.tearDown() }
        let store = h.model.megaphoneBanner
        let payload = try #require(PushPayload(json: MegaphoneBannerPhoneTests.megaphonePushJSON(megaphoneID: "mgp")))
        let alert = PushAlert(title: "확성기님", body: "📢 다 같이 오목!")
        await h.model.push.handleResponse(payload, action: .open, alert: alert)
        #expect(store.current?.megaphoneID == "mgp")
        store.dismissCurrent()
        await h.settle()
        _ = await baseWaitUntil { store.current == nil }
        #expect(store.hasSeen(megaphoneID: "mgp"))

        _ = h.model.push.presentation(for: payload, alert: alert)
        #expect(store.current == nil && store.queue.isEmpty, "기준선: 앱 앞 푸시는 본 것을 다시 안 띄운다")
        await h.model.push.handleResponse(payload, action: .open, alert: alert)
        _ = await baseWaitUntil { store.current?.megaphoneID == "mgp" }
        #expect(store.current?.megaphoneID == "mgp", "알림을 눌렀는데 본 확성기가 안 뜬다")
        store.dismissCurrent()
        await h.settle()

        let old = PushAlert(title: "확성기님", body: "📢 다 같이 오목!",
                            deliveredAt: h.model.context.clock.now().addingTimeInterval(-25 * 3_600))
        await h.model.push.handleResponse(payload, action: .open, alert: old)
        #expect(store.current == nil && store.queue.isEmpty, "24시간 지난 알림인데 다시 띄웠다")

        h.store.blockPeer(MegaphoneBannerPhoneTests.peerMega)
        await h.model.push.handleResponse(payload, action: .open, alert: alert)
        #expect(store.current == nil && store.queue.isEmpty, "차단한 사람의 확성기를 다시 띄웠다")
    }
}
