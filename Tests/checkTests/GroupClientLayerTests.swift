import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 공용 층 ①② — 모든 PostgREST 요청 머리글 `x-aing-client` 와 426 `AING_UPDATE_REQUIRED`(계약 판 1 §0-3 · §7-3 A ·
// §13-2 ◇33·◇41·◇42, 설계 정본 .claude/restructure-1125/mac/checkcore-group-layer.md §2).
//
// 켜는 날부터 서버 문지기는 머리글 없는 비브라우저 요청을 **기본으로 막는다**. 그래서 한 자리라도 머리글이 빠지면 그 기능만
// 조용히 죽는다 — 여기서 (1) 공통 송신 셋이 머리글을 싣는지 (2) CheckCore 에 `authorizedRequest` 밖의 새 요청 몸통이 없는지
// (소스 계약) (3) 426 이 로그아웃이 아니라 막기 걸쇠로 가는지 (4) 막기 판정 경계를 잰다.

private let stubHost = "group-client-header-test"

private func makeService(identity: AingClientIdentity?) -> SupabaseWorkService {
    SupabaseWorkService(
        projectURL: URL(string: "http://\(stubHost)")!,
        anonKey: "anon-test-key",
        session: URLSession(configuration: .stubbed),
        clientIdentity: identity
    )
}

@Suite(.serialized)
struct GroupClientLayerTests {
    // MARK: - 1. 머리글

    @Test func headerValueShapeMatchesTheGatekeeperPattern() {
        // 문지기는 `^(macos|ios|android|windows)/[0-9]{1,9}$` 만 인정한다(◇34). 모양이 어긋나면 새 판도 막힌다.
        let mac = AingClientIdentity(platform: .macos, build: 142)
        let phone = AingClientIdentity(platform: .ios, build: 36)
        #expect(mac.headerValue == "macos/142")
        #expect(phone.headerValue == "ios/36")
        let pattern = try! NSRegularExpression(pattern: "^(macos|ios|android|windows)/[0-9]{1,9}$")
        for value in [mac.headerValue, phone.headerValue] {
            #expect(pattern.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) != nil)
        }
        #expect(AingClientIdentity.headerName == "x-aing-client")
    }

    @Test func identityComesFromInfoDictionaryAndUnknownBuildSendsNothing() {
        #expect(AingClientIdentity.from(info: ["CFBundleVersion": "142", "CFBundleShortVersionString": "0.4.0"], platform: .macos)?.headerValue == "macos/142")
        // 빌드를 모르면(개발 빌드) 정체가 없다 → 머리글을 싣지 않는다(틀린 판을 실으면 문지기가 멀쩡한 앱을 막는다).
        #expect(AingClientIdentity.from(info: [:], platform: .macos) == nil)
        #expect(AingClientIdentity.from(info: nil, platform: .macos) == nil)
        // 시험 실행의 기본값은 '안 붙임' — 시험 러너의 Bundle.main 빌드가 요청 골든에 섞이지 않게(check 개발 11-26).
        #expect(AingClientIdentity.current() == nil)
    }

    @Test func headerIsOnlyForOurOwnHost() {
        let project = URL(string: "https://xfnhfjvubetkdnfkfljg.supabase.co")!
        #expect(AingClientIdentity.shouldAttach(to: URL(string: "https://xfnhfjvubetkdnfkfljg.supabase.co/rest/v1/profiles")!, projectURL: project))
        // 남의 서버(GitHub · AI 리밋 제공자)에는 판 번호를 보내지 않는다.
        #expect(!AingClientIdentity.shouldAttach(to: URL(string: "https://api.github.com/repos/x/y")!, projectURL: project))
        #expect(!AingClientIdentity.shouldAttach(to: URL(string: "https://api.anthropic.com/api/oauth/usage")!, projectURL: project))
    }

    @Test func authorizedRequestCarriesEveryHeaderOnce() throws {
        let service = makeService(identity: AingClientIdentity(platform: .macos, build: 142))
        let request = try service.authorizedRequest(
            url: URL(string: "http://\(stubHost)/rest/v1/rpc/app_bootstrap")!,
            method: "POST", accessToken: "token-a", contentType: "application/json", prefer: "return=minimal"
        )
        #expect(request.value(forHTTPHeaderField: "x-aing-client") == "macos/142")
        #expect(request.value(forHTTPHeaderField: "apikey") == "anon-test-key")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer token-a")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Prefer") == "return=minimal")
        // 토큰이 없으면 Bearer 는 anon 키(지금 send 규칙 그대로).
        let anon = try service.authorizedRequest(url: URL(string: "http://\(stubHost)/rest/v1/rpc/client_release")!, method: "POST", accessToken: nil)
        #expect(anon.value(forHTTPHeaderField: "Authorization") == "Bearer anon-test-key")
    }

    @Test func noIdentityMeansNoHeaderButEverythingElseUnchanged() throws {
        let service = makeService(identity: nil)
        let request = try service.authorizedRequest(url: URL(string: "http://\(stubHost)/rest/v1/profiles")!, method: "GET", accessToken: "t")
        #expect(request.value(forHTTPHeaderField: "x-aing-client") == nil)
        #expect(request.value(forHTTPHeaderField: "apikey") == "anon-test-key")
    }

    @Test func realSendPathsCarryTheHeader() async throws {
        // 공통 송신(send · sendData)을 실제로 태워 스텁이 받은 요청의 머리글을 본다(세션 설정이 아니라 요청 한 장마다 붙는지).
        let host = stubHost
        let service = makeService(identity: AingClientIdentity(platform: .macos, build: 142))
        let before = URLProtocolStub.requests(forHost: host).count
        _ = try? await service.fetchTeamStatuses(accessToken: "t", teamID: "00000000-0000-0000-0000-0000000000aa")
        let sent = URLProtocolStub.requests(forHost: host).dropFirst(before)
        #expect(!sent.isEmpty, "요청이 나가지 않아 머리글을 잴 수 없다")
        for request in sent where request.url?.path.hasPrefix("/rest/v1") == true {
            #expect(request.value(forHTTPHeaderField: "x-aing-client") == "macos/142", "머리글 없는 요청: \(request.url?.path ?? "")")
        }
    }

    // MARK: - 2. 소스 계약 — CheckCore 에 새 요청 몸통을 만들지 않는다

    @Test func checkCoreBuildsServerRequestsOnlyThroughAuthorizedRequest() throws {
        // `URLRequest(` 를 직접 만드는 자리는 셋만 허용한다: authorizedRequest 자신 · 남의 서버(AI 리밋) · 일부러 토큰을 안 싣는 서명 주소 받기.
        // 게임 팀이 새 RPC 몸통을 손으로 만들면 여기서 빨개진다(그 요청은 켜는 날 426 으로 죽는다).
        let root = CheckCoreSourceLayout.repoRoot.appendingPathComponent("Sources/CheckCore")
        // 넷째(12-17 · 맥 0.4.7 윷 · 줄 새 화면): 윷 · 줄 그림 받기 — 공개 버킷(`/storage/v1/object/public/game-art/…`) 조건부 GET.
        //   storage 는 문지기를 지나지 않는다(그룹 개편 계약 · 서명 · 공개 URL 은 머리글 없이 통과). 앱 타깃의 다른 그림 받기(RummyArt ·
        //   TankArt …)와 같은 꼴이고, 아래 대조가 그 파일이 우리 RPC(`/rest/v1`)를 부르지 않음을 잰다.
        let allowed: Set<String> = ["SupabaseWorkHTTP.swift", "AILimitReaders.swift", "SupabaseWorkServicePrivateStorage.swift",
                                    "GamesYutTugArt.swift"]
        var offenders: [String] = []
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        for file in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            let code = text.split(separator: "\n", omittingEmptySubsequences: false)
                .map { line -> String in
                    let s = String(line)
                    guard let range = s.range(of: "//") else { return s }
                    return String(s[..<range.lowerBound])
                }
                .joined(separator: "\n")
            if code.contains("URLRequest("), !allowed.contains(file.lastPathComponent) {
                offenders.append(file.lastPathComponent)
            }
        }
        #expect(offenders.isEmpty, "authorizedRequest 밖에서 URLRequest 를 만든다: \(offenders)")
        // 대조: 허용한 파일에는 실제로 그 글자가 있다(검사가 비어서 초록인 것이 아님).
        let http = try String(contentsOf: root.appendingPathComponent("SupabaseWorkHTTP.swift"), encoding: .utf8)
        #expect(http.contains("URLRequest(url: url)"))
        let art = try String(contentsOf: root.appendingPathComponent("GamesYutTugArt.swift"), encoding: .utf8)
        #expect(art.contains("storage/v1/object/public/game-art/") && !art.contains("rest/v1") && !art.contains("Authorization"),
                "윷 · 줄 그림 받기가 공개 그림 말고 다른 것을 부른다 — authorizedRequest 로 옮길 것")
    }

    // MARK: - 3. 426

    @Test func status426WithFixedBodyTripsTheLatchAndKeepsTheServerMessage() async {
        let service = makeService(identity: nil)
        let body = Data(#"{"code":"AING_UPDATE_REQUIRED","message":"메뉴에서 새 버전으로 업데이트해 주세요","details":null,"hint":null}"#.utf8)
        #expect(service.updateRequiredLatch.snapshot == nil)
        let error = await service.serviceError(statusCode: 426, data: body)
        guard case .updateRequired(let message) = error else {
            Issue.record("426 이 updateRequired 로 가지 않았다: \(error)")
            return
        }
        #expect(message == "메뉴에서 새 버전으로 업데이트해 주세요")
        #expect(service.updateRequiredLatch.snapshot?.message == "메뉴에서 새 버전으로 업데이트해 주세요")
        // 로그아웃하지 않는다(일시 실패) — fatal 이면 토큰 갱신 경로가 로그아웃시킨다.
        #expect(AuthErrorRules.classify(error) == .transient)
        #expect(AuthErrorRules.message(for: error, fallback: "x") == "메뉴에서 새 버전으로 업데이트해 주세요")
    }

    @Test func codeAloneAlsoCountsEvenIfTheStatusIsNot426() async {
        // 게이트웨이가 상태를 바꿔도 code 글자로 잡는다(◇33 '둘 중 하나만 보여도').
        let service = makeService(identity: nil)
        let error = await service.serviceError(statusCode: 400, data: Data(#"{"code":"AING_UPDATE_REQUIRED","message":""}"#.utf8))
        guard case .updateRequired(let message) = error else {
            Issue.record("code 만 실린 거절을 놓쳤다: \(error)")
            return
        }
        #expect(message == nil)
        // 서버 문구가 비면 이 기기의 기본 문구(영어 원문을 띄우지 않는다).
        #expect(AuthErrorRules.message(for: error, fallback: "x") == UpdateGate.defaultMessage(for: .macos))
        #expect(UpdateGate.defaultMessage(for: .macos) == "메뉴에서 새 버전으로 업데이트해 주세요")
    }

    @Test func otherErrorsAreClassifiedExactlyAsBefore() async {
        // 426 판독을 맨 앞에 둬도 기존 갈래(23505 · 429 · 일반 4xx)는 그대로다.
        let service = makeService(identity: nil)
        let dup = await service.serviceError(statusCode: 409, data: Data(#"{"code":"23505","message":"duplicate key value violates unique constraint \"work_sessions_one_open_per_user\""}"#.utf8))
        #expect({ if case .sessionAlreadyOpen = dup { return true }; return false }())
        let limited = await service.serviceError(statusCode: 429, data: Data(#"{"message":"slow down"}"#.utf8))
        #expect({ if case .updateRequired = limited { return false }; return true }())
        #expect(service.updateRequiredLatch.snapshot == nil, "426 아닌 응답이 걸쇠를 세웠다")
    }

    // MARK: - 4. 막기 판정 · 문

    @Test func updateGateBoundaries() {
        let ok = ClientRelease(status: "ok", platform: "macos", minBuild: 142, latestBuild: 142)
        #expect(UpdateGate.decide(myBuild: 141, release: ok, bootstrap: nil, refusal: nil).isBlocked)
        #expect(!UpdateGate.decide(myBuild: 142, release: ok, bootstrap: nil, refusal: nil).isBlocked)
        #expect(!UpdateGate.decide(myBuild: 143, release: ok, bootstrap: nil, refusal: nil).isBlocked)
        // 빌드를 모르면 판 비교로는 막지 않는다 · 응답 없음 · ok 아님 = 막지 않음.
        #expect(!UpdateGate.decide(myBuild: nil, release: ok, bootstrap: nil, refusal: nil).isBlocked)
        #expect(!UpdateGate.decide(myBuild: 141, release: nil, bootstrap: nil, refusal: nil).isBlocked)
        #expect(!UpdateGate.decide(myBuild: 141, release: ClientRelease(status: "unknown_platform", minBuild: 999), bootstrap: nil, refusal: nil).isBlocked)
        // 서버가 실제로 거절 중이면(걸쇠) 빌드를 몰라도 막는다.
        let refused = UpdateRequiredLatch.Snapshot(message: "메뉴에서 새 버전으로 업데이트해 주세요", at: Date(timeIntervalSince1970: 0))
        #expect(UpdateGate.decide(myBuild: nil, release: nil, bootstrap: nil, refusal: refused).isBlocked)
    }

    @Test func gatesDefaultToTodaysBehaviourWhenTheServerIsOld() throws {
        // 옛 서버(app_bootstrap 없음) = 지금 화면: 그룹 화면 숨김 · 팀 키 근무 쓰기 · 지금 아바타 경로.
        let legacy = GroupGates.legacy
        #expect(!legacy.groupsUI && !legacy.personWorkKeys && !legacy.avatarFolder && !legacy.isGroupMode)
        // 판 1 응답(◇41·◇42): server_bundle 2 · person_work 참이면 사람 키.
        let json = Data(#"{"status":"ok","contract":1,"mode":"legacy","gate":"probe","server_bundle":2,"features":{"groups_ui":false,"person_work":true,"avatar_folder":true,"unknown_future":true}}"#.utf8)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let boot = try decoder.decode(AppBootstrap.self, from: json)
        let gates = GroupGates(bootstrap: boot)
        #expect(boot.serverBundle == 2)
        #expect(gates.personWorkKeys && gates.avatarFolder && !gates.groupsUI && !gates.isGroupMode)
        // probe 는 사용자에게 꺼진 것(◇42).
        #expect(boot.gate == .probe)
        #expect(boot.gate?.blocksUsers == false)
        #expect(GateMode.block.blocksUsers)
        // 칸이 빠진 판 1 응답(person_work 없음)은 group 모드여도 팀 키로 간다 — 칸이 이긴다(◇41).
        let noFlag = try decoder.decode(AppBootstrap.self, from: Data(#"{"status":"ok","contract":1,"mode":"group","features":{"groups_ui":true}}"#.utf8))
        #expect(!GroupGates(bootstrap: noFlag).personWorkKeys)
        #expect(GroupGates(bootstrap: noFlag).groupsUI)
    }

    @Test func clientReleaseCarriesTheLoginGateFeatures() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let release = try decoder.decode(ClientRelease.self, from: Data(#"{"status":"ok","platform":"macos","min_build":1,"latest_build":142,"contract":1,"mode":"legacy","gate":"off","server_bundle":0,"features":{"social_login":false,"person_work":false}}"#.utf8))
        #expect(release.serverBundle == 0)
        #expect(release.features?.personWork == false)
        #expect(!release.socialLoginEnabled)
        // 옛 서버 응답(칸 없음)도 그대로 읽힌다.
        let old = try decoder.decode(ClientRelease.self, from: Data(#"{"status":"ok","min_build":1,"latest_build":34}"#.utf8))
        #expect(old.contract == nil && old.features == nil && !old.socialLoginEnabled)
    }
}

// MARK: - 소셜 로그인 교환(공용 — 맥 브라우저 PKCE · 아이폰 애플 id_token)

@Suite(.serialized)
struct GroupSocialAuthTests {
    @Test func pkceChallengeIsS256Base64URL() {
        // RFC 7636 부록 B 의 예: verifier → challenge.
        let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
        #expect(PKCE.challenge(for: verifier) == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        let fresh = PKCE.makeVerifier()
        #expect(fresh.count == 43)
        #expect(!fresh.contains("+") && !fresh.contains("/") && !fresh.contains("="))
        #expect(PKCE.makeVerifier() != fresh, "로그인마다 새 verifier")
    }

    @Test func authorizeURLCarriesProviderRedirectAndChallenge() throws {
        let service = SupabaseWorkService(projectURL: URL(string: "https://example.supabase.co")!, anonKey: "anon", session: URLSession(configuration: .stubbed), clientIdentity: nil)
        let url = try service.socialAuthorizeURL(provider: .google, redirectTo: "aingcheck://auth/callback", codeChallenge: "abc")
        let items = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(url.path == "/auth/v1/authorize")
        #expect(items["provider"] == "google")
        #expect(items["redirect_to"] == "aingcheck://auth/callback")
        #expect(items["code_challenge"] == "abc")
        #expect(items["code_challenge_method"] == "s256")
    }

    @Test func grantBodiesAreSnakeCase() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = .sortedKeys
        let idToken = String(decoding: try encoder.encode(IDTokenGrantRequest(provider: "apple", idToken: "jwt", nonce: "n1")), as: UTF8.self)
        #expect(idToken == #"{"id_token":"jwt","nonce":"n1","provider":"apple"}"#)
        let noNonce = String(decoding: try encoder.encode(IDTokenGrantRequest(provider: "google", idToken: "jwt", nonce: nil)), as: UTF8.self)
        #expect(!noNonce.contains("nonce"), "nonce 가 없으면 키를 싣지 않는다")
        let pkce = String(decoding: try encoder.encode(PKCEGrantRequest(authCode: "c", codeVerifier: "v")), as: UTF8.self)
        #expect(pkce == #"{"auth_code":"c","code_verifier":"v"}"#)
    }
}
