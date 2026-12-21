import CheckCore
import CheckMobileShared
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.25 · A04 · 대표 #d_L1GVZpIsbMRG "넘기는 네 장으로 넣기"〕 처음 쓰는 사람 첫 안내 — 안드로이드 판 14(7cd237b6)와 같은 규칙 · 같은 글자.
/// 누가 보나(이 기기에서 새로 가입한 계정에게 한 번) · 적는 곳 둘(이메일 가입 · 소셜 별명 단계) · 지우는 곳 하나(세 끝) ·
/// 문 차례(별명 단계 → 안내 → 탭) · 알림 두 끝(권한 창 한 번 · 7일 쉼 · 띄워 둔 시트 거둠 · 권한 창 동안 시트 없음) · 화면 소스 계약.
@MainActor
@Suite(.serialized) struct V1025FirstRunGuideTests {
    private func cooldownRecorded(_ h: PushHarness) -> Bool {
        h.storage.defaults.object(forKey: PushCoordinator.primerDismissedAtKey) != nil
    }

    private func guideKey(_ defaults: UserDefaults) -> String? {
        defaults.string(forKey: MobileFirstRunGuideRules.storeKey)
    }

    // MARK: - 표(누가 보나)

    @Test("판정: 같은 계정만 · 대소문자 무시 · 비었거나 모르면 안 뜸")
    func rules() {
        #expect(MobileFirstRunGuideRules.storeKey == "aingcheck.onboarding.firstRunGuidePending")
        #expect(MobileFirstRunGuideRules.pending(stored: "user-a", accountID: "user-a"))
        #expect(MobileFirstRunGuideRules.pending(stored: "USER-A", accountID: "user-a"))
        #expect(!MobileFirstRunGuideRules.pending(stored: "user-a", accountID: "user-b"))
        #expect(!MobileFirstRunGuideRules.pending(stored: "", accountID: ""))
        #expect(!MobileFirstRunGuideRules.pending(stored: nil, accountID: "user-a"))
        #expect(!MobileFirstRunGuideRules.pending(stored: "user-a", accountID: nil))
    }

    @Test("표: 적으면 그 계정에 서고 · 다른 계정의 끝내기는 안 지우고 · 다음 실행에도 남고 · 그 계정이 끝내면 지운다 · 빈 id 는 안 적는다")
    func storeLifecycle() {
        let storage = BaseStub.makeStorage()
        defer { BaseStub.tearDown(host: "first-run-guide-none", storage: storage) }
        let defaults = storage.defaults
        let store = MobileFirstRunGuideStore(defaults: defaults)
        #expect(!store.isPending("user-a"))
        store.markNewAccount("")
        #expect(guideKey(defaults) == nil && store.pendingUserID == nil)

        store.markNewAccount("User-A")
        #expect(store.isPending("user-a"))
        #expect(guideKey(defaults) == "User-A")
        store.finish("user-b")
        #expect(store.isPending("user-a"), "다른 계정이 끝낸 것으로 이 계정 표를 지웠다")

        let nextLaunch = MobileFirstRunGuideStore(defaults: defaults)
        #expect(nextLaunch.isPending("USER-A"), "다음 실행에서 표를 잃었다")
        nextLaunch.finish("user-a")
        #expect(!nextLaunch.isPending("user-a") && guideKey(defaults) == nil)
        #expect(!MobileFirstRunGuideStore(defaults: defaults).isPending("user-a"), "끝냈는데 다음 실행에 또 선다")
    }

    // MARK: - 적는 곳 둘

    @Test("이메일 가입(바로 세션): 세션을 넘길 때 그 계정을 적는다 · 로그인 상태가 된 순간 이미 서 있다")
    func emailSignUpMarks() async {
        let suite = BaseSignUpTests()
        let h = await suite.makeHarness(responder: BaseSignUpTests.server())
        defer { h.tearDown() }
        #expect(!h.session.firstRunGuide.isPending("user-new"))
        suite.fillAccount(h)
        await h.store.submit()?.value
        #expect(h.session.phase == .signedIn)
        #expect(h.session.firstRunGuide.isPending(h.session.userID), "새로 가입한 계정인데 첫 안내가 안 선다")
        #expect(guideKey(h.storage.defaults) == "user-new")
    }

