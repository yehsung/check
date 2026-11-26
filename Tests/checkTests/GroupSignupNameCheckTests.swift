import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 — 가입 전 별명 미리 확인(`check_display_name`, 계약 §3-1 · ◇31 허용 경로 · G06 `profile__name_check`).
//  · 칸이 바뀌면 지난 줄을 지우고, 쉬었다가(0.5초 — 시험은 줄인다) **마지막 입력만** 한 번 묻는다.
//  · 줄: 쓸 수 있어요 / 이미 있는 별명이에요 / 쓸 수 없는 낱말이 들어 있어요 …. '이미 있음'만 가입 단추를 잠근다.
//  · 함수가 없으면(옛 서버) 아무것도 안 보이고 다시 묻지 않는다. legacy 가입 화면은 요청 0건(지금 바이트).
//  · 소셜 첫 로그인 별명 묻기는 로그인한 사람으로 묻는다(내 지금 별명이 taken 으로 안 나오게).

private typealias F = GroupScreensFixture
private typealias G2 = GroupScreens2Fixture
private typealias Reply = GroupStoreStubProtocol.Reply

@MainActor private func signedOutStore(_ host: String, release: String?, function: String = #function,
                                       handler: @escaping GroupStoreStubProtocol.Handler = { _, _ in nil }) -> WorkTimerStore {
    let store = groupScreenStore(host, bootstrap: nil, function: function, handler: handler)
    store.session = nil
    store.syncMessage = "로그인 필요"
    if let release { store.groupAccount.preLoginRelease = F.decode(ClientRelease.self, release) }
    store.groupAccount.nameCheckDelay = .milliseconds(30)
    return store
}

private let groupRelease = #"{"status":"ok","mode":"group","features":{"social_login":false}}"#
private let legacyRelease = #"{"status":"ok","mode":"legacy","features":{"social_login":false}}"#

private func nameCalls(_ host: String) -> [GroupStoreStubProtocol.Call] {
    GroupStoreStubProtocol.calls(host: host).filter { $0.rpc == "check_display_name" }
}

@Suite(.serialized)
@MainActor
struct GroupSignupNameCheckTests {
    // MARK: - 문구(순수)

    @Test("한 줄 — ok · taken · forbidden_word · impersonation · invalid(too_long · empty · 그 밖) · 모르는 값 · 상태 없음")
    func lineForEachStatus() {
        func line(_ json: String) -> DisplayNameCheckLine? {
            GroupAccountCopy.nameCheckLine(F.decode(DisplayNameCheckResponse.self, json))
        }
        #expect(line(#"{"status":"ok","display_name":"아잉러"}"#) == DisplayNameCheckLine(text: "쓸 수 있어요", tone: .available, blocksSubmit: false))
        #expect(line(#"{"status":"taken"}"#) == DisplayNameCheckLine(text: "이미 있는 별명이에요", tone: .problem, blocksSubmit: true))
        #expect(line(#"{"status":"forbidden_word"}"#) == DisplayNameCheckLine(text: "쓸 수 없는 낱말이 들어 있어요", tone: .problem, blocksSubmit: false))
        #expect(line(#"{"status":"impersonation"}"#)?.text == "운영자로 보일 수 있는 별명은 쓸 수 없어요")
        #expect(line(#"{"status":"impersonation"}"#)?.blocksSubmit == false)
        #expect(line(#"{"status":"invalid","reason":"too_long","max_length":12}"#)?.text == "별명은 12자까지 쓸 수 있어요")
        #expect(line(#"{"status":"invalid","reason":"too_long"}"#)?.text == "별명이 너무 길어요")
        #expect(line(#"{"status":"invalid","reason":"empty","max_length":12}"#) == nil)
        #expect(line(#"{"status":"invalid"}"#)?.text == "별명을 확인해 주세요")
        #expect(line(#"{"status":"not_enabled"}"#) == nil)
        #expect(line(#"{}"#) == nil)
        // 영어 낱말이 새지 않는다.
        for json in [#"{"status":"ok"}"#, #"{"status":"taken"}"#, #"{"status":"forbidden_word"}"#, #"{"status":"impersonation"}"#,
                     #"{"status":"invalid","reason":"too_long","max_length":12}"#] {
            let text = line(json)?.text ?? ""
            #expect(text.range(of: "[A-Za-z]", options: .regularExpression) == nil, "\(text)")
        }
    }

