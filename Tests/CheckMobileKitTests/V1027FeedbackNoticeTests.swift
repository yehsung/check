import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · A12 · 대표 #d_MZQz2Pczjo4n · 서버 계약 A12-feedback-notice-contract〕 제보 알림 빈틈 — 아이폰 몫.
/// ① 새 kind `feedback_admin`(운영자에게만): 누르면 기기 기본 브라우저로 웹 관리 화면의 그 제보. uuid 가 아니면 주소를 열지 않고 앱만.
/// ② `feedback_reply` + `close_notice:true`(답 없이 닫힌 제보의 마무리 한 줄): 누르면 그 제보 — 앱은 '답장'이라고 말하지 않는다.
@MainActor
@Suite("1.0.27 — A12 운영자 제보 알림(브라우저로 열기) · 제보 마무리 알림(답장이라 말하지 않음)", .serialized)
struct V1027FeedbackNoticeTests {
    nonisolated static let feedbackID = "0f6a1c2e-3b4d-4e5f-8a9b-0c1d2e3f4a5b"

    static func adminUserInfo(id: Any? = feedbackID, event: String = "new", count: Int = 3) -> [AnyHashable: Any] {
        var info: [AnyHashable: Any] = [
            "aps": ["alert": ["title": event == "new" ? "새 제보" : "제보에 이어 썼어요", "body": "버그 제보 · 답할 제보 \(count)건"],
                    "sound": "default", "category": "FEEDBACK_ADMIN", "thread-id": "feedback_admin"],
            "type": "feedback_admin", "event": event, "count": count,
            "_apns": ["expiration": 1_790_000_000, "collapse_id": "feedback_admin:\(feedbackID)"],
        ]
        if let id { info["feedback_id"] = id }
        return info
    }

    static func closeUserInfo(_ flag: Any? = true, report: String = PushHarness.reportID) -> [AnyHashable: Any] {
        var info: [AnyHashable: Any] = [
            "aps": ["alert": ["title": "제보 마무리", "body": "보내 주신 제보를 확인하고 마무리했어요"], "sound": "default", "category": "FEEDBACK_REPLY"],
            "type": "feedback_reply", "report_id": report,
        ]
        if let flag { info["close_notice"] = flag }
        return info
    }

    // MARK: - ① feedback_admin

    @Test("새 kind 해석: feedback_admin → 그 제보 id(소문자) · 앱 안 화면 없음(route nil) · 브라우저 주소 · 카테고리 FEEDBACK_ADMIN(액션 없음) · 끄는 줄 없음")
    func adminKindParses() throws {
        let payload = try #require(PushPayload(userInfo: Self.adminUserInfo(id: Self.feedbackID.uppercased())))
        #expect(payload.content == .feedbackAdmin(feedbackID: Self.feedbackID))
        #expect(payload.kind == .feedbackAdmin && payload.kind.rawValue == "feedback_admin")
        #expect(payload.route == nil, "앱 안 화면을 옮긴다")
        #expect(payload.externalURL?.absoluteString == "https://aing-ops-8033e4.vercel.app/#/feedback?id=\(Self.feedbackID)")
        let followup = try #require(PushPayload(userInfo: Self.adminUserInfo(event: "followup", count: 1)))
        #expect(followup.content == .feedbackAdmin(feedbackID: Self.feedbackID))

        // id 가 없거나 틀려도 알림은 산다 — 주소만 없다(앱만 연다).
        for bad: Any? in [nil, "", "abc", "12345", 42, "\(Self.feedbackID)/../x", "https://evil.example/#/feedback?id=1"] {
            let parsed = try #require(PushPayload(userInfo: Self.adminUserInfo(id: bad)), "\(String(describing: bad))")
            #expect(parsed.content == .feedbackAdmin(feedbackID: nil), "\(String(describing: bad))")
            #expect(parsed.externalURL == nil && parsed.route == nil)
        }

        let category = try #require(PushCategories.all.first { $0.identifier == "FEEDBACK_ADMIN" })
        #expect(category.actions.isEmpty)
        #expect(PushKind.feedbackAdmin.categoryIdentifier == "FEEDBACK_ADMIN")
        // 운영자 전용 — 설정 끄는 줄 · 권한 설명 시트에 없다. 앱은 끄지 않는다(서버 push_prefs 로만).
        #expect(!PushKind.configurable.contains(.feedbackAdmin) && !PushKind.primerKinds.contains(.feedbackAdmin))
        #expect(!PushKind.settingsRows(teamChatOpen: true, groupsOpen: true).contains(.feedbackAdmin))
        #expect(PushKind.feedbackAdmin.isEnabled(in: PushPrefs()))
        #expect(PushKind.feedbackAdmin.setting(false, in: PushPrefs()) == PushPrefs())
        #expect(PushKind.feedbackAdmin.duelGame == nil)
    }

