@testable import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

// 〔1.0.25 · A03〕 아이폰에서도 내 집중 모드를 켜고 끄기 — 결재 #d_vkfEbEcxfnMp "지금 하기"(판 나누기 #d_yqxZzEGZ7LPn 1.0.25 몫).
// 11-03 #d_ldP912RctnTt "안내만 (단추 없음)"을 뒤집는다. 정본은 안드로이드 판 10 WP-17(`MessagesStore.setMyFocusMode` · `MessagesFocusText` ·
// `MessagesFocusOffRow.kt` · 설정 `SafetySection`) — 판정 · 글을 그대로 옮겼다.
//
// 이 파일이 재는 것:
//  ① 글: 안드로이드와 같은 아홉 글자(한 글자라도 다르면 빨강)
//  ② 규칙: 사유 줄이 [끄기] 줄로 바뀌는 때(내 집중 ∧ 끌 수 있음) · 끌 수 없으면 옛 "맥에서 집중을 끄면…" 그대로 · 상대 집중은 그대로
//  ③ 문(짝 게이트): 로그인 · 서버 묶음 6 이상 · 함수 없다고 듣지 않음 — 못 열면 `setMyFocusMode` 는 요청 0
//  ④ 켜고 끄기: 본문 {"p_on":…} · ok 는 응답 값(칸 없으면 보낸 값) · denied 는 서버 값 + 거절 한 줄 · 404 는 단추 숨김(문구 없음) ·
//     연결 실패 · 모르는 낱말은 실패 한 줄(값 그대로) · profiles 쓰기 0 · 그 전에 띄운 GET 의 늦은 답은 버린다
//  ⑤ 설정을 열고 떠날 때: 문구 걷기 · 내 집중 한 번 묻기
//  ⑥ 화면 배선 소스 계약(주석 걷기) — 폰 뷰는 맥 swift test 가 컴파일하지 않는다

private let ftPeer = "peer-plain"

