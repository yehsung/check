import AppKit
import Foundation
import SwiftUI
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 4물결 — 두 갈래.
//  A. 서버 답 ①③(G04b · 인계 HANDOFF-server-common-layer-1126 §1 · §3):
//     ① team_preview 의 `team.id` · `team.is_member`(로그인했을 때만) → '이미 든 그룹이에요 [열기]'(그 id 로 연다 · team_join 안 부름).
//     ③ team_status_board 줄의 `suspended`(없으면 false) → 정지된 남은 이름 · 캐릭터 · '정지'만(근무 칸 없음) · 내 줄은 그대로.
//  B. 기존 사용자 나이 · 약관 한 번 확인 — 세 기기 공용 규칙(CheckCore `GroupConsentRules`) · 맥 팝오버 전체 덮개.
//     그룹 모드에서만 · legacy/부트 없음/판 모름 → 안 띄움 · 대결 판 중엔 미룸(이미 섰으면 유지) · 만 14세 미만 안내 · 로그아웃 뒤 지움.
// 렌더(CHECK_CONSENT_RENDER_DIR 가 있으면 wave4-consent-ask.png · wave4-consent-under14.png — 창은 안 띄운다).

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture
private typealias Reply = GroupStoreStubProtocol.Reply
private typealias R = GroupConsentRules

@MainActor private func consentStore(_ host: String, bootstrap: AppBootstrap?, function: String = #function,
                                     handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    groupScreenStore(host, bootstrap: bootstrap, function: function, handler: handler)
}
@MainActor private func stop(_ store: WorkTimerStore) { groupScreenStopLoops(store) }

/// 나이 미확인 · 지금 판 2026-12-01 인 group 부트.
private func groupBoot(mode: String = "group", groupsUI: Bool = true, me: String = #"{"age_confirmed":false,"terms_version":null}"#,
                       release: String = #"{"latest_build":200,"terms_version":"2026-12-01"}"#) -> AppBootstrap {
    G2.boot(mode: mode, groupsUI: groupsUI, me: me, release: release)
}

@Suite(.serialized)
@MainActor
struct GroupConsentCoverTests {
    // MARK: - B. 공용 규칙(CheckCore — 아이폰 정본 글자 그대로)

    @Test("needsConfirm — 그룹 모드에서만 · 판을 모르면 안 띄움 · 나이 미확인이거나 판이 다르면 띄움")
    func needsConfirmRules() {
        let current = "2026-12-01"
        #expect(!R.needsConfirm(mode: .legacy, ageConfirmed: false, myTerms: nil, currentTerms: current), "legacy 에서 띄웠다")
        #expect(!R.needsConfirm(mode: nil, ageConfirmed: false, myTerms: nil, currentTerms: current), "부트 모드 없음에서 띄웠다")
        #expect(!R.needsConfirm(mode: ServerMode(rawValue: "beta"), ageConfirmed: false, myTerms: nil, currentTerms: current), "모르는 모드")
        #expect(!R.needsConfirm(mode: .group, ageConfirmed: false, myTerms: nil, currentTerms: nil), "판을 모르는데 띄웠다")
        #expect(!R.needsConfirm(mode: .group, ageConfirmed: false, myTerms: nil, currentTerms: ""), "빈 판 글자")
        #expect(R.needsConfirm(mode: .group, ageConfirmed: false, myTerms: current, currentTerms: current), "나이 미확인인데 안 띄웠다")
        #expect(R.needsConfirm(mode: .group, ageConfirmed: true, myTerms: "2026-09-18", currentTerms: current), "판이 다른데 안 띄웠다")
        #expect(R.needsConfirm(mode: .group, ageConfirmed: true, myTerms: nil, currentTerms: current), "동의한 판이 없는데 안 띄웠다")
        #expect(!R.needsConfirm(mode: .group, ageConfirmed: true, myTerms: current, currentTerms: current), "다 맞는데 띄웠다")
        #expect(!R.needsConfirm(mode: .group, ageConfirmed: nil, myTerms: current, currentTerms: current))
    }

