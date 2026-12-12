@testable import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

// 폰 1.0.19 — 지난 확성기(맥 0.3.86 과 같은 코어 스토어 `MegaphoneFeedStore` · 대표 #d_xygj8oZRFlfH 4번 메시지 묶음).
@MainActor
@Suite("폰 1.0.19 — 지난 확성기", .serialized)
struct V1019MegaphoneFeedTests {
    private static func item(_ id: String, sender: String?, own: Bool = false, recipients: Int? = 46) -> MegaphoneFeedItem {
        MegaphoneFeedItem(megaphoneID: id, senderID: sender, senderName: "보낸이", body: "📢 아닌 본문",
                          recipients: recipients, createdAt: Date(timeIntervalSince1970: 1_800_000_000), isOwn: own)
    }

    @Test("줄 규칙: 남의 글만 신고 · 차단(내 글 · 서버가 is_mine 을 틀려도 내 id · 보낸 사람 모름은 없음) · 시각 · 받은 사람 수")
    func rules() {
        #expect(MessagesMegaphoneFeedRules.actionTarget(for: Self.item("m1", sender: "peer-a"), me: "me")?.peerID == "peer-a")
        #expect(MessagesMegaphoneFeedRules.actionTarget(for: Self.item("m2", sender: "me", own: true), me: "me") == nil)
        #expect(MessagesMegaphoneFeedRules.actionTarget(for: Self.item("m3", sender: "ME"), me: "me") == nil, "서버가 is_mine 을 틀려도 내 글이다")
        #expect(MessagesMegaphoneFeedRules.actionTarget(for: Self.item("m4", sender: nil), me: "me") == nil)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let time = MegaphoneFeedText.timeLabel(now, now: now)
        #expect(MessagesMegaphoneFeedRules.metaText(Self.item("m5", sender: "a"), now: now) == "\(time) · 46명에게")
        #expect(MessagesMegaphoneFeedRules.metaText(Self.item("m6", sender: "a", recipients: nil), now: now) == time)
    }

