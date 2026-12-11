import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.24 · B49 · #d_8TIkINy21S33〕 폰 제보 뒤에 진단 줄을 자동으로 — 알림 권한 · 알림 기기(토큰 있음/없음 · 서버 등록 시각) · 초인종.
/// 맥 제보와 같은 꼴(빈 줄 + 표식 + '이름표 값')이라 받은 제보 화면이 사람 글과 기계 줄을 가른다. 토큰 값 · 기기 id 는 싣지 않는다.
@MainActor
@Suite("1.0.24 — 폰 제보 진단 줄", .serialized)
struct V1024FeedbackDiagnosticsTests {
    typealias D = MeFeedbackDiagnostics

    @Test("표식 · 이름표 · 안내 낱말이 맥 원문과 한 글자도 다르지 않다(다르면 받은 제보 화면이 진단을 사람 글로 그린다)")
    func matchesMacVocabulary() throws {
        let mac = try IntegrationContractTests.code("Sources/check/WorkTimerStoreFeedback.swift")
        #expect(mac.contains("static let marker = \"\(D.marker)\""), "맥 표식과 다르다")
        #expect(mac.contains("static let realtimeDiagnosticsLabel = \"\(D.realtimeLabel)\""))
        #expect(mac.contains("static let diagnosticsTerm = \"\(MeText.feedbackDiagnosticsTerm)\""))
        let macLabel = try IntegrationContractTests.code("Sources/check/WorkTimerStoreRealtime.swift").filter { !$0.isWhitespace }
        for word in ["idle(signedOut)", "idle(suspended)", "idle(disabled)", "connecting(\\(attempt))", "\"subscribed\"",
                     "reconnecting(\\(b.attempt))", "failed(\\(reason))"] {
            #expect(macLabel.contains(word), "맥 초인종 낱말 '\(word)'이 바뀌었다 — 폰 낱말도 맞춰라")
        }
    }

    @Test("붙이기: 사람 글 + 빈 줄 + 표식 + 줄들 · 자리가 모자라면 뒤에서부터 빠지고 · 하나도 못 들어가면 글만(사람 글은 자르지 않는다)")
    func composeKeepsUserTextFirst() {
        let lines = ["알림 권한 거부", "알림 기기 토큰 없음 · 서버 등록 안 됨", "초인종 subscribed"]
        #expect(D.compose(body: "  알림이 안 와요  ", lines: lines)
                == "알림이 안 와요\n\n— 자동 첨부(연결 상태) —\n알림 권한 거부\n알림 기기 토큰 없음 · 서버 등록 안 됨\n초인종 subscribed")
        #expect(D.compose(body: "글", lines: ["", "  "]) == "글", "빈 줄만 있는데 표식을 붙였다")

