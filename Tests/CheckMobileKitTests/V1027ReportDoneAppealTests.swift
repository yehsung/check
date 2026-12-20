import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · A09 · 대표 #d_SRA5joGpIdGa · 서버 계약 B14-A09-contract〕 신고 검토 마침 알림(report_done) —
/// 누르면 앱만 연다(새 목록 없음) · 글은 서버 것 그대로 · 끄는 줄은 '제보 답장' 하나가 두 키를 함께.
/// 〔1.0.27 · A15 · 대표 #d_OMdWyn3EUDJx〕 정지 이의 신청 — 막힘 줄 옆 · 제보 화면 맨 위 [이의 신청] → 제보 '요청' + '이용 정지 이의: '.
@MainActor
@Suite("1.0.27 — A09 신고 검토 마침 알림 · A15 정지 이의 신청", .serialized)
struct V1027ReportDoneAppealTests {
    static func reportDoneUserInfo() -> [AnyHashable: Any] {
        [
            "aps": ["alert": ["title": "신고 검토를 마쳤어요", "body": "보내 주신 신고를 확인했어요. 알려 주셔서 고마워요."],
                    "sound": "default", "category": "REPORT_DONE", "thread-id": "report_done"],
            "type": "report_done",
            "_apns": ["expiration": 1_790_000_000, "collapse_id": "report_done"],
        ]
    }

    // MARK: - A09

    @Test("report_done 해석: 가리키는 것 없음 · 앱 안 화면 안 옮김 · 브라우저 없음 · 카테고리 REPORT_DONE(액션 없음) · 대소문자 · 여분 키 무시")
    func reportDoneParses() throws {
        let payload = try #require(PushPayload(userInfo: Self.reportDoneUserInfo()))
        #expect(payload.content == .reportDone && payload.kind == .reportDone && payload.kind.rawValue == "report_done")
        #expect(payload.route == nil && payload.externalURL == nil && !payload.closeNotice && payload.megaphoneID == nil)
        var upper = Self.reportDoneUserInfo()
        upper["type"] = " REPORT_DONE "
        upper["report_id"] = "누가 넣어도 읽지 않는다"
        #expect(PushPayload(userInfo: upper)?.content == .reportDone)
        #expect(PushKind.reportDone.categoryIdentifier == PushIdentifiers.reportDoneCategory && PushIdentifiers.reportDoneCategory == "REPORT_DONE")
        let spec = try #require(PushCategories.all.first { $0.identifier == "REPORT_DONE" })
        #expect(spec.actions.isEmpty)
        #expect(PushKind.reportDone.duelGame == nil)
    }