    @Test("주소 만들기: uuid 모양만(앞뒤 공백 걷기 · 소문자) · 그 밖은 nil · 주소는 웹 관리 화면 정한 꼴 그대로")
    func adminLink() {
        #expect(FeedbackAdminLink.uuid("  \(Self.feedbackID.uppercased())\n") == Self.feedbackID)
        for bad in ["", "abc", "0f6a1c2e3b4d4e5f8a9b0c1d2e3f4a5b", "0f6a1c2e-3b4d-4e5f-8a9b-0c1d2e3f4a5", "0f6a1c2e-3b4d-4e5f-8a9b-0c1d2e3f4a5bz",
                    "g f6a1c2e-3b4d-4e5f-8a9b-0c1d2e3f4a5b", "\(Self.feedbackID)&x=1", "javascript:alert(1)"] {
            #expect(FeedbackAdminLink.uuid(bad) == nil, "\(bad)")
            #expect(FeedbackAdminLink.url(feedbackID: bad) == nil, "\(bad)")
        }
        #expect(FeedbackAdminLink.url(feedbackID: nil) == nil)
        let url = FeedbackAdminLink.url(feedbackID: Self.feedbackID)
        #expect(url?.absoluteString == "https://aing-ops-8033e4.vercel.app/#/feedback?id=\(Self.feedbackID)")
        #expect(url?.scheme == "https" && url?.host == "aing-ops-8033e4.vercel.app")
    }