        let tail = "\n\n— 자동 첨부(연결 상태) —\n알림 권한 거부"
        let fitsOne = String(repeating: "가", count: 1000 - tail.count)
        let one = D.compose(body: fitsOne, lines: lines)
        #expect(one == fitsOne + tail, "자리가 한 줄뿐인데 앞(알림 권한)을 남기지 않았다")
        #expect(D.compose(body: String(repeating: "가", count: 1000), lines: lines) == String(repeating: "가", count: 1000))
        // 이모지는 서버(코드포인트)로 센다 — 화면 글자 수로 재면 진단을 붙인 순간 글 전체가 거절된다.
        let family = "👨‍👩‍👧"   // 글자 1 · 코드포인트 5
        let emoji = String(repeating: family, count: 199)   // 995 코드포인트
        #expect(D.compose(body: emoji, lines: lines) == emoji)
    }

    @Test("내가 보낸 제보 다시 그리기: 마지막 표식 앞만 사람 글 · 표식이 없거나 뒤가 비면 통째로")
    func userTextSplitsAtLastMarker() {
        let sent = D.compose(body: "위젯이 안 보여요", lines: ["초인종 subscribed"])
        #expect(D.userText(sent) == "위젯이 안 보여요")
        #expect(D.userText("그냥 글") == "그냥 글")
        let typed = "글\n\n\(D.marker)\n"
        #expect(D.userText(typed) == typed, "표식만 친 사람 글을 잘랐다")
        let both = D.compose(body: "앞\n\n\(D.marker)\n내가 친 줄", lines: ["초인종 subscribed"])
        #expect(D.userText(both) == "앞\n\n\(D.marker)\n내가 친 줄", "사람이 친 표식에서 잘랐다")
    }

    @Test("값 낱말: 알림 권한 허용 · 거부 · 안 물음 · 모름 / 초인종은 맥 낱말 + 전송자 없으면 덧붙임")
    func valueWords() {
        #expect(D.pushAuthorization(.authorized) == "허용")
        #expect(D.pushAuthorization(.denied) == "거부")
        #expect(D.pushAuthorization(.notDetermined) == "안 물음")
        #expect(D.pushAuthorization(nil) == "모름" && D.pushAuthorization(.unknown) == "모름")
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        #expect(D.realtime(.subscribed(since: now, lastHeardAt: now), transportAvailable: true) == "subscribed")
        #expect(D.realtime(.idle(.disabled), transportAvailable: false) == "idle(disabled) · 전송자 없음")
        #expect(D.realtime(.connecting(attempt: 3, since: now), transportAvailable: true) == "connecting(3)")
        #expect(D.registeredAt(Date(timeIntervalSince1970: 1_796_486_400)) == "12-06 01:00", "서울 시각이 아니다")   // 2026-12-05 16:00Z
    }

    @Test("보내기: 본문 = 사람 글 + 알림 권한 · 알림 기기 · 초인종 차례 · 토큰 값은 어디에도 없다 · 안내 줄이 '연결 상태'를 밝힌다")
    func sendAttachesDiagnostics() async throws {
        let harness = await RankMeHarness(label: "me-feedback-diag") { request in
            if request.rpcName == "feedback_list" { return .json("[]") }
            if request.rpcName == "feedback_reply_latest" { return .json("null") }
            return nil
        }
        defer { harness.tearDown() }
        let store = harness.me
        let session = harness.model.session
        await session.pendingDeviceRegistration?.value
        let token = String(repeating: "ab", count: 32)
        session.updateAPNsToken(token)
        await session.pendingDeviceRegistration?.value
        #expect(session.deviceRegistrationDiagnostics == "토큰 있음 · 서버 등록 \(D.registeredAt(harness.clock.clock.now()))")
        #expect(store.feedbackAutoAttachNotice == "앱 0.1.0 (1) · iOS 18.0 · 연결 상태 정보가 함께 전송돼요")

        harness.enqueue("submit_feedback", .json(#""new-id""#))
        store.feedbackDraft = "  알림이 안 와요  "
        await store.sendFeedback()
        #expect(store.feedbackNotice == FeedbackText.sendSuccess)
        let sent = try #require(harness.requests(rpc: "submit_feedback").last)
        let body = try #require(sent.jsonBody["p_body"] as? String)
        let lines = body.components(separatedBy: "\n")
        #expect(lines.count == 6 && lines[0] == "알림이 안 와요" && lines[1].isEmpty && lines[2] == D.marker, "꼴이 맥과 다르다: \(body)")
        #expect(lines.count == 6 && lines[3] == "알림 권한 모름")
        #expect(lines.count == 6 && lines[4] == "알림 기기 토큰 있음 · 서버 등록 \(D.registeredAt(harness.clock.clock.now()))")
        #expect(lines.count == 6 && lines[5] == "초인종 idle(disabled) · 전송자 없음")
        #expect(!sent.bodyText.contains(token), "토큰 값을 실었다")
        #expect(!sent.bodyText.contains("11111111-2222"), "기기 id 를 실었다")
        #expect(D.userText(body) == "알림이 안 와요")
    }

    @Test("알림 기기: 등록 뒤 토큰이 바뀌어 아직 못 보냈으면 '서버 등록 안 됨'(앞 등록 시각을 지금 것처럼 쓰지 않는다)")
    func deviceLineFollowsSignature() async throws {
        let harness = await RankMeHarness(label: "me-feedback-dev") { request in
            // 토큰 없이 한 첫 등록은 받고, 토큰을 실은 등록은 실패한다.
            if request.rpcName == "register_device", request.bodyText.contains("cdcd") { return .json(#"{"message":"boom"}"#, status: 500) }
            return nil
        }
        defer { harness.tearDown() }
        let session = harness.model.session
        await session.pendingDeviceRegistration?.value
        #expect(session.deviceRegistrationDiagnostics == "토큰 없음 · 서버 등록 \(D.registeredAt(harness.clock.clock.now()))")
        session.updateAPNsToken(String(repeating: "cd", count: 32))
        await session.pendingDeviceRegistration?.value
        #expect(session.deviceRegistrationDiagnostics == "토큰 있음 · 서버 등록 안 됨", "등록이 실패했는데 등록됐다고 적었다")
    }

    @Test("소스 계약: 판정 뒤 붙여 보낸다 · 내 제보 목록은 사람 글만 그린다")
    func wiring() throws {
        let send = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeStoreFeedback.swift").filter { !$0.isWhitespace }
        #expect(send.contains("guardFeedbackComposer.isSendable(body)else{return}"))
        #expect(send.contains("letsentBody=MeFeedbackDiagnostics.compose(body:body,lines:feedbackDiagnosticsLines)"))
        #expect(send.contains("kind:kind,body:sentBody,"), "진단을 붙인 본문을 보내지 않는다")
        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Me/MeFeedbackView.swift").filter { !$0.isWhitespace }
        #expect(view.contains("Text(MeFeedbackDiagnostics.userText(report.body))"), "내 제보 목록에 진단 줄이 사람 글처럼 보인다")
    }
}