private enum FtFx {
    static func boot(bundle: Int?) -> MobileStubResponse {
        let tail = bundle.map { #","server_bundle":\#($0)"# } ?? ""
        return .json(#"{"status":"ok","mode":"group"\#(tail)}"#)
    }
    static func myFocus(_ value: Bool) -> MobileStubResponse { .json(#"[{"focus_mode":\#(value)}]"#) }
    static func toggle(_ json: String) -> @Sendable (MobileStubRequest) -> MobileStubResponse? { { _ in .json(json) } }
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
}

@MainActor
private func ftHarness(bundle: Int? = 9, myFocus: Bool? = false, setFocus: (@Sendable (MobileStubRequest) -> MobileStubResponse?)? = nil) async -> MessagesHarness {
    let h = await MessagesHarness.make { server in
        server.override("app_bootstrap") { _ in FtFx.boot(bundle: bundle) }
        if let myFocus { server.setMyFocus(FtFx.myFocus(myFocus)) }
        if let setFocus { server.override("set_focus_mode", setFocus) }
    }
    _ = await h.model.session.refreshBootstrap()?.value
    h.store.conversationDidAppear(peerID: ftPeer, token: UUID())
    await h.settle()
    return h
}

@MainActor
private func ftExpectNoProfileWrites(_ h: MessagesHarness, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(!h.requests.contains { $0.path == "/rest/v1/profiles" && $0.method != "GET" },
            "폰이 profiles 를 썼다 — 켜고 끄기는 set_focus_mode 하나", sourceLocation: sourceLocation)
    h.expectNoForbiddenCalls(sourceLocation: sourceLocation)
}

// MARK: - ① 글 · ② 규칙

@Suite struct V1025FocusToggleRuleTests {
    @Test("① 글: 안드로이드 판 10 MessagesFocusText 와 한 글자도 다르지 않다")
    func textsMatchAndroid() {
        #expect(MessagesFocusText.offPrompt == "집중을 끄면 보낼 수 있어요")
        #expect(MessagesFocusText.offAction == "끄기")
        #expect(MessagesFocusText.buttonOff == "집중")
        #expect(MessagesFocusText.buttonOn == "집중 중")
        #expect(MessagesFocusText.settingsTitle == "집중 모드")
        #expect(MessagesFocusText.settingsDetail == "켜 두면 찌르기 · 메시지 · 게임 신청을 받지 않아요 · 나도 찌르기와 메시지를 보낼 수 없어요")
        #expect(MessagesFocusText.deniedOn == "지금은 집중 모드를 켤 수 없어요")
        #expect(MessagesFocusText.deniedOff == "지금은 집중 모드를 끌 수 없어요")
        #expect(MessagesFocusText.changeFailed == "집중 모드를 바꾸지 못했어요. 잠시 후 다시 시도해 주세요")
    }

    @Test("② 사유 줄: 내 집중 ∧ 끌 수 있음이면 '집중을 끄면…' · 끌 수 없으면 옛 '맥에서 집중을 끄면…' · 상대 집중 · 결과 문구는 그대로")
    func noticeLineFollowsToggle() {
        #expect(MessagesFocusRules.showsOffAction(myFocus: true, canToggle: true))
        #expect(!MessagesFocusRules.showsOffAction(myFocus: true, canToggle: false))
        #expect(!MessagesFocusRules.showsOffAction(myFocus: false, canToggle: true))
        #expect(!MessagesFocusRules.showsOffAction(myFocus: nil, canToggle: true), "모름은 막지 않으므로 [끄기]도 없다")

        #expect(MessagesComposerRules.noticeLine(focus: .myself, sendNotice: nil, canToggleFocus: true) == MessagesFocusText.offPrompt)
        #expect(MessagesComposerRules.noticeLine(focus: .myself, sendNotice: nil, canToggleFocus: false) == MessageNoticeText.senderFocused)
        #expect(MessagesComposerRules.noticeLine(focus: .myself, sendNotice: nil) == MessageNoticeText.senderFocused, "기본값은 지금까지와 같다")
        #expect(MessageNoticeText.senderFocused.contains("맥에서 집중을 끄면"), "끌 수 없는 서버의 옛 문장(맥 공용)은 그대로")
        #expect(MessagesComposerRules.noticeLine(focus: .peer, sendNotice: nil, canToggleFocus: true) == MessageNoticeText.targetFocused)
        #expect(MessagesComposerRules.noticeLine(focus: nil, sendNotice: "보냈어요", canToggleFocus: true) == "보냈어요")
    }
}

// MARK: - ③ 문 · ④ 켜고 끄기 · ⑤ 설정

@MainActor
@Suite(.serialized) struct V1025FocusToggleStoreTests {
    @Test("③ 문: 묶음 6 이상이면 열림 · 5 · 없음(옛 서버)이면 닫힘 — 닫히면 setMyFocusMode 는 요청 0 · 값 그대로")
    func gateFollowsServerBundle() async {
        for (bundle, open) in [(9, true), (6, true), (5, false), (nil, false)] as [(Int?, Bool)] {
            let h = await ftHarness(bundle: bundle, setFocus: FtFx.toggle(#"{"status":"ok","focus_mode":true}"#))
            defer { h.tearDown() }
            #expect(h.store.canToggleFocusMode == open, "묶음 \(String(describing: bundle))")
            await h.store.setMyFocusMode(true)
            #expect(h.count("set_focus_mode") == (open ? 1 : 0), "묶음 \(String(describing: bundle)): 닫힌 문으로 나갔다(짝 게이트)")
            #expect(h.store.myFocusMode == (open ? true : false))
            ftExpectNoProfileWrites(h)
        }
    }

    @Test("④ 켜기 ok: 본문 {\"p_on\":true} · 응답 값을 들인다 · 사유 줄이 [끄기] 줄로 · 끄기 ok 는 칸이 없으면 보낸 값")
    func okAdoptsServerValue() async {
        let h = await ftHarness(setFocus: FtFx.toggle(#"{"status":"ok","focus_mode":true}"#))
        defer { h.tearDown() }
        #expect(h.store.myFocusMode == false)
        await h.store.setMyFocusMode(true)
        #expect(h.bodies("set_focus_mode") == [#"{"p_on":true}"#])
        #expect(h.store.myFocusMode == true)
        #expect(h.store.focusModeNotice == nil)
        #expect(!h.store.isSavingFocusMode)
        #expect(h.store.focusBlock(for: ftPeer) == .myself)
        #expect(MessagesFocusRules.showsOffAction(myFocus: h.store.myFocusMode, canToggle: h.store.canToggleFocusMode))

        h.server.override("set_focus_mode", FtFx.toggle(#"{"status":"ok"}"#))
        await h.store.setMyFocusMode(false)
        #expect(h.bodies("set_focus_mode").last == #"{"p_on":false}"#)
        #expect(h.store.myFocusMode == false, "칸이 없는 ok 는 보낸 값")
        #expect(h.store.focusBlock(for: ftPeer) == nil)

        // 서버가 보낸 값과 다르게 답하면(거부 목록 등) 응답이 이긴다 — 낙관 반영하지 않는다.
        h.server.override("set_focus_mode", FtFx.toggle(#"{"status":"ok","focus_mode":false}"#))
        await h.store.setMyFocusMode(true)
        #expect(h.store.myFocusMode == false, "ok 응답의 focus_mode 를 버리고 보낸 값을 썼다")
        ftExpectNoProfileWrites(h)
    }

    @Test("④ denied: 서버가 준 지금 값을 들이고 거절 한 줄(켜려다 · 끄려다) · 다음 누름이 걷는다")
    func deniedShowsReason() async {
        let h = await ftHarness(setFocus: FtFx.toggle(#"{"status":"denied","focus_mode":false}"#))
        defer { h.tearDown() }
        await h.store.setMyFocusMode(true)
        #expect(h.store.myFocusMode == false)
        #expect(h.store.focusModeNotice == MessagesFocusText.deniedOn)

        h.server.override("set_focus_mode", FtFx.toggle(#"{"status":"ok","focus_mode":true}"#))
        await h.store.setMyFocusMode(true)
        #expect(h.store.focusModeNotice == nil, "다음 누름이 지난 거절을 걷지 않았다")
        h.server.override("set_focus_mode", FtFx.toggle(#"{"status":"denied","focus_mode":true}"#))
        await h.store.setMyFocusMode(false)
        #expect(h.store.myFocusMode == true)
        #expect(h.store.focusModeNotice == MessagesFocusText.deniedOff)

        // 거절이 알려 준 지금 값이 알던 값과 다르면 그 값을 들인다(맥에서 이미 켜 둔 경우 등).
        h.server.override("set_focus_mode", FtFx.toggle(#"{"status":"denied","focus_mode":false}"#))
        await h.store.setMyFocusMode(false)
        #expect(h.store.myFocusMode == false, "거절 응답의 지금 값을 안 들였다")
        #expect(h.store.focusModeNotice == MessagesFocusText.deniedOff)
    }

    @Test("④ 함수 없음(404): 단추 · 스위치 · [끄기]가 숨고 문구는 없다 — 사유 줄은 옛 '맥에서 집중을 끄면'으로 · 다시 눌러도 요청 0")
    func missingFunctionHides() async {
        let h = await ftHarness(myFocus: true, setFocus: { _ in .missingFunction("set_focus_mode") })
        defer { h.tearDown() }
        #expect(h.store.canToggleFocusMode)
        await h.store.setMyFocusMode(false)
        #expect(!h.store.canToggleFocusMode)
        #expect(h.store.focusModeNotice == nil)
        #expect(h.store.myFocusMode == true)
        #expect(!MessagesFocusRules.showsOffAction(myFocus: h.store.myFocusMode, canToggle: h.store.canToggleFocusMode))
        #expect(MessagesComposerRules.noticeLine(focus: h.store.focusBlock(for: ftPeer), sendNotice: nil, canToggleFocus: h.store.canToggleFocusMode)
                == MessageNoticeText.senderFocused)
        await h.store.setMyFocusMode(false)
        #expect(h.count("set_focus_mode") == 1, "숨은 뒤에도 나갔다")
    }

    @Test("④ 연결 실패 · 모르는 낱말: 실패 한 줄 · 값은 그대로(낙관 반영 없음)")
    func failureKeepsValue() async {
        let offline: @Sendable (MobileStubRequest) -> MobileStubResponse? = { _ in .networkFailure() }
        let weird: @Sendable (MobileStubRequest) -> MobileStubResponse? = { _ in .json(#"{"status":"weird","focus_mode":true}"#) }
        for (label, responder) in [("연결 실패", offline), ("모르는 낱말", weird)] {
            let h = await ftHarness(setFocus: responder)
            defer { h.tearDown() }
            await h.store.setMyFocusMode(true)
            #expect(h.store.myFocusMode == false, "\(label): 실패인데 값이 바뀌었다")
            #expect(h.store.focusModeNotice == MessagesFocusText.changeFailed, "\(label)")
            #expect(!h.store.isSavingFocusMode, "\(label)")
            #expect(h.store.canToggleFocusMode, "\(label): 실패가 단추를 숨겼다(숨김은 함수 없음뿐)")
        }
    }

    @Test("④ 켜기 ok 뒤에 늦게 온 옛 GET(꺼짐)이 새 값을 덮지 않는다")
    func staleFetchAfterToggleIsDropped() async {
        let h = await ftHarness(setFocus: FtFx.toggle(#"{"status":"ok","focus_mode":true}"#))
        defer { h.tearDown() }
        // 옛 값(꺼짐)을 쥔 GET 을 띄워 붙잡아 두고, 그 사이 켠다.
        h.server.setMyFocus(.json(#"[{"focus_mode":false}]"#, delay: 0.4))
        h.store.focusButtonDidAppear()
        await baseYield(turns: 5)
        await h.store.setMyFocusMode(true)
        #expect(h.store.myFocusMode == true)
        await h.settle()
        try? await Task.sleep(for: .milliseconds(600))
        await h.settle()
        #expect(h.store.myFocusMode == true, "늦게 온 옛 GET 이 방금 켠 값을 덮었다")
    }

    @Test("⑤ 설정을 열면 문구를 걷고 한 번 묻는다 · 떠나면 문구를 걷는다 · 문이 닫혔으면 묻지 않는다")
    func settingsAppearAndDisappear() async {
        let h = await ftHarness(setFocus: FtFx.toggle(#"{"status":"denied","focus_mode":false}"#))
        defer { h.tearDown() }
        await h.store.setMyFocusMode(true)
        #expect(h.store.focusModeNotice != nil)
        let gets = h.requests.filter { $0.path == "/rest/v1/profiles" && $0.queryValue("select") == "focus_mode" }.count
        h.store.focusSettingsDidAppear()
        await h.settle()
        #expect(h.store.focusModeNotice == nil)
        #expect(h.requests.filter { $0.path == "/rest/v1/profiles" && $0.queryValue("select") == "focus_mode" }.count == gets + 1)
        await h.store.setMyFocusMode(true)
        #expect(h.store.focusModeNotice != nil)
        h.store.focusSettingsDidDisappear()
        #expect(h.store.focusModeNotice == nil)

        let closed = await ftHarness(bundle: nil)
        defer { closed.tearDown() }
        let before = closed.requests.filter { $0.path == "/rest/v1/profiles" && $0.queryValue("select") == "focus_mode" }.count
        closed.store.focusSettingsDidAppear()
        closed.store.focusButtonDidAppear()
        await closed.settle()
        #expect(closed.requests.filter { $0.path == "/rest/v1/profiles" && $0.queryValue("select") == "focus_mode" }.count == before,
                "문이 닫혔는데 물었다(나 탭 조회 수 계약)")
    }
}

// MARK: - ⑥ 화면 배선(소스 계약 — 주석을 걷고 본다)

@Suite struct V1025FocusToggleWiringTests {
    static func code(_ relative: String) throws -> String {
        let text = try String(contentsOf: FtFx.root.appendingPathComponent(relative), encoding: .utf8)
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> String in
                guard let range = line.range(of: "//") else { return String(line) }
                return String(line[..<range.lowerBound])
            }
            .joined(separator: "\n")
    }

    @Test("지금 탭 내 카드 첫 줄 [집중] · 실패 한 줄 · 설정 '안전' 절 맨 위 스위치 · 열고 떠날 때 훅 · 대화 · 목록 [끄기] 줄")
    func wiring() throws {
        let now = try Self.code("Sources/CheckMobileKit/Now/NowTab.swift")
        // 〔새 디자인 2단계〕 자리만 옮김: 머리 오른쪽(무대 캐릭터 머리 자리) → 무대 카드 첫 줄 근무 글 맞은편(안드로이드 stage2a 와 같은 자리).
        let firstLine = try #require(now.range(of: "private var firstLine: some View {"))
        let firstLineEnd = try #require(now.range(of: "private func content(now: Date)", range: firstLine.upperBound..<now.endIndex))
        #expect(now[firstLine.upperBound..<firstLineEnd.lowerBound].contains("NowFocusModeButton(messages: messages)"))
        #expect(!now.contains("ToolbarItem("), "옛 도구 막대 자리가 남았다(막대를 숨겨 보이지 않는다)")
        #expect(now.contains("messages.canToggleFocusMode, let failed = messages.focusModeNotice"))

        let views = try Self.code("Sources/CheckMobileKit/Messages/MessagesFocusToggleViews.swift")
        #expect(views.contains("if messages.canToggleFocusMode {"), "단추가 문 없이 선다")
        #expect(views.contains(".disabled(value == nil)"), "값을 모르는데 단추가 눌린다(지어낸 값으로 켜고 끈다)")
        #expect(views.contains("await messages.setMyFocusMode(!on)") && views.contains("await messages.setMyFocusMode(false)"))
        #expect(views.contains("messages.focusButtonDidAppear()"))
        #expect(!views.contains("updateFocusMode(") && !views.contains("PATCH"), "profiles PATCH 길이 생겼다")

        let settings = try Self.code("Sources/CheckMobileKit/Me/MeSettingsView.swift")
        let safety = settings.components(separatedBy: "private var safetySection: some View {").dropFirst().first ?? ""
        #expect(safety.prefix(200).contains("focusModeRows"), "'안전' 절 맨 위가 집중 스위치가 아니다")
        #expect(settings.contains("messages.canToggleFocusMode {") && settings.contains("title: MessagesFocusText.settingsTitle"))
        #expect(settings.contains("enabled: value != nil && !messages.isSavingFocusMode"), "모름 · 저장 중에 스위치가 눌린다")
        #expect(settings.contains("store.context.links.messages?.focusSettingsDidAppear()")
                && settings.contains("store.context.links.messages?.focusSettingsDidDisappear()"))

        let composer = try Self.code("Sources/CheckMobileKit/Messages/MessagesComposerView.swift")
        #expect(composer.contains("MessagesFocusRules.showsOffAction(myFocus: store.myFocusMode, canToggle: store.canToggleFocusMode)")
                && composer.contains("MessagesFocusOffRow(messages: store)"))
        #expect(composer.contains("canToggleFocus: store.canToggleFocusMode"), "이모티콘 시트 한 줄이 옛 '맥에서' 문장에 머문다")
        let tab = try Self.code("Sources/CheckMobileKit/Messages/MessagesTab.swift")
        #expect(tab.contains("MessagesFocusOffRow(messages: store)"))
        let conversation = try Self.code("Sources/CheckMobileKit/Messages/MessagesConversationView.swift")
        #expect(conversation.contains("canToggleFocus: store.canToggleFocusMode"), "사진 미리 보기 한 줄이 옛 '맥에서' 문장에 머문다")
    }
}