    @Test("끄는 줄: 따로 없음 · '제보 답장' 줄이 feedback_reply · report_done 을 함께 쓴다 · 건드리지 않으면 report_done 키는 본문에 없다")
    func prefsShareFeedbackRow() throws {
        #expect(!PushKind.configurable.contains(.reportDone) && !PushKind.primerKinds.contains(.reportDone))
        #expect(!PushKind.settingsRows(teamChatOpen: true, groupsOpen: true).contains(.reportDone))
        // 옛 기본(키 없음) — 지금 바이트 그대로.
        let base = PushPrefs()
        #expect(base.reportDone == nil)
        let baseJSON = String(decoding: try JSONEncoder().encode(base), as: UTF8.self)
        #expect(!baseJSON.contains("report_done") && !baseJSON.contains("reportDone"))
        #expect(PushKind.reportDone.isEnabled(in: base))

        let off = PushKind.feedbackReply.setting(false, in: base)
        #expect(off.feedbackReply == false && off.reportDone == false)
        #expect(!PushKind.reportDone.isEnabled(in: off) && !PushKind.feedbackReply.isEnabled(in: off))
        let on = PushKind.feedbackReply.setting(true, in: off)
        #expect(on.feedbackReply && on.reportDone == true)
        // 신고 검토 줄 혼자서는 바꾸지 않는다(그 줄 밖에서 갈라지지 않게).
        #expect(PushKind.reportDone.setting(false, in: on) == on)
        // 서버가 키를 실어 주면 읽는다 · 모르는 값이면 없는 것으로.
        let snake = JSONDecoder()
        snake.keyDecodingStrategy = .convertFromSnakeCase
        let decoded = try snake.decode(PushPrefs.self, from: Data(#"{"message":true,"gomoku_invite":true,"feedback_reply":true,"report_done":false}"#.utf8))
        #expect(decoded.reportDone == false)
        #expect(MeText.pushDetail(.feedbackReply) == "보낸 제보에 답장이 오거나 신고 검토가 끝나면 알려 줘요.")
    }

    @Test("받기 · 누르기: 앞에서는 시스템 배너(서버 글 그대로 · 앱 배너 없음) · 누르면 앱만 열고 화면을 옮기지 않음 · 브라우저 안 엶")
    func reportDoneTapOpensAppOnly() async throws {
        let h = PushHarness(label: "a09-done")
        h.system.status = .authorized
        defer { h.tearDown() }
        await h.launchSignedIn()
        var opened: [URL] = []
        h.push.openExternalURL = { opened.append($0) }
        h.model.router.reset()
        let routeBefore = h.model.router.lastOpenedRoute

        let payload = try #require(PushPayload(userInfo: Self.reportDoneUserInfo()))
        let alert = try #require(PushAlert(userInfo: Self.reportDoneUserInfo()))
        #expect(MessageBanner.make(payload: payload, alert: alert, receivedAt: h.clock.now) == nil, "앱이 제 배너를 만들었다")
        #expect(h.push.presentation(for: payload, alert: alert) == .banner)

        await h.push.handleResponse(payload, action: .open)
        await h.push.handleResponse(payload, action: .dismiss)
        #expect(opened.isEmpty)
        #expect(h.model.router.lastOpenedRoute == routeBefore && h.model.router.selectedTab == .now, "앱 안 화면을 옮겼다")
        #expect(h.forbiddenViolations.isEmpty)
    }

    // MARK: - A15

    @Test("이의 글: 세 기기 같은 글 · 빈 글 → 머리만 · 쓰던 글은 머리 뒤에 · 두 번 눌러도 머리 하나 · 종류 '요청'")
    func appealCopyAndPrefill() {
        #expect(SuspensionAppeal.action == "이의 신청")
        #expect(SuspensionAppeal.draftPrefix == "이용 정지 이의: ")
        #expect(SuspensionAppeal.feedbackLine == "이용이 정지된 계정이에요 · 잘못 막혔다면 알려 주세요")
        #expect(SuspensionAppeal.feedbackKind == .request)
        #expect(SuspensionAppeal.prefilled("") == "이용 정지 이의: ")
        #expect(SuspensionAppeal.prefilled("  \n") == "이용 정지 이의: ")
        #expect(SuspensionAppeal.prefilled("왜 막혔나요") == "이용 정지 이의: 왜 막혔나요")
        let once = SuspensionAppeal.prefilled("왜 막혔나요")
        #expect(SuspensionAppeal.prefilled(once) == once)
        #expect(SuspensionAppeal.prefilled("이용 정지 이의:잘못") == "이용 정지 이의:잘못")
    }

    @Test("단추가 서는 줄: 메시지 · 대결 8종 · 그룹 화면의 정지 글만 — 다른 안내(차단 · 집중 등)에는 서지 않음")
    func appealLines() {
        for line in [MessageNoticeText.suspended, DuelGroupText.suspended, GroupsText.suspendedAction,
                     GroupsText.createSuspended, GroupsText.cannotCreateSuspended] {
            #expect(SuspensionAppealLines.offersAppeal(line), "\(line)")
        }
        for line in [MessageNoticeText.notWorking, MessageNoticeText.senderFocused, MessageNoticeText.invalid,
                     GroupsText.suspendedMember, SuspensionAppeal.feedbackLine, ""] {
            #expect(!SuspensionAppealLines.offersAppeal(line), "\(line)")
        }
    }

    @Test("이의 신청 문: 정지 계정이면 제보 화면 맨 위 줄 · 누르면 나 탭 제보 화면 + '요청' + 머리 · 로그아웃이면 아무것도 안 함")
    func appealOpensFeedback() async throws {
        let h = PushHarness(label: "a15-appeal")
        defer { h.tearDown() }
        await h.launchSignedIn()
        let me = h.model.me
        #expect(!me.isAccountSuspended)
        h.model.groups.applyLimits(createAbility: .suspended)
        #expect(me.isAccountSuspended)

        me.feedbackKind = .bug
        me.feedbackDraft = "보람님 신고가 잘못된 것 같아요"
        h.model.router.reset()
        h.model.openSuspensionAppeal()
        #expect(h.model.router.selectedTab == .me)
        #expect(h.model.router.consumePendingRoute(for: .me) == .feedback(reportID: nil))
        #expect(me.feedbackKind == .request)
        #expect(me.feedbackDraft == "이용 정지 이의: 보람님 신고가 잘못된 것 같아요")
        h.model.openSuspensionAppeal()
        #expect(me.feedbackDraft == "이용 정지 이의: 보람님 신고가 잘못된 것 같아요", "두 번 누르면 머리가 둘이 됐다")
        #expect(h.forbiddenViolations.isEmpty)
    }

    @Test("소스 계약: 뿌리가 문을 걸고 · 줄 안 안내가 정지 글이면 단추 · 제보 화면은 정지일 때만 맨 위 줄 · 그룹 두 글 자리에도 단추")
    func appealWiring() throws {
        func code(_ path: String) throws -> String { try IntegrationContractTests.code(path).filter { !$0.isWhitespace } }
        #expect(try code("Sources/CheckMobileKit/App/MobileRootView.swift")
            .contains(".environment(\\.suspensionAppeal,SuspensionAppealAction{[model]inmodel.openSuspensionAppeal()})"))
        let notice = try code("Sources/CheckMobileKit/Components/MobileComponents.swift")
        #expect(notice.contains("guardletappeal,SuspensionAppealLines.offersAppeal(text)else{returnnil}"))
        let feedback = try code("Sources/CheckMobileKit/Me/MeFeedbackView.swift")
        #expect(feedback.contains("ifstore.isAccountSuspended{InlineNotice(text:SuspensionAppeal.feedbackLine,kind:.warning){store.beginSuspensionAppeal()"))
        #expect(try code("Sources/CheckMobileKit/Groups/GroupHomeViews.swift").contains("ifsuspended{SuspensionAppealEnvironmentButton()}"))
        #expect(try code("Sources/CheckMobileKit/Groups/GroupDiscoverViews.swift")
            .contains("Text(GroupsText.cannotCreateSuspended).font(.body).foregroundStyle(MobileTheme.label)SuspensionAppealEnvironmentButton()"))
    }
}