    @Test("스토어: 열면 첫 쪽(p_before_us null · p_limit 30) · 받은 줄 · 문 열림 · 로그아웃(reset)이 목록과 문을 비운다")
    func storeOpensFirstPage() async {
        let h = await MessagesHarness.make { server in
            server.override("megaphone_feed") { _ in
                .json(#"[{"megaphone_id":"11111111-1111-1111-1111-111111111111","sender_id":"peer-a","sender_display_name":"가나","body":"안녕하세요","recipients":46,"is_mine":false,"created_epoch_ms":1800000000000,"created_epoch_us":1800000000000000}]"#)
            }
        }
        defer { h.tearDown() }
        #expect(h.store.megaphoneFeed.isAvailable == nil, "열기 전엔 모름이다(아직 묻지 않았다)")
        await h.store.megaphoneFeed.open()?.value
        await h.settle()
        let bodies = h.bodies("megaphone_feed")
        #expect(bodies.count == 1)
        #expect(bodies.first?.contains("\"p_before_us\":null") == true && bodies.first?.contains("\"p_limit\":30") == true, "\(bodies)")
        #expect(h.store.visibleMegaphoneFeed.map(\.senderName) == ["가나"])
        #expect(h.store.megaphoneFeed.isAvailable == true && h.store.megaphoneFeed.hasLoaded)
        h.store.megaphoneFeed.close()
        h.store.reset()
        #expect(h.store.megaphoneFeed.items.isEmpty && h.store.megaphoneFeed.isAvailable == nil)
        h.expectNoForbiddenCalls()
    }

    @Test("문 닫힘: 서버에 함수가 없으면(404) 닫힘 · 페이지를 다시 열면 rearm 없이 다시 묻는다(1.0.26 — 작성 시트의 rearm 을 빼도 그룹 설정 길이 닫힘에 갇히지 않는다)")
    func doorClosedThenReopened() async {
        let h = await MessagesHarness.make { server in
            server.override("megaphone_feed") { _ in .json(#"{"code":"PGRST202","message":"Could not find the function public.megaphone_feed(p_before_us, p_limit) in the schema cache"}"#, status: 404) }
        }
        defer { h.tearDown() }
        await h.store.megaphoneFeed.open()?.value
        await h.settle()
        #expect(h.store.megaphoneFeed.isAvailable == false)
        h.store.megaphoneFeed.close()
        let before = h.count("megaphone_feed")
        await h.store.megaphoneFeed.open()?.value
        await h.settle()
        #expect(h.count("megaphone_feed") == before + 1, "닫힘을 기억해 다시 묻지 않았다 — 그룹 설정 페이지가 '볼 수 없어요'에 갇힌다")
    }

    @Test("배선: 작성 시트에 문이 없다(1.0.26) · 페이지가 서면 open · 떠나면 close · 실시간 신호는 열린 페이지만 · 앱이 러너에 잇는다 — 주석을 걷고 본다")
    func wiring() throws {
        let sheet = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesMegaphoneSheet.swift").filter { !$0.isWhitespace }
        // 〔1.0.26 · 대표 #d_UMZl7FceLmbN "지난 확성기 내역 보여주는거 너무 난잡하다. 하지말자"〕 작성 시트의 '지난 확성기 ›' 문 · 데모 갈래 · rearm 을 뺐다.
        #expect(!sheet.contains("MessagesMegaphoneFeedView"), "작성 시트에 지난 확성기 페이지로 가는 길이 남았다")
        #expect(!sheet.contains("MegaphoneFeedText.entryLink") && !sheet.contains("showsMegaphoneFeedEntry"), "작성 시트에 '지난 확성기 ›' 문이 남았다")
        #expect(!sheet.contains("megaphoneFeed.rearm()"), "문이 없는데 문을 다시 세운다")
        #expect(sheet.contains(".onAppear{store.syncMegaphoneTeamForMode()mega.open()}"))
        // 페이지에 닿는 길은 그룹 설정의 그룹 길 하나다(아래 groupSettingsDoorRemains).
        let callers = try IntegrationContractTests.files(containing: ["MessagesMegaphoneFeedView("], under: "Sources/CheckMobileKit")
        #expect(callers == ["Sources/CheckMobileKit/Groups/GroupChatViews.swift"], "\(callers)")
        let page = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesMegaphoneFeedView.swift").filter { !$0.isWhitespace }
        #expect(page.contains("feed.open()}") && page.contains(".onDisappear{feed.close()}"))
        #expect(page.contains("letitems=store.visibleMegaphoneFeed"), "차단한 사람 글을 거르지 않은 목록을 그린다")
        let runner = try IntegrationContractTests.code("Sources/CheckMobileKit/Realtime/MobileRealtimeRunner.swift").filter { !$0.isWhitespace }
        #expect(runner.contains("ifletfeed=megaphoneFeed,feed.isOpen{feed.refresh()}"))
        let app = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileAppModel.swift").filter { !$0.isWhitespace }
        #expect(app.contains("realtime.megaphoneFeed=messages.megaphoneFeed"))
    }

    @Test("남기는 길(1.0.26): 그룹 설정 관리 칸(그룹장 · 부그룹장 · 운영 관리 그룹 아님)의 '지난 확성기 내리기 ›' → 그룹 길 → 지난 확성기 페이지 · [그룹에서 내리기] — 주석을 걷고 본다")
    func groupSettingsDoorRemains() throws {
        #expect(GroupsText.megaphoneHideRow == "지난 확성기 내리기")
        let settings = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift").filter { !$0.isWhitespace }
        #expect(settings.contains("if!card.adminManaged,GroupsRules.canManage(card){"))
        #expect(settings.contains("ifgroups.megaphoneByGroup{navRow(GroupsText.megaphoneHideRow,isLast:!owner){router.push(GroupDestination.megaphoneFeed(groupID:groupID),on:router.selectedTab)}}"))
        #expect(GroupDestination.megaphoneFeed(groupID: "g") != GroupDestination.settings(groupID: "g"))
        let destination = try IntegrationContractTests.code("Sources/CheckMobileKit/Groups/GroupChatViews.swift").filter { !$0.isWhitespace }
        #expect(destination.contains("case.megaphoneFeed(letgroupID):ifletmessages{MessagesMegaphoneFeedView(store:messages,groupID:groupID)}"))
        let page = try IntegrationContractTests.code("Sources/CheckMobileKit/Messages/MessagesMegaphoneFeedView.swift").filter { !$0.isWhitespace }
        #expect(page.contains("ifstore.offersGroupMegaphoneHide{Button(MessagesGroupMegaphoneText.hideAction"), "그룹장 · 부그룹장의 [그룹에서 내리기]가 빠졌다")
        #expect(page.contains("Button(BlockReportText.reportAction)") && page.contains("Button(BlockReportText.blockAction,role:.destructive)"), "남의 글 신고 · 차단이 빠졌다")
        // 캡처용 데모 길: 그룹 화면 위에 설정 → 지난 확성기를 쌓는다(작성 시트의 `megaphonefeed` 장면을 대신한다).
        #expect(MobileDemoGroups.extraDestinations(isDemo: true, groupID: "g-weekend", arguments: ["app", "-AingCheckDemoGroupPush", "megaphones"])
                == [.settings(groupID: "g-weekend"), .megaphoneFeed(groupID: "g-weekend")])
        #expect(MobileDemoGroups.groupMegaphoneDemo(arguments: ["app", "-AingCheckDemoGroupMegaphone", "YES"]))
        #expect(!MobileDemoGroups.groupMegaphoneDemo(arguments: ["app"]), "깃발 없이 group 모드가 켜지면 옛 캡처가 바뀐다")
        #expect(!MessagesDemoLaunch.opensMegaphone(isDemo: true, arguments: ["app", "-AingCheckDemoMessages", "megaphonefeed"]), "빠진 장면이 시트를 연다")
        #expect(MessagesDemoLaunch.opensMegaphone(isDemo: true, arguments: ["app", "-AingCheckDemoMessages", "megaphone"]))
    }
}