    // MARK: - 쉬었다 부르기

    @Test("그룹 이메일 가입 — 빠르게 친 세 글자는 마지막 것만 한 번 묻는다(anon · p_name) · 쉬기 전엔 요청 0 · 결과는 '쓸 수 있어요'")
    func debouncesToTheLastInput() async throws {
        let host = "name-check-debounce"
        let store = signedOutStore(host, release: groupRelease) { call, _ in
            call.rpc == "check_display_name" ? Reply(body: #"{"status":"ok","display_name":"아잉러"}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        store.groupAccount.nameCheckDelay = .milliseconds(150)
        #expect(store.appliesDisplayNameCheck(.signUp) && store.showsDisplayNameCheckSlot(.signUp))

        var last: Task<Void, Never>?
        for typed in ["아", "아잉", "아잉러"] {
            store.displayName = typed
            last = store.displayNameFieldDidChange(.signUp)
        }
        try await Task.sleep(for: .milliseconds(40))
        #expect(nameCalls(host).isEmpty, "쉬기 전에 물었다")
        await last?.value
        let calls = nameCalls(host)
        #expect(calls.count == 1, "글자마다 물었다: \(calls.map(\.body))")
        #expect(calls.first?.json["p_name"] as? String == "아잉러")
        #expect(calls.first?.authorization != "Bearer access-token", "로그인 전 가입 칸이 사용자 토큰을 실었다")
        #expect(store.groupAccount.signupNameCheck?.text == GroupAccountCopy.nameAvailable)
        #expect(store.groupAccount.signupNameCheck?.tone == .available)

        // 칸이 다시 바뀌면 지난 줄은 곧바로 지운다(낡은 '쓸 수 있어요'를 남기지 않는다). 빈 칸은 묻지 않는다.
        store.displayName = "  "
        #expect(store.displayNameFieldDidChange(.signUp) == nil)
        #expect(store.groupAccount.signupNameCheck == nil)
        #expect(nameCalls(host).count == 1)
    }

    @Test("이미 있는 별명 — 가입 단추 잠금 · Enter 길도 막고 말한다(가입 요청 0) · 칸을 고치면 풀린다")
    func takenLocksGroupSignUp() async {
        let host = "name-check-taken"
        let store = signedOutStore(host, release: groupRelease) { call, _ in
            call.rpc == "check_display_name" ? Reply(body: #"{"status":"taken"}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        store.email = "aing@example.com"
        store.password = "secret123"
        store.groupAccount.signupAge14 = true
        store.groupAccount.signupTermsAgreed = true
        #expect(store.canSubmitGroupSignUp)

        store.displayName = "예성"
        await store.displayNameFieldDidChange(.signUp)?.value
        #expect(store.groupAccount.signupNameCheck?.text == "이미 있는 별명이에요")
        #expect(!store.canSubmitGroupSignUp, "이미 있는 별명인데 가입 단추가 켜져 있다")
        #expect(store.signUpGroupMode() == nil)
        #expect(store.syncMessage == GroupAccountCopy.nameTaken)
        #expect(!GroupStoreStubProtocol.calls(host: host).contains { $0.path == "/auth/v1/signup" })

        store.displayName = "예성2"
        store.displayNameFieldDidChange(.signUp)?.cancel()
        #expect(store.groupAccount.signupNameCheck == nil)
        #expect(store.canSubmitGroupSignUp, "칸을 고쳤는데 낡은 결과로 잠겨 있다")
    }

    @Test("금칙어 · 사칭 · 길이 — 알려만 주고 단추는 잠그지 않는다(가입 때 서버가 다시 본다)")
    func otherProblemsDoNotLock() async {
        let host = "name-check-forbidden"
        let store = signedOutStore(host, release: groupRelease) { call, index in
            guard call.rpc == "check_display_name" else { return nil }
            return Reply(body: index == 0 ? #"{"status":"forbidden_word"}"# : #"{"status":"invalid","reason":"too_long","max_length":12}"#)
        }
        defer { groupScreenStopLoops(store) }
        store.groupAccount.signupAge14 = true
        store.groupAccount.signupTermsAgreed = true
        store.displayName = "나쁜말"
        await store.displayNameFieldDidChange(.signUp)?.value
        #expect(store.groupAccount.signupNameCheck?.text == "쓸 수 없는 낱말이 들어 있어요")
        #expect(store.canSubmitGroupSignUp)
        store.displayName = "아주아주아주아주긴별명이에요"
        await store.displayNameFieldDidChange(.signUp)?.value
        #expect(store.groupAccount.signupNameCheck?.text == "별명은 12자까지 쓸 수 있어요")
        #expect(store.canSubmitGroupSignUp)
    }

    @Test("늦게 온 답은 버린다 — 묻는 사이 칸이 바뀌면 그 답을 새 칸에 붙이지 않는다")
    func staleAnswerIsDropped() async {
        let host = "name-check-stale"
        let store = signedOutStore(host, release: groupRelease) { call, _ in
            call.rpc == "check_display_name" ? Reply(body: #"{"status":"taken"}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        store.groupAccount.nameCheckDelay = .zero
        store.displayName = "예성"
        let task = store.displayNameFieldDidChange(.signUp)
        // 화면 밖에서 칸만 바뀐 경우(onChange 가 아직 안 온 순간) — 답이 와도 지금 칸과 다르면 그리지 않는다.
        store.displayName = "다른 이름"
        await task?.value
        #expect(store.groupAccount.signupNameCheck == nil)
    }

    // MARK: - 함수 없음 · legacy

    @Test("함수 없음(옛 서버) — 아무것도 안 보이고 줄 자리도 접는다 · 다시 묻지 않는다 · 판 정보가 바뀌면 다시 물어 본다")
    func missingFunctionShowsNothing() async {
        let host = "name-check-missing"
        let store = signedOutStore(host, release: groupRelease)   // 스크립트 안 한 RPC = 없는 함수(PGRST202)
        defer { groupScreenStopLoops(store) }
        store.groupAccount.signupAge14 = true
        store.groupAccount.signupTermsAgreed = true
        store.displayName = "아잉러"
        await store.displayNameFieldDidChange(.signUp)?.value
        #expect(nameCalls(host).count == 1)
        #expect(store.groupAccount.signupNameCheck == nil)
        #expect(store.groupAccount.nameCheckUnavailable)
        #expect(!store.showsDisplayNameCheckSlot(.signUp), "함수가 없는데 줄 자리를 세웠다")
        #expect(store.canSubmitGroupSignUp, "함수가 없다고 가입을 막았다")

        store.displayName = "아잉러2"
        #expect(store.displayNameFieldDidChange(.signUp) == nil)
        try? await Task.sleep(for: .milliseconds(60))
        #expect(nameCalls(host).count == 1, "없는 함수를 또 불렀다")

        store.adoptPreLoginRelease(F.decode(ClientRelease.self, #"{"status":"ok","mode":"group","server_bundle":10,"features":{"social_login":false}}"#))
        #expect(!store.groupAccount.nameCheckUnavailable)
        #expect(store.showsDisplayNameCheckSlot(.signUp))
    }

    @Test("legacy 가입 화면(판 모름 · legacy 판) · 소셜 전용 판 — 별명 칸이 바뀌어도 요청 0건 · 줄 자리 없음")
    func legacySignupSendsNothing() async {
        for (label, release) in [("none", nil), ("legacy", legacyRelease),
                                 ("social", #"{"status":"ok","mode":"group","features":{"social_login":true}}"#)] as [(String, String?)] {
            let host = "name-check-legacy-\(label)"
            let store = signedOutStore(host, release: release) { _, _ in Reply(body: #"{"status":"ok"}"#) }
            defer { groupScreenStopLoops(store) }
            store.displayName = "예성"
            #expect(!store.appliesDisplayNameCheck(.signUp) && !store.showsDisplayNameCheckSlot(.signUp), "\(label)")
            #expect(store.displayNameFieldDidChange(.signUp) == nil, "\(label)")
            try? await Task.sleep(for: .milliseconds(60))
            #expect(GroupStoreStubProtocol.calls(host: host).isEmpty,
                    "\(label): legacy 가입 화면에서 요청을 냈다: \(GroupStoreStubProtocol.rpcs(host: host))")
            #expect(store.groupAccount.signupNameCheck == nil)
        }
        // 로그인한 뒤(가입 화면이 아님)도 묻지 않는다.
        let signedIn = groupScreenStore("name-check-signed-in", bootstrap: G2.boot())
        defer { groupScreenStopLoops(signedIn) }
        signedIn.groupAccount.preLoginRelease = F.decode(ClientRelease.self, groupRelease)
        #expect(!signedIn.appliesDisplayNameCheck(.signUp))
        #expect(signedIn.displayNameFieldDidChange(.signUp) == nil)
    }

    // MARK: - 소셜 첫 로그인 별명 정하기

    @Test("소셜 첫 로그인 별명 — 로그인 토큰으로 묻는다 · 이미 있으면 [시작하기] 잠금 · 누르면 막고 말한다(complete_profile 0)")
    func profileQuestionChecksWithToken() async {
        let host = "name-check-profile"
        let store = groupScreenStore(host, bootstrap: G2.boot(me: #"{"display_name_pending":true}"#)) { call, _ in
            call.rpc == "check_display_name" ? Reply(body: #"{"status":"taken"}"#) : nil
        }
        defer { groupScreenStopLoops(store) }
        store.groupAccount.nameCheckDelay = .milliseconds(20)
        groupScreenSeed(store, mine: F.mineJSON([]))
        #expect(store.pendingAccountQuestion == .completeProfile)
        #expect(store.appliesDisplayNameCheck(.profile) && !store.appliesDisplayNameCheck(.signUp))
        store.groupAccount.profileName = "민지"
        store.groupAccount.profileAge14 = true
        store.groupAccount.profileTermsAgreed = true
        #expect(store.canSubmitCompleteProfile)

        await store.displayNameFieldDidChange(.profile)?.value
        let call = nameCalls(host).first
        #expect(call?.authorization == "Bearer access-token", "로그인한 사람으로 묻지 않았다: \(call?.authorization ?? "nil")")
        #expect(call?.json["p_name"] as? String == "민지")
        #expect(store.groupAccount.profileNameCheck?.text == "이미 있는 별명이에요")
        #expect(!store.canSubmitCompleteProfile)
        #expect(await store.submitCompleteProfile() == false)
        #expect(store.groupAccount.profileMessage == GroupAccountCopy.nameTaken)
        #expect(!GroupStoreStubProtocol.rpcs(host: host).contains("complete_profile"))

        // 로그아웃하면 줄 · 대기 중인 물음을 비운다.
        store.groupAccount.resetForSignOut()
        #expect(store.groupAccount.profileNameCheck == nil && store.groupAccount.nameCheckTasks.isEmpty)
    }

    @Test("한 번 묻기가 없는 판(legacy 부트 · 별명 이미 정함)에서는 별명 칸 확인도 없다")
    func profileCheckClosedWithoutQuestion() async {
        let legacy = groupScreenStore("name-check-profile-legacy",
                                      bootstrap: G2.boot(mode: "legacy", groupsUI: false, teamChat: false,
                                                         me: #"{"display_name_pending":true}"#))
        defer { groupScreenStopLoops(legacy) }
        legacy.groupAccount.profileName = "민지"
        #expect(!legacy.appliesDisplayNameCheck(.profile))
        #expect(legacy.displayNameFieldDidChange(.profile) == nil)
        try? await Task.sleep(for: .milliseconds(40))
        #expect(nameCalls("name-check-profile-legacy").isEmpty)
    }
}