    @Test("이메일 가입(코드 확인): 코드 화면에서는 안 적고, 코드가 맞아 세션을 넘길 때 적는다")
    func confirmedSignUpMarks() async {
        let suite = BaseSignUpConfirmTests()
        let h = await suite.makeHarness(responder: BaseSignUpConfirmTests.server(signup: .json(BaseSignUpConfirmTests.pendingUser)))
        defer { h.store.cancelPendingWork(); h.tearDown() }
        h.store.displayName = "창립자"
        h.store.email = "founder@example.com"
        h.store.password = "team-password"
        h.store.ageConfirmed = true
        h.store.termsAgreed = true
        await h.store.submit()?.value
        #expect(h.store.stage == .confirmCode)
        #expect(guideKey(h.storage.defaults) == nil, "계정이 아직 확인되지 않았는데 적었다")
        await h.store.verifyCode("654321")
        #expect(h.session.phase == .signedIn)
        #expect(h.session.firstRunGuide.isPending(h.session.userID))
    }

    @Test("보통 로그인(이미 있던 계정)은 적지 않는다 — 안내 없이 탭")
    func plainSignInDoesNotMark() async {
        let h = PushHarness(label: "guide-plain")
        defer { h.tearDown() }
        await h.launchSignedIn()
        #expect(h.model.session.isSignedIn)
        #expect(!h.model.showsFirstRunGuide)
        #expect(guideKey(h.storage.defaults) == nil)
    }