    @Test("shouldPresent — 기다림 없으면 안 섬 · 판 중엔 미룸 · 이미 섰으면 판이 시작돼도 유지 · canConfirm 은 체크 둘")
    func shouldPresentRules() {
        #expect(!R.shouldPresent(pending: false, onScreen: true, matchScreenVisible: false, liveMatch: false))
        #expect(R.shouldPresent(pending: true, onScreen: false, matchScreenVisible: false, liveMatch: false))
        #expect(!R.shouldPresent(pending: true, onScreen: false, matchScreenVisible: false, liveMatch: true), "판 중에 섰다")
        #expect(!R.shouldPresent(pending: true, onScreen: false, matchScreenVisible: true, liveMatch: false), "대결 화면 위에 섰다")
        #expect(R.shouldPresent(pending: true, onScreen: true, matchScreenVisible: true, liveMatch: true), "선 화면을 판이 내렸다")
        #expect(R.canConfirm(age: true, terms: true, isSubmitting: false))
        #expect(!R.canConfirm(age: true, terms: false, isSubmitting: false) && !R.canConfirm(age: false, terms: true, isSubmitting: false))
        #expect(!R.canConfirm(age: true, terms: true, isSubmitting: true))
    }

    @Test("문구 정본 — 아이폰 GroupConsentText(dcb32181) 글자 그대로 · 상태 기본 글")
    func canonicalText() {
        #expect(GroupConsentText.title == "한 가지만 확인할게요")
        #expect(GroupConsentText.ageCheck == "만 14세 이상입니다")
        #expect(GroupConsentText.termsCheck == "바뀐 이용약관과 개인정보 처리방침에 동의합니다")
        #expect(GroupConsentText.under14 == "만 14세가 안 됐어요")
        #expect(GroupConsentText.under14Title == "만 14세 미만은 아잉체크를 쓸 수 없어요")
        #expect(GroupConsentText.under14Body == "로그아웃하거나 계정을 지울 수 있어요.")
        #expect([GroupConsentText.signOut, GroupConsentText.deleteAccount, GroupConsentText.back] == ["로그아웃", "계정 삭제", "돌아가기"])
        #expect(GroupConsentState(termsVersion: "v", note: "  ").note == GroupConsentText.defaultNote)
        #expect(GroupConsentState(termsVersion: "v").stage == .ask)
        // 약관 줄의 두 낱말이 링크로 걸린다(가입 화면과 같은 주소).
        let line = GroupCheckRow.termsAttributed(GroupConsentText.termsCheck)
        #expect(line.runs.compactMap(\.link).count == 2, "약관 · 처리방침 링크가 안 걸렸다")
    }

    // MARK: - B. 맥 스토어 — 덮개