    @Test("탭: 브라우저 여는 문이 그 주소로 한 번 불림 · 앱 안 화면은 그대로 · uuid 아님 → 안 엶 · 지우기 → 안 엶 · 앞에서 받으면 시스템 배너(다른 종류와 같은 규칙)")
    func adminTapOpensBrowser() async throws {
        let h = PushHarness(label: "a12-admin")
        h.system.status = .authorized
        defer { h.tearDown() }
        await h.launchSignedIn()
        var opened: [URL] = []
        h.push.openExternalURL = { opened.append($0) }
        h.model.router.reset()
        let routeBefore = h.model.router.lastOpenedRoute

        let payload = try #require(PushPayload(userInfo: Self.adminUserInfo()))
        #expect(h.push.presentation(for: payload) == .banner, "앞에서 받은 운영자 알림을 숨겼다")
        #expect(opened.isEmpty, "받기만 했는데 브라우저를 열었다")

        await h.push.handleResponse(payload, action: .open)
        #expect(opened == [try #require(FeedbackAdminLink.url(feedbackID: Self.feedbackID))])
        #expect(h.model.router.lastOpenedRoute == routeBefore && h.model.router.selectedTab == .now, "앱 안 화면을 옮겼다")

        await h.push.handleResponse(try #require(PushPayload(userInfo: Self.adminUserInfo(id: "not-a-uuid"))), action: .open)
        await h.push.handleResponse(payload, action: .dismiss)
        #expect(opened.count == 1, "uuid 가 아닌데 · 지웠는데 열었다: \(opened)")
        #expect(h.model.router.lastOpenedRoute == routeBefore && h.model.router.selectedTab == .now)
        #expect(h.forbiddenViolations.isEmpty)
    }

    @Test("소스 계약: 브라우저 문은 기기 기본 브라우저(UIApplication.open) · 앱 안 웹뷰 없음 · 탭에서 주소가 있을 때만 부름")
    func adminWiring() throws {
        let code = try IntegrationContractTests.code("Sources/CheckMobileKit/Push/PushCoordinator.swift").filter { !$0.isWhitespace }
        #expect(code.contains("UIApplication.shared.open(url)"))
        #expect(code.contains("ifcase.feedbackAdmin=payload.content{iflet url=payload.externalURL{openExternalURL(url)}return}".filter { !$0.isWhitespace }))
        #expect(!code.contains("SFSafariViewController") && !code.contains("WKWebView"))
    }

    // MARK: - ② feedback_reply · close_notice

    @Test("옛 제보 답장(close_notice 없음)은 지금 그대로 · close_notice 는 답장 알림에서만 읽고 누르면 같은 제보 · 모양이 틀리면 false")
    func closeNoticeParses() throws {
        let old = try #require(PushPayload(userInfo: PushHarness.feedbackUserInfo()))
        #expect(!old.closeNotice)
        #expect(old == PushPayload(content: .feedbackReply(reportID: PushHarness.reportID)), "옛 페이로드 값이 바뀌었다")
        #expect(old.route == .feedback(reportID: PushHarness.reportID))

        for flag: Any in [true, 1, "true", " TRUE "] {
            let close = try #require(PushPayload(userInfo: Self.closeUserInfo(flag)))
            #expect(close.closeNotice, "\(flag)")
            #expect(close.kind == .feedbackReply && close.route == .feedback(reportID: PushHarness.reportID))
        }
        for flag: Any? in [nil, false, 0, "yes", ["x"]] {
            #expect(PushPayload(userInfo: Self.closeUserInfo(flag))?.closeNotice == false, "\(String(describing: flag))")
        }
        // 다른 종류에 붙어 와도 읽지 않는다.
        var message = PushHarness.messageUserInfo()
        message["close_notice"] = true
        #expect(PushPayload(userInfo: message)?.closeNotice == false)
        #expect(PushPayload(content: .gomokuInvite(matchID: "m-1"), closeNotice: true).closeNotice == false)
    }

    @Test("마무리 알림: 앱이 '답장'이라 말하지 않음 — 앱 배너를 만들지 않고(시스템 배너 = 서버 글 '제보 마무리') · '새 답장' 배지 안 섬 · 누르면 그 제보")
    func closeNoticeNeverSaysReply() async throws {
        let h = PushHarness(label: "a12-close")
        h.system.status = .authorized
        defer { h.tearDown() }
        // 서버는 답장 칸(admin_note_at)을 건드리지 않는다 — 마지막 답장 시각은 없다.
        h.setRPC("feedback_reply_latest", .json("null"))
        await h.launchSignedIn()
        h.clearRequests()

        let payload = try #require(PushPayload(userInfo: Self.closeUserInfo()))
        let alert = try #require(PushAlert(userInfo: Self.closeUserInfo()))
        #expect(MessageBanner.make(payload: payload, alert: alert, receivedAt: h.clock.now) == nil, "앱이 제 배너를 만들었다")
        #expect(h.push.presentation(for: payload, alert: alert) == .banner, "서버 글 그대로 시스템 배너가 아니다")
        #expect(!(alert.title ?? "").contains("답장") && !(alert.body ?? "").contains("답장"))
        #expect(await baseWaitUntil { !h.calls("feedback_reply_latest").isEmpty })
        await h.settle()
        #expect(h.model.me.badgeCount == 0, "답장이 없는데 '새 답장'이 섰다")

        await h.push.handleResponse(payload, action: .open)
        #expect(h.model.router.consumePendingRoute(for: .me) == .feedback(reportID: PushHarness.reportID))
        #expect(h.forbiddenViolations.isEmpty)
    }
}