    private func socialSignedIn(_ label: String, profileStatus: MobileStubResponse) async -> (V1020SocialSignInTests.Harness, MobileProfileCompletionStore) {
        let pending = #"{"status":"ok","mode":"group","release":{"terms_version":"2026-12-01"},"me":{"display_name_pending":true}}"#
        let h = V1020SocialSignInTests().makeHarness(label, rpc: [
            "app_bootstrap": .json(pending),
            "check_display_name": .json(#"{"status":"ok"}"#),
            "complete_profile": profileStatus,
        ])
        await h.session.launch()
        let social = MobileSocialSignInStore(session: h.session)
        let web = V1020SocialSignInTests.FakeWeb()
        web.answer = URL(string: "aingcheck://auth/callback?code=c1")
        social.web = web
        await social.signInWithGoogle()
        await h.settle()
        let profile = MobileProfileCompletionStore(session: h.session)
        profile.displayName = "다나"
        profile.ageConfirmed = true
        profile.termsAgreed = true
        return (h, profile)
    }

    @Test("소셜 첫 로그인: 별명 단계 전엔 안 적고 · complete_profile ok 면 적는다")
    func socialProfileOkMarks() async {
        let (h, profile) = await socialSignedIn("guide-social-ok", profileStatus: .json(#"{"status":"ok","display_name":"다나"}"#))
        defer { h.tearDown() }
        #expect(profile.needsProfile)
        #expect(guideKey(h.storage.defaults) == nil, "별명을 정하기 전에 적었다")
        h.rpc.mutate { $0["app_bootstrap"] = .json(#"{"status":"ok","mode":"group","me":{"display_name_pending":false}}"#) }
        await profile.submit()
        #expect(!profile.needsProfile)
        #expect(h.session.firstRunGuide.isPending(h.session.userID))
        #expect(guideKey(h.storage.defaults) == "user-social")
    }

    @Test("소셜 첫 로그인: 함수 없는 옛 서버(nil)도 적는다 · 거절 이유가 오면 안 적는다")
    func socialProfileOtherStatuses() async {
        let (h, profile) = await socialSignedIn("guide-social-reject", profileStatus: .json(#"{"status":"forbidden_word"}"#))
        defer { h.tearDown() }
        await profile.submit()
        #expect(profile.needsProfile)
        #expect(guideKey(h.storage.defaults) == nil, "별명이 거절됐는데 적었다")

        h.rpc.mutate { $0["complete_profile"] = .missingFunction("/rest/v1/rpc/complete_profile") }
        profile.displayName = "다른 이름"
        await profile.submit()
        #expect(!profile.needsProfile)
        #expect(h.session.firstRunGuide.isPending(h.session.userID), "옛 서버에서 별명 단계를 지났는데 안 적었다")
    }

    // MARK: - 문 차례

    @Test("문 차례: 별명 단계가 먼저 · 그다음 안내 · 로그아웃해도 표가 남아 같은 계정이 돌아오면 다시 선다 · [나중에]면 탭")
    func gateOrder() async {
        let h = PushHarness(label: "guide-gate")
        defer { h.tearDown() }
        h.model.session.firstRunGuide.markNewAccount(PushHarness.userID.uppercased())
        await h.launchSignedIn()
        #expect(h.model.showsFirstRunGuide)

        h.model.profileCompletion.debugForceShow = true
        #expect(!h.model.showsFirstRunGuide, "별명 단계보다 안내가 먼저 섰다")
        h.model.profileCompletion.debugForceShow = false
        #expect(h.model.showsFirstRunGuide)

        await h.model.session.signOut()
        #expect(!h.model.showsFirstRunGuide)
        #expect(guideKey(h.storage.defaults) != nil, "로그아웃이 표를 지웠다")
        await h.model.session.signIn(email: "push@aing-check.invalid", password: "pw")
        await h.settle()
        #expect(h.model.showsFirstRunGuide, "끝내지 않고 나갔다 돌아왔는데 안내가 안 선다")

        h.model.firstRunGuideLater()
        #expect(!h.model.showsFirstRunGuide)
        #expect(guideKey(h.storage.defaults) == nil)
    }

    @Test("다른 계정의 표: 이 기기에서 다른 계정이 가입해 두었어도 지금 계정에게는 안 선다")
    func otherAccountMarkIgnored() async {
        let h = PushHarness(label: "guide-other")
        defer { h.tearDown() }
        h.model.session.firstRunGuide.markNewAccount("someone-else")
        await h.launchSignedIn()
        #expect(!h.model.showsFirstRunGuide)
        h.model.firstRunGuideLater()
        #expect(guideKey(h.storage.defaults) == "someone-else", "끝내지 않은 다른 계정의 표를 지웠다")
    }

    // MARK: - 알림 두 끝

    @Test("안내가 서 있는 동안 설명 시트를 띄우지 않는다 · [알림 켜기]는 권한 창 한 번 · 허락이면 등록 · 뒤에도 시트 없음 · 기준선: 안내 없으면 시트")
    func allowAsksOnceAndHoldsPrimer() async {
        let baseline = PushHarness(label: "guide-baseline")
        defer { baseline.tearDown() }
        await baseline.launchSignedIn()
        #expect(baseline.system.primerPresentations == 1, "기준선: 안내 없는 로그인인데 설명 시트가 안 떴다")

        let h = PushHarness(label: "guide-allow")
        defer { h.tearDown() }
        h.model.session.firstRunGuide.markNewAccount(PushHarness.userID)
        await h.launchSignedIn()
        #expect(h.model.showsFirstRunGuide)
        #expect(h.system.primerPresentations == 0, "첫 안내 위에 설명 시트를 띄웠다")
        #expect(!h.push.isPrimerPresented)

        await h.model.firstRunGuideAllow()
        #expect(!h.model.showsFirstRunGuide)
        #expect(h.system.authorizationRequests == 1)
        #expect(h.push.authorization == .authorized)
        #expect(h.system.remoteRegistrations >= 1)
        #expect(!cooldownRecorded(h), "[알림 켜기]인데 7일 쉼을 적었다")
        h.model.sceneDidBecomeActive()
        await h.settle()
        #expect(h.system.primerPresentations == 0)
    }

    @Test("거절돼 있는 기기의 [알림 켜기]: 권한 창 대신 시스템 설정(설정의 [알림 켜기]와 같은 길)")
    func allowOnDeniedOpensSettings() async {
        let h = PushHarness(label: "guide-denied")
        defer { h.tearDown() }
        h.system.status = .denied
        h.model.session.firstRunGuide.markNewAccount(PushHarness.userID)
        await h.launchSignedIn()
        await h.model.firstRunGuideAllow()
        #expect(h.system.settingsOpened == 1)
        #expect(h.system.authorizationRequests == 0)
    }

    @Test("띄워 둔 설명 시트는 두 끝 모두 먼저 거둔다 — [나중에]는 7일 쉼 · [알림 켜기]는 권한 창 한 번 · 탭이 선 뒤 다시 안 뜬다")
    func endsWithdrawPresentedPrimer() async {
        for allow in [false, true] {
            let h = PushHarness(label: allow ? "guide-withdraw-allow" : "guide-withdraw-later")
            await h.launchSignedIn()
            #expect(h.push.isPrimerPresented)
            // 시트가 먼저 뜬 뒤 안내가 선 경우(안드로이드에선 탭이 없어 안 그려진 시트) — 안내의 끝이 그 시트를 거둬야 한다.
            h.model.session.firstRunGuide.markNewAccount(PushHarness.userID)
            if allow {
                await h.model.firstRunGuideAllow()
                #expect(h.system.authorizationRequests == 1)
            } else {
                h.model.firstRunGuideLater()
                #expect(cooldownRecorded(h), "[나중에]인데 7일 쉼을 안 적었다")
            }
            #expect(!h.push.isPrimerPresented, "안내가 끝났는데 시트가 남았다(allow=\(allow))")
            #expect(h.system.primerDismissals == 1)
            h.model.sceneDidBecomeActive()
            await h.settle()
            #expect(h.system.primerPresentations == 1, "탭이 서자마자 같은 것을 또 물었다(allow=\(allow))")
            h.tearDown()
        }
    }

    @Test("폼 로그인 유예 중 [나중에]: 유예를 거둬 끝나도 시트가 안 뜬다 · 7일 쉼")
    func laterCancelsCredentialGrace() async {
        let h = PushHarness(label: "guide-grace")
        defer { h.tearDown() }
        let grace = BaseGate()
        h.push.credentialPromptGraceSleep = { _ in await grace.wait() }
        h.push.attach(system: h.system)
        h.model.start()
        _ = await baseWaitUntil { h.model.session.phase == .signedOut }
        h.model.sceneDidBecomeActive()
        await h.model.session.signIn(email: "push@aing-check.invalid", password: "pw")
        #expect(await baseWaitUntil { h.push.primerDeferralState == .credentialPromptGrace && grace.arrivals == 1 })

        h.model.session.firstRunGuide.markNewAccount(PushHarness.userID)
        h.model.firstRunGuideLater()
        #expect(h.push.primerDeferralState == nil, "유예를 거두지 않았다")
        #expect(h.push.pendingCredentialPromptGrace == nil)
        grace.open()
        await h.settle()
        #expect(h.system.primerPresentations == 0, "유예가 끝나자 시트를 띄웠다")
        #expect(cooldownRecorded(h))
    }

    @Test("권한 창이 떠 있는 동안 끝난 권한 확인(창 전에 시작된 것)이 설명 시트를 띄우지 않는다 — 안내는 이미 끝났어도")
    func noPrimerWhilePermissionDialogUp() async {
        let h = PushHarness(label: "guide-dialog")
        defer { h.tearDown() }
        h.model.session.firstRunGuide.markNewAccount(PushHarness.userID)
        await h.launchSignedIn()
        // 안내가 서 있는 동안 시작된 권한 확인 — 권한을 읽는 사이(미결정)에 사람이 [알림 켜기]를 누른다.
        let statusRead = BaseGate()
        h.system.statusGate = statusRead
        h.push.appDidBecomeActive()
        #expect(await baseWaitUntil { statusRead.arrivals == 1 })
        h.system.statusGate = nil
        let dialog = BaseGate()
        h.system.authorizationGate = dialog
        let task = Task { await h.model.firstRunGuideAllow() }
        #expect(await baseWaitUntil { dialog.arrivals == 1 })
        #expect(h.push.isRequestingAuthorization)
        #expect(!h.model.showsFirstRunGuide)
        // 창이 떠 있는 동안 앞선 확인이 끝난다(미결정 · 안내 끝 · 쉼 없음) — 가드가 없으면 창 위에 시트가 선다.
        statusRead.open()
        for _ in 0..<5 {
            await h.push.pendingStatusCheck?.value
            await Task.yield()
        }
        #expect(h.system.primerPresentations == 0, "권한 창 위에 설명 시트를 띄웠다")
        dialog.open()
        await task.value
        await h.settle()
        #expect(h.system.primerPresentations == 0)
        #expect(h.push.authorization == .authorized)
    }

    // MARK: - 글자 · 화면

    @Test("글자: 안드로이드 FirstRunGuideText 와 같은 네 장 · 단추 넷 · 읽는 말 · [다음]은 가려는 장 기준 · 마지막 장에서 멈춤")
    func words() {
        let pages = MobileFirstRunGuideText.pages
        #expect(pages.map(\.key) == ["work", "group", "message", "notify"])
        #expect(pages.map(\.title) == ["근무를 시작해요", "그룹에 들어가요", "메시지를 주고받아요", "알림을 켜 두세요"])
        #expect(pages.map(\.body) == [
            "지금 탭에서 [근무 시작]을 누르면 그룹 사람들에게 '근무 중'으로 보여요. 맥 앱에서 시작해도 같아요.",
            "초대 코드를 넣거나 공개 그룹을 찾아 들어가면 함께 일하는 사람들이 지금 탭에 보여요.",
            "1:1 대화와 그룹 대화방에서 이야기하고, 맥 앱에서는 콕 찔러 가볍게 인사할 수 있어요.",
            "새 메시지와 대결 신청, 근무 확인 알림을 놓치지 않아요.",
        ])
        #expect(pages.map(\.working) == [true, false, false, false])
        #expect(pages.map(\.symbol) == ["clock.fill", "person.2.fill", "bubble.left.fill", "bell.fill"])
        #expect([MobileFirstRunGuideText.skip, MobileFirstRunGuideText.next, MobileFirstRunGuideText.allow, MobileFirstRunGuideText.later]
                == ["건너뛰기", "다음", "알림 켜기", "나중에"])
        #expect(MobileFirstRunGuideText.pageLabel(index: 0, count: 4) == "4장 가운데 1장")
        #expect(MobileFirstRunGuideText.nextPage(after: 1) == 2)
        #expect(MobileFirstRunGuideText.nextPage(after: 3) == 3)
        #expect(!MobileFirstRunGuideText.isLast(2) && MobileFirstRunGuideText.isLast(3))
    }

    @Test("화면 소스 계약: 루트는 별명 단계 → 안내 → 탭 · 넘기는 장 · 아잉 132 · [건너뛰기] 자리 고정 · [다음] 아래 빈 자리 · 두 모드 구성 같음 — 주석을 걷고 본다")
    func viewContract() throws {
        let root = try IntegrationContractTests.code("Sources/CheckMobileKit/App/MobileRootView.swift").filter { !$0.isWhitespace }
        #expect(root.contains("ifmodel.profileCompletion.needsProfile{MobileProfileCompletionView(store:model.profileCompletion)}elseifmodel.showsFirstRunGuide{MobileFirstRunGuideView(model:model)}else{MobileTabsView(model:model)}"))
        let view = try IntegrationContractTests.code("Sources/CheckMobileKit/Session/MobileFirstRunGuideView.swift").filter { !$0.isWhitespace }
        #expect(view.contains(".tabViewStyle(.page(indexDisplayMode:.never))"))
        #expect(view.contains("CharacterPortrait(id:\"aing\",mood:page.working?.working:.plain,size:132,badge:.symbol(page.symbol)"))
        #expect(view.contains("ZStack{if!isLast{AingButton(MobileFirstRunGuideText.skip"), "[건너뛰기] 자리가 마지막 장에서 사라진다")
        #expect(view.contains(".frame(minHeight:44)"))
        #expect(view.contains("Color.clear.frame(height:44)"), "[다음] 아래 빈 자리가 없다 — 장마다 단추가 흔들린다")
        #expect(view.contains("AingButton(MobileFirstRunGuideText.allow,kind:.filled"))
        #expect(view.contains("AingButton(MobileFirstRunGuideText.later,kind:.plain"))
        #expect(view.contains("model.firstRunGuideAllow()") && view.contains("model.firstRunGuideLater()"))
        #expect(view.contains(".accessibilityAddTraits(.isHeader)"))
        #expect(view.contains("MobileFirstRunGuideText.pageLabel(index:page,count:count)"))
        #expect(!view.contains("colorScheme"), "모드에 따라 구성이 갈린다(#r_HxsSbcUerv2o)")
    }
}