    @Test("group 부트 → 덮개 · legacy · 부트 없음 · 판 모름 → 없음(팀 카드 한 번 묻기에도 안 섬)")
    func coverOnlyInGroupMode() {
        let group = consentStore("consent-group", bootstrap: groupBoot())
        defer { stop(group) }
        #expect(group.needsAgeConfirmation && group.showsGroupConsentCover, "group 부트인데 덮개가 안 섰다")
        #expect(group.pendingAccountQuestion == nil, "나이 · 약관이 팀 카드 칸에도 섰다")

        let cases: [(String, AppBootstrap?)] = [
            ("legacy", groupBoot(mode: "legacy")),
            ("none", nil),
            ("unknown-terms", groupBoot(release: #"{"latest_build":200}"#)),
            ("same-terms", groupBoot(me: #"{"age_confirmed":true,"terms_version":"2026-12-01"}"#)),
        ]
        for (label, boot) in cases {
            let store = consentStore("consent-off-\(label)", bootstrap: boot)
            defer { stop(store) }
            #expect(!store.needsAgeConfirmation && !store.showsGroupConsentCover, "\(label): 덮개가 섰다")
        }
        // 그룹 모드면 groups_ui 가 아직 꺼져 있어도 묻는다(안드로이드 판 10 · 아이폰과 같은 '모드' 규칙).
        let uiOff = consentStore("consent-ui-off", bootstrap: groupBoot(groupsUI: false))
        defer { stop(uiOff) }
        #expect(uiOff.showsGroupConsentCover)
        // 로그인 전이면 안 선다.
        group.session = nil
        #expect(!group.showsGroupConsentCover, "로그아웃 상태에서 덮개가 섰다")
    }

    @Test("별명이 남아도 확인 덮개가 먼저(막기를 건너뛰지 않음) · 덮개가 받은 뒤 별명 카드는 별명만 · complete_profile 은 p_age_confirmed true")
    func coverComesBeforeProfileQuestion() async {
        let host = "consent-profile"
        let store = consentStore(host, bootstrap: groupBoot(me: #"{"display_name_pending":true,"age_confirmed":false}"#)) { call, _ in
            switch call.rpc {
            case "confirm_age": return Reply(body: #"{"status":"ok"}"#)
            case "complete_profile": return Reply(body: #"{"status":"ok","display_name":"아잉러"}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        // 검토 consent#1 — 서버 임시 별명인 새 소셜 계정(나이 미확인)도 팝오버 전체가 덮인다(아이폰 applyConsent 와 같음).
        #expect(store.groupConsentPending && store.showsGroupConsentCover, "별명이 남았다고 확인 덮개를 건너뛰었다")
        #expect(store.pendingAccountQuestion == .completeProfile && store.completeProfileAsksChecks, "덮개 뒤 별명 카드가 사라졌다")
        store.groupAccount.ageConfirmAge14 = true
        store.groupAccount.ageConfirmTerms = true
        #expect(await store.submitAgeConfirmation())
        #expect(!store.showsGroupConsentCover)
        // 덮개가 받았으니 별명 카드는 별명만(체크 둘을 또 묻지 않는다).
        #expect(store.pendingAccountQuestion == .completeProfile, "별명이 남았는데 별명 정하기가 사라졌다")
        #expect(!store.completeProfileAsksChecks, "덮개가 받은 체크를 별명 카드가 또 묻는다")
        store.groupAccount.profileName = "아잉러"
        #expect(store.canSubmitCompleteProfile, "체크 없이 [시작하기]가 잠겼다")
        #expect(await store.submitCompleteProfile())
        #expect(store.pendingAccountQuestion == nil && !store.showsGroupConsentCover)
        let call = GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "complete_profile" }
        #expect(call?.json["p_display_name"] as? String == "아잉러" && call?.json["p_age_confirmed"] as? Bool == true
                && call?.json["p_terms_version"] as? String == "2026-12-01")
    }

    @Test("소셜 로그인 뒤 별명 정하기 — 로그인 쪽(체크 없음)도 덮개 · 가입 쪽 체크는 덮개로 이어짐 · 나이만 모자랐으면 확인 뒤 접힘 · legacy 는 카드가 체크까지")
    func socialProfileAccountsGetCover() async {
        func store(_ host: String, account: String, boot: AppBootstrap = groupBoot(me: #"{"display_name_pending":true,"age_confirmed":false}"#))
            -> WorkTimerStore {
            consentStore(host, bootstrap: boot, function: "socialProfileAccountsGetCover-\(host)") { call, _ in
                switch call.rpc {
                case "my_account": return Reply(body: account)
                case "confirm_age": return Reply(body: #"{"status":"ok"}"#)
                default: return nil
                }
            }
        }
        let pendingName = #"{"status":"ok","display_name":"아잉이-1a2b","display_name_pending":true,"age_confirmed":false}"#
        // 로그인 쪽 Google/Apple(체크 칸 없음) — 별명 카드만 서고 앱이 열려 있던 길(검토 consent#1 시나리오).
        let login = store("consent-social-login", account: pendingName)
        defer { stop(login) }
        await login.checkProfileAfterSocialLogin(carryChecks: false)
        #expect(login.groupAccount.profileNeeded && login.groupAccount.profileNamePending)
        #expect(login.showsGroupConsentCover, "로그인 쪽 소셜 새 계정이 막히지 않았다")
        #expect(!login.canSubmitAgeConfirmation, "체크하지 않은 칸이 덮개에 켜져 있다")

        // 가입 쪽(두 칸 체크) — 덮개에도 이어 받아 [확인] 한 번이면 된다.
        let signUp = store("consent-social-signup", account: pendingName)
        defer { stop(signUp) }
        signUp.groupAccount.signupAge14 = true
        signUp.groupAccount.signupTermsAgreed = true
        await signUp.checkProfileAfterSocialLogin(carryChecks: true)
        #expect(signUp.showsGroupConsentCover && signUp.canSubmitAgeConfirmation, "가입 쪽 두 칸을 덮개가 이어 받지 않았다")

        // 별명은 있고 나이만 모자랐던 계정 — 덮개가 받으면 별명 정하기도 접힌다(같은 별명을 또 내라고 하지 않는다).
        let ageOnly = store("consent-social-age-only", account: #"{"status":"ok","display_name":"민지","age_confirmed":false}"#,
                            boot: groupBoot(me: #"{"age_confirmed":false}"#))
        defer { stop(ageOnly) }
        await ageOnly.checkProfileAfterSocialLogin(carryChecks: false)
        #expect(ageOnly.groupAccount.profileNeeded && !ageOnly.groupAccount.profileNamePending && ageOnly.showsGroupConsentCover)
        ageOnly.groupAccount.ageConfirmAge14 = true
        ageOnly.groupAccount.ageConfirmTerms = true
        #expect(await ageOnly.submitAgeConfirmation())
        #expect(!ageOnly.groupAccount.profileNeeded && ageOnly.pendingAccountQuestion == nil, "나이만 모자랐는데 별명 정하기가 남았다")

        // legacy — 덮개는 없고 별명 카드가 지금처럼 체크 둘까지 받는다.
        let legacy = store("consent-social-legacy", account: pendingName,
                           boot: groupBoot(mode: "legacy", me: #"{"display_name_pending":true,"age_confirmed":false}"#))
        defer { stop(legacy) }
        await legacy.checkProfileAfterSocialLogin(carryChecks: false)
        #expect(!legacy.showsGroupConsentCover && legacy.pendingAccountQuestion == .completeProfile && legacy.completeProfileAsksChecks)
        legacy.groupAccount.profileName = "아잉러"
        #expect(!legacy.canSubmitCompleteProfile, "legacy 별명 카드가 체크 없이 열렸다")
        // 서버가 지금 판으로 이미 받아 둔 계정이면(그룹 모드) 별명만 묻는다 · 판을 모르면 체크까지 묻는다.
        let settled = store("consent-social-settled", account: pendingName,
                            boot: groupBoot(me: #"{"display_name_pending":true,"age_confirmed":true,"terms_version":"2026-12-01"}"#))
        defer { stop(settled) }
        #expect(!settled.showsGroupConsentCover && settled.pendingAccountQuestion == .completeProfile && !settled.completeProfileAsksChecks)
        let unknown = store("consent-social-unknown-terms", account: pendingName,
                            boot: groupBoot(me: #"{"display_name_pending":true,"age_confirmed":true}"#, release: #"{"latest_build":200}"#))
        defer { stop(unknown) }
        #expect(unknown.completeProfileAsksChecks, "지금 판을 모르는데 체크 없이 p_age_confirmed 를 실으려 한다")
    }

    @Test("대결 판이 흐르면 미룸 → 끝나면 섬 · 한번 선 덮개는 판이 시작돼도 그대로")
    func defersDuringLiveMatch() {
        let store = consentStore("consent-duel", bootstrap: groupBoot())
        defer { stop(store) }
        store.gomoku.phase = .playing
        #expect(store.groupConsentPending, "기다림 자체가 사라졌다")
        #expect(!store.showsGroupConsentCover, "오목 판 중에 덮개가 섰다")
        store.gomoku.phase = .result
        #expect(store.showsGroupConsentCover, "판이 끝났는데 덮개가 안 섰다")
        store.groupAccount.consentOnScreen = true   // 덮개 뷰 onAppear
        store.tetris.phase = .countdown
        #expect(store.showsGroupConsentCover, "선 덮개를 판 시작이 내렸다")
        store.groupAccount.consentOnScreen = false
        #expect(!store.showsGroupConsentCover)
    }

    @Test("[확인] — 체크 둘 다여야 confirm_age(p_terms_version) · 성공하면 덮개가 내려간다 · 실패는 한 줄")
    func confirmFlow() async {
        let host = "consent-confirm"
        let store = consentStore(host, bootstrap: groupBoot()) { call, index in
            guard call.rpc == "confirm_age" else { return nil }
            return index == 0 ? Reply(status: 500, body: #"{"message":"boom"}"#) : Reply(body: #"{"status":"ok"}"#)
        }
        defer { stop(store) }
        store.groupAccount.ageConfirmAge14 = true
        #expect(!store.canSubmitAgeConfirmation)
        #expect(await store.submitAgeConfirmation() == false, "약관 체크 없이 지났다")
        #expect(GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "confirm_age" }.isEmpty)
        store.groupAccount.ageConfirmTerms = true
        #expect(store.canSubmitAgeConfirmation)
        #expect(await store.submitAgeConfirmation() == false)
        #expect(store.groupAccount.ageConfirmMessage != nil && store.showsGroupConsentCover, "실패 뒤 한 줄이 없거나 덮개가 내려갔다")
        #expect(await store.submitAgeConfirmation())
        #expect(!store.showsGroupConsentCover, "확인했는데 덮개가 그대로다")
        let call = GroupStoreStubProtocol.calls(host: host).last { $0.rpc == "confirm_age" }
        #expect(call?.json["p_terms_version"] as? String == "2026-12-01")
    }

    @Test("만 14세 미만 — 안내 단계 · [계정 삭제]는 기존 삭제 화면 · [돌아가기]는 체크로 · [로그아웃]은 상태를 지우고 다시 로그인하면 또 덮인다")
    func under14Flow() {
        let host = "consent-under14"
        let boot = groupBoot()
        let store = consentStore(host, bootstrap: boot)
        defer { stop(store) }
        store.groupAccount.ageConfirmAge14 = true
        store.chooseConsentUnder14()
        #expect(store.groupAccount.consentStage == .under14)
        store.openConsentAccountDeletion()
        #expect(store.showsAccountDeletionInSettings, "계정 삭제 화면이 안 섰다")
        store.closeAccountDeletionSettings()      // 삭제 화면의 [뒤로]
        #expect(!store.showsAccountDeletionInSettings && store.groupAccount.consentStage == .under14, "삭제 화면 뒤로가 안내를 건너뛰었다")
        store.backFromConsentUnder14()
        #expect(store.groupAccount.consentStage == .ask)
        // 체크 단계에선 [계정 삭제]가 열리지 않는다(안내 단계의 단추).
        store.openConsentAccountDeletion()
        #expect(!store.showsAccountDeletionInSettings)

        store.chooseConsentUnder14()
        store.groupAccount.consentOnScreen = true
        store.signOutFromConsent()
        #expect(!store.isSignedIn && !store.showsGroupConsentCover)
        #expect(store.groupAccount.consentStage == .ask && !store.groupAccount.ageConfirmAge14 && !store.groupAccount.consentOnScreen,
                "로그아웃했는데 확인 상태가 남았다")
        // 다시 들어오면 부트가 또 확인을 요구한다 → 또 덮인다(계정은 남아 있어도 막힘).
        store.session = SupabaseSession(accessToken: "access-token-2", refreshToken: nil, userID: F.me)
        store.appBootstrap = boot
        #expect(store.showsGroupConsentCover, "다시 로그인했는데 덮개가 안 섰다")
    }

    @Test("배선(소스) — 막기 문지기가 업데이트 막기 다음에 덮개를 세운다 · 팀 카드 칸에는 나이 · 약관이 없다")
    func wiring() throws {
        let root = CheckCoreSourceLayout.repoRoot.appendingPathComponent("Sources/check")
        func code(_ file: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(file), encoding: .utf8)
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { line -> String in
                    let s = String(line)
                    guard let range = s.range(of: "//") else { return s }
                    return String(s[..<range.lowerBound])
                }
                .joined(separator: "\n")
        }
        let gate = try code("CheckUpdateRequiredView.swift")
        let block = try #require(gate.range(of: "CheckUpdateRequiredView(block: block)"))
        let cover = try #require(gate.range(of: "} else if store.showsGroupConsentCover {"), "문지기에 덮개 갈래가 없다")
        let content = try #require(gate.range(of: "content()"))
        #expect(block.lowerBound < cover.lowerBound && cover.lowerBound < content.lowerBound, "덮개 순서가 막기 → 덮개 → 본문이 아니다")
        #expect(gate.contains("CheckGroupConsentCover(store: store)"))
        let card = try code("CheckGroupAccountViews.swift")
        #expect(!card.contains("confirmAge") && !card.contains("submitAgeConfirmation"), "팀 카드 칸에 나이 · 약관 확인이 남았다")
    }

    @Test("덮개 [앱 끄기] — 막기 화면과 같은 글 · 같은 종료 문 · 단계 바깥(체크 · 안내 · 계정 삭제 모두 아래에)")
    func coverHasQuit() throws {
        // 검토 consent#2 — 덮개가 팝오버 바닥(로그아웃 · 앱 종료)까지 가린다. 메뉴 막대 앱은 팝오버 말고 끌 곳이 없다.
        let source = try String(contentsOf: CheckCoreSourceLayout.repoRoot.appendingPathComponent("Sources/check/CheckGroupConsentCover.swift"),
                                encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> String in
                let s = String(line)
                guard let range = s.range(of: "//") else { return s }
                return String(s[..<range.lowerBound])
            }
            .joined(separator: "\n")
        #expect(source.contains("Button(UpdateRequiredText.quit, action: onQuit)"), "덮개에 [앱 끄기]가 없다")
        #expect(source.contains("onQuit: @escaping () -> Void = { AppTerminationRequest.terminate() }"), "막기 화면과 다른 종료 문")
        // 단계 갈래(Group { … ask }) 바깥, 본문 맨 아래에 선다 — 어느 단계에서든 보인다.
        let body = try #require(source.range(of: "var body: some View {"))
        let stageEnd = try #require(source.range(of: "ask\n                }\n            }", range: body.upperBound..<source.endIndex),
                                    "단계 갈래 모양을 못 찾았다")
        // body 의 끝 = 첫 단계 뷰 선언 전. 그 사이(단계 갈래 뒤)에서 quitRow 를 써야 한다(선언만 있고 안 쓰면 빨강).
        let bodyEnd = try #require(source.range(of: "private var ask: some View", range: body.upperBound..<source.endIndex))
        let quitUse = source.range(of: "quitRow", range: stageEnd.upperBound..<bodyEnd.lowerBound)
        #expect(quitUse != nil, "[앱 끄기]가 본문 단계 갈래 뒤(어느 단계에서든 보이는 자리)에 없다")
        #expect(UpdateRequiredText.quit == "앱 끄기")
    }

    // MARK: - B. 렌더(창 없이)

    @Test("렌더 — 체크 단계 · 만 14세 미만 단계(팝오버 폭 · 높이 예산)")
    func renders() throws {
        let store = consentStore("consent-render", bootstrap: groupBoot())
        defer { stop(store) }
        let outDir = ProcessInfo.processInfo.environment["CHECK_CONSENT_RENDER_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        if let outDir { try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true) }
        var heights: [String: CGFloat] = [:]
        for name in ["ask", "under14"] {
            if name == "under14" { store.chooseConsentUnder14() } else { store.groupAccount.ageConfirmAge14 = true }
            let view = CheckGroupConsentCover(store: store, onQuit: {}).fixedSize(horizontal: false, vertical: true)
            let bitmap = try #require(CheckRenderSettle.bitmap(view, scale: 2), "\(name) 를 못 그렸다")
            #expect(CGFloat(bitmap.pixelsWide) / 2 == CheckGroupConsentCover.width, "\(name) 폭이 팝오버 폭과 다르다")
            heights[name] = CGFloat(bitmap.pixelsHigh) / 2
            if let outDir {
                let png = try #require(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: outDir.appendingPathComponent("wave4-consent-\(name).png"))
            }
        }
        for (name, height) in heights {
            #expect(height > 150 && height < 520, "\(name) 높이가 이상하다: \(height)")
        }
    }

    // MARK: - A① team_preview id · is_member

    @Test("① 미리보기 디코드 — 로그인 답은 id · is_member, anon 답은 둘 다 nil")
    func previewDecode() {
        let signedIn = F.decode(GroupPreviewResponse.self,
                                #"{"status":"ok","team":{"id":"\#(F.teamB)","name":"소마","member_count":3,"weekly_goal_hours":20,"join_policy":"open","visibility":"private","is_member":true}}"#)
        #expect(signedIn.team?.id == F.teamB && signedIn.team?.isMember == true)
        let anon = F.decode(GroupPreviewResponse.self, #"{"status":"ok","team":{"name":"소마","member_count":3}}"#)
        #expect(anon.team?.id == nil && anon.team?.isMember == nil)
    }

    @Test("① 이미 든 그룹(만료여도 ok + is_member) → '이미 든 그룹이에요 [열기]' · 그 id 로 연다 · team_join 안 부름")
    func previewAlreadyMemberOpensGroup() async {
        let host = "consent-preview-member"
        let store = consentStore(host, bootstrap: F.bootstrap()) { call, _ in
            switch call.rpc {
            case "team_preview":
                return Reply(body: #"{"status":"ok","team":{"id":"\#(F.teamB)","name":"소마","member_count":9,"weekly_goal_hours":20,"join_policy":"approval","visibility":"private","is_member":true}}"#)
            default: return nil
            }
        }
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member"), F.row(F.teamB, "소마", role: "member")]))
        #expect(store.selectedGroupID == F.teamA)
        store.openGroupPanel(.hub(.code))
        await store.previewInvite(code: "SOMA2026")
        let preview = store.groupState.invitePreview
        #expect(preview?.isAlreadyMember == true && preview?.canJoin == false, "이미 든 그룹인데 들어가기가 열렸다")
        #expect(store.groupState.invitePreviewMessage.isEmpty)
        #expect(await store.openAlreadyJoinedGroupFromPreview())
        #expect(store.selectedGroupID == F.teamB, "그 id 로 그룹을 열지 않았다")
        #expect(!store.isGroupPanelVisible && store.groupState.invitePreview == nil)
        #expect(!GroupStoreStubProtocol.calls(host: host).contains { $0.rpc == "team_join" }, "이미 든 그룹에 team_join 을 불렀다")
    }

    @Test("① 그룹 밖(is_member false) · anon 모양(id 없음)은 지금처럼 들어가기 · [열기] 없음")
    func previewNotMemberKeepsJoin() async {
        for (label, team) in [("outside", #"{"id":"\#(F.teamC)","name":"새벽","member_count":4,"is_member":false}"#),
                              ("no-id", #"{"name":"새벽","member_count":4,"is_member":true}"#)] {
            let host = "consent-preview-\(label)"
            let store = consentStore(host, bootstrap: F.bootstrap()) { call, _ in
                call.rpc == "team_preview" ? Reply(body: #"{"status":"ok","team":\#(team)}"#) : nil
            }
            defer { stop(store) }
            groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]))
            await store.previewInvite(code: "DAWN0001")
            #expect(store.groupState.invitePreview?.isAlreadyMember == false && store.groupState.invitePreview?.canJoin == true, "\(label)")
            #expect(await store.openAlreadyJoinedGroupFromPreview() == false, "\(label): [열기]가 돌았다")
            #expect(store.selectedGroupID == F.teamA, "\(label)")
        }
    }

    // MARK: - A③ team_status_board suspended

    @Test("③ 보드 줄 suspended — 없으면 false · 정지된 남은 근무 칸 없음('정지') · 정지된 내 줄은 그대로 · 비공개는 지금처럼")
    func suspendedBoardRows() {
        let now = Date()
        func member(_ id: String, _ name: String, suspended: Bool?, visible: Bool = true) -> String {
            var row = F.boardMember(id, name, role: "member", working: visible, since: visible ? now.addingTimeInterval(-1_800) : nil,
                                    today: visible ? 1_800 : 0, week: visible ? 20_000 : 0, visible: visible)
            if let suspended { row.removeLast(); row += #","suspended":\#(suspended)}"# }
            return row
        }
        let board = F.boardJSON(F.teamA, name: "아잉 스터디", goal: 40, myRole: "member", now: now, members: [
            member(F.me, "예성", suspended: true),
            member(F.minji, "민지", suspended: true),
            member(F.haneul, "하늘", suspended: false, visible: false),
            member(F.junho, "준호", suspended: nil),
        ])
        let decoded = F.decode(GroupBoard.self, board)
        #expect(decoded.members?.map(\.suspended) == [true, true, false, false], "suspended 기본값(없으면 false)이 틀렸다")

        let store = consentStore("consent-board-suspended", bootstrap: F.bootstrap())
        defer { stop(store) }
        groupScreenSeed(store, mine: F.mineJSON([F.row(F.teamA, "아잉 스터디", role: "member")]), board: board)
        let byID = Dictionary(uniqueKeysWithValues: store.teamMembers.map { ($0.id, $0) })
        let minji = try! #require(byID[F.minji])
        #expect(minji.suspended && minji.status == .offWork && minji.weeklyDurationSeconds == 0 && minji.todayDurationSeconds == 0,
                "정지된 남의 근무 칸이 남았다")
        #expect(store.displayPresence(of: minji, now: now) == .offWork)
        let me = try! #require(byID[F.me])
        #expect(!me.suspended && me.status == .working && me.weeklyDurationSeconds > 0, "정지된 내 줄이 바뀌었다")
        let haneul = try! #require(byID[F.haneul])
        #expect(!haneul.suspended && store.groupRowOverlay(for: F.haneul, now: store.clock())?.hidden == true, "비공개 줄 판정이 바뀌었다")
        #expect(byID[F.junho]?.suspended == false && byID[F.junho]?.status == .working)
        // 30초 박자 길(work_tick_v2 조립)도 같은 변환을 지난다 — 남의 정지 줄은 근무 칸이 없다.
        let row = TeamMemberStatus(groupBoardMember: decoded.members![1], boardNow: now)
        #expect(row.suspended && row.status == .offWork)
        let own = TeamMemberStatus(groupBoardMember: decoded.members![0], boardNow: now, isMe: true)
        #expect(!own.suspended && own.status == .working)
        #expect(GroupScreenCopy.suspendedChip == "정지")
    }
}
