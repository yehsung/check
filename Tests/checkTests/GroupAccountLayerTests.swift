import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 공용 층 — 계정 · 가입 · 순위 스위치 · 신고 · 공지(계약 판 1 §3-1 · §13-6 · §13-7, 설계 정본 §4-1).
// 세 가지를 잰다: (1) 요청 본문 바이트 — 새 키는 값이 있을 때만(§13-6 F), age_14 는 밑줄 그대로 · center 없음,
// (2) 계약 JSON 디코드(§13-6 J · §13-7), (3) 없는 함수(404 PGRST202)는 nil, 다른 오류는 그대로 던진다.

private let gaEncoder: JSONEncoder = {
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    encoder.outputFormatting = .sortedKeys
    return encoder
}()

private let gaDecoder: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return decoder
}()

private func gaBytes<T: Encodable>(_ value: T) throws -> String {
    String(decoding: try gaEncoder.encode(value), as: UTF8.self)
}

private func gaJSON(_ text: String) -> Data { Data(text.utf8) }

/// 옛 서버(묶음 전)의 '함수 없음' 응답 — PostgREST 404 PGRST202.
private let gaMissing = GomokuStubProtocol.Reply(
    status: 404,
    body: #"{"code":"PGRST202","message":"Could not find the function public.x in the schema cache","details":null,"hint":null}"#
)

private func gaService(_ host: String) -> SupabaseWorkService {
    SupabaseWorkService(projectURL: URL(string: "http://\(host)")!, anonKey: "anon", session: GomokuStubProtocol.session(),
                        clientIdentity: nil)
}

@Suite struct GroupAccountLayerTests {
    // MARK: - 1. 요청 본문 바이트

    @Test("요청 본문 — age_14 밑줄 · center 없음 · nil 인자는 키가 빠진다")
    func requestBodies() throws {
        #expect(try gaBytes(SignUpMetadata(displayName: "가", termsVersion: "2026-12-01"))
                == #"{"age_14":true,"display_name":"가","terms_version":"2026-12-01"}"#)
        let signUp = SignUpWithTermsRequest(email: "a@b.c", password: "pw", data: SignUpMetadata(displayName: "가", termsVersion: "t"))
        #expect(try gaBytes(signUp) == #"{"data":{"age_14":true,"display_name":"가","terms_version":"t"},"email":"a@b.c","password":"pw"}"#)
        #expect(try gaBytes(CompleteProfileRequest(pDisplayName: "가", pAgeConfirmed: true, pTermsVersion: "t"))
                == #"{"p_age_confirmed":true,"p_display_name":"가","p_terms_version":"t"}"#)
        #expect(try gaBytes(ConfirmAgeRequest(pTermsVersion: nil)) == "{}", "판 글자가 없으면 서버 기본값(null)")
        #expect(try gaBytes(ConfirmAgeRequest(pTermsVersion: "2026-12-01")) == #"{"p_terms_version":"2026-12-01"}"#)
        #expect(try gaBytes(SetRankVisibilityRequest(pBoard: .token, pScope: .global, pOn: true))
                == #"{"p_board":"token","p_on":true,"p_scope":"global"}"#)
        #expect(try gaBytes(ReportTargetRequest(pKind: .teamChat, pReason: "spam"))
                == #"{"p_kind":"team_chat","p_reason":"spam"}"#, "§13-6 J — 기본값 인자는 값이 있을 때만")
        #expect(try gaBytes(ReportTargetRequest(pKind: .profile, pReason: "abuse", pTargetUser: "u", pRef: "r", pTeamId: "t", pDetail: "d"))
                == #"{"p_detail":"d","p_kind":"profile","p_reason":"abuse","p_ref":"r","p_target_user":"u","p_team_id":"t"}"#)
        #expect(try gaBytes(PlatformRequest(pPlatform: ClientPlatform.macos.rawValue)) == #"{"p_platform":"macos"}"#)
        #expect(try gaBytes(DisplayNameRequest(pName: "가")) == #"{"p_name":"가"}"#)
        #expect(try gaBytes(OnOffRequest(pOn: false)) == #"{"p_on":false}"#)
    }

    // MARK: - 2. 디코드

    @Test("my_account · set_rank_visibility · report_target · app_notice_feed — 판 1 모양(§13-6 J · §13-7)")
    func account() throws {
        let account = try gaDecoder.decode(MyAccount.self, from: gaJSON("""
        {"status":"ok","user_id":"u","display_name":"가","display_name_pending":false,"providers":["email","apple"],
         "created_at":"2026-01-01T00:00:00Z","age_confirmed":true,"can_create_team":false,"suspended":{"until":null,"reason":"스팸"},
         "is_admin":false,"rank":{"token":{"group":true,"global":false},"minigame":{"group":false,"global":true},"duel":{"group":true,"global":true}},
         "brand_new":1}
        """))
        #expect(account.signedInWithApple)
        #expect(account.suspended?.reason == "스팸")
        #expect(account.rank?.pair(for: .token)?.global == false)
        #expect(account.rank?.pair(for: .minigame)?.global == true)
        #expect(account.rank?.pair(for: .duel)?.group == true)
        #expect(account.rank?.pair(for: "chess") == nil, "모르는 판은 nil")

        let rank = try gaDecoder.decode(SetRankVisibilityResponse.self, from: gaJSON(
            #"{"status":"ok","rank":{"token":{"group":true,"global":true},"minigame":{"group":true,"global":false},"duel":{"group":true,"global":false}}}"#))
        #expect(rank.status == .ok && rank.rank?.token == RankSwitchPair(group: true, global: true))

        let report = try gaDecoder.decode(ReportTargetResponse.self, from: gaJSON(#"{"status":"ok","report_id":"r-1"}"#))
        #expect(report.status == .ok && report.reportId == "r-1")

        let feed = try gaDecoder.decode(AppNoticeFeed.self, from: gaJSON("""
        {"status":"ok","items":[{"v":1,"id":"n1","title":"알림","body":"본문","link_url":"https://example.invalid","link_label":"보기","team_ids":["t1"]},
                                 {"v":1,"id":"n2","title":"모두","body":null,"link_url":null,"link_label":null,"team_ids":null}]}
        """))
        #expect(feed.items?.count == 2)
        #expect(feed.items?.first?.linkUrl == "https://example.invalid", "link_url → linkUrl(linkURL 이면 nil)")
        #expect(feed.items?.first?.teamIds == ["t1"])
        #expect(feed.items?.last?.teamIds == nil)

        let check = try gaDecoder.decode(DisplayNameCheckResponse.self, from: gaJSON(#"{"status":"impersonation"}"#))
        #expect(check.status == .impersonation)
        let profile = try gaDecoder.decode(CompleteProfileResponse.self, from: gaJSON(#"{"status":"ok","display_name":"새 별명"}"#))
        #expect(profile.displayName == "새 별명")
        let focus = try gaDecoder.decode(FocusModeResponse.self, from: gaJSON(#"{"status":"denied","focus_mode":false}"#))
        #expect(focus.status == .denied && focus.focusMode == false)
    }

    @Test("순위 한 판 — 지금 배열 · 봉투 둘 다 · '켜면 보여요'는 내 전체 스위치로(§13-6 H)")
    func scopedBoard() throws {
        struct Row: Decodable, Equatable { let userId: String; var displayName: String? }
        let array = try ScopedBoard<Row>.decode(from: gaJSON(#"[{"user_id":"u1","display_name":"가"}]"#), decoder: gaDecoder)
        #expect(array.rows == [Row(userId: "u1", displayName: "가")] && array.needOptIn == false)
        let envelope = try ScopedBoard<Row>.decode(from: gaJSON(#"{"status":"ok","items":[],"need_opt_in":true}"#), decoder: gaDecoder)
        #expect(envelope.rows.isEmpty && envelope.needOptIn)
        let rowsKey = try ScopedBoard<Row>.decode(from: gaJSON(#"{"status":"ok","rows":[{"user_id":"u2"}]}"#), decoder: gaDecoder)
        #expect(rowsKey.rows.map(\.userId) == ["u2"] && !rowsKey.needOptIn)
        #expect(throws: (any Error).self) { try ScopedBoard<Row>.decode(from: gaJSON(#""nope""#), decoder: gaDecoder) }

        // 서버는 배열 그대로(안 켰으면 빈 배열) — 클라가 자기 스위치로 세운다.
        #expect(ScopedBoard<Int>.resolved(rows: [], scope: .global, myGlobalSwitchOn: false).needOptIn)
        #expect(!ScopedBoard<Int>.resolved(rows: [], scope: .global, myGlobalSwitchOn: true).needOptIn)
        #expect(!ScopedBoard<Int>.resolved(rows: [], scope: .global, myGlobalSwitchOn: nil).needOptIn, "스위치를 모르면(옛 서버) 띄우지 않는다")
        #expect(!ScopedBoard<Int>.resolved(rows: [], scope: .group, myGlobalSwitchOn: false).needOptIn)
        #expect(!ScopedBoard<Int>.resolved(rows: [1], scope: nil, myGlobalSwitchOn: false).needOptIn, "범위 없음 = 지금 판")
    }

    // MARK: - 3. 서비스 — 경로 · 키 · 없는 함수 nil

    @Test("판 1 가입 — /auth/v1/signup · 메타 셋(center 없음) · 응답은 지금 가입과 같은 규칙")
    func signUpWithTerms() async throws {
        let host = "ga-signup-terms"
        GomokuStubProtocol.register(host: host) { _, _, _ in
            .init(body: #"{"access_token":"a","refresh_token":"r","user":{"id":"u-1","identities":[{"id":"i"}]}}"#)
        }
        let session = try await gaService(host).signUp(email: "a@b.c", password: "pw", displayName: "가", termsVersion: "2026-12-01")
        #expect(session?.userID == "u-1")
        let call = try #require(GomokuStubProtocol.calls(host: host).first)
        #expect(call.rpc == "/auth/v1/signup")
        let data = try #require(call.json["data"] as? [String: Any])
        #expect(Set(data.keys) == ["display_name", "age_14", "terms_version"], "center 가 실렸거나 키가 바뀌었다: \(data.keys)")
        #expect(data["age_14"] as? Bool == true && data["terms_version"] as? String == "2026-12-01")

        // 이미 있는 계정(200 + identities []) → 지금 가입과 같은 값으로 던진다.
        let dupHost = "ga-signup-terms-dup"
        GomokuStubProtocol.register(host: dupHost) { _, _, _ in .init(body: #"{"user":{"id":"u-2","identities":[]}}"#) }
        await #expect(throws: SupabaseWorkServiceError.emailAlreadyRegistered) {
            _ = try await gaService(dupHost).signUp(email: "a@b.c", password: "pw", displayName: "가", termsVersion: "t")
        }
    }

    @Test("얇은 함수 아홉 — 이름 · 키 · 토큰(anon 은 check_display_name 만)")
    func thinFunctionsHitTheContractNames() async throws {
        let host = "ga-thin-ok"
        GomokuStubProtocol.register(host: host) { rpc, _, _ in
            switch rpc {
            case "my_account": .init(body: #"{"status":"ok","user_id":"u","rank":{"token":{"group":true,"global":false}}}"#)
            case "set_rank_visibility": .init(body: #"{"status":"ok","rank":{"token":{"group":true,"global":true}}}"#)
            case "report_target": .init(body: #"{"status":"ok","report_id":"r9"}"#)
            case "app_notice_feed": .init(body: #"{"status":"ok","items":[]}"#)
            case "set_focus_mode": .init(body: #"{"status":"ok","focus_mode":true}"#)
            case "complete_profile": .init(body: #"{"status":"ok","display_name":"가"}"#)
            default: .init(body: #"{"status":"ok"}"#)
            }
        }
        let service = gaService(host)
        #expect(try await service.checkDisplayName("가")?.status == .ok)
        #expect(try await service.completeProfile(accessToken: "t", displayName: "가", ageConfirmed: true, termsVersion: "v")?.displayName == "가")
        #expect(try await service.confirmAge(accessToken: "t", termsVersion: nil)?.isOK == true)
        #expect(try await service.fetchMyAccount(accessToken: "t")?.rank?.token?.global == false)
        #expect(try await service.setFocusMode(accessToken: "t", on: true)?.focusMode == true)
        #expect(try await service.setRankVisibility(accessToken: "t", board: .token, scope: .global, on: true)?.rank?.token?.global == true)
        #expect(try await service.reportTarget(accessToken: "t", kind: .teamName, reason: "abuse", teamID: "team-1")?.reportId == "r9")
        #expect(try await service.fetchAppNoticeFeed(accessToken: "t", platform: .ios)?.items?.isEmpty == true)

        let calls = GomokuStubProtocol.calls(host: host)
        #expect(calls.map(\.rpc) == ["check_display_name", "complete_profile", "confirm_age", "my_account", "set_focus_mode",
                                     "set_rank_visibility", "report_target", "app_notice_feed"])
        #expect(calls[2].body == "{}", "confirm_age 판 글자 nil 은 빈 본문")
        #expect(calls[3].body == "{}", "인자 없는 함수는 {}")
        #expect(calls[5].json["p_board"] as? String == "token" && calls[5].json["p_scope"] as? String == "global")
        #expect(Set(calls[6].json.keys) == ["p_kind", "p_reason", "p_team_id"], "nil 인자 키가 실렸다: \(calls[6].json.keys)")
        #expect(calls[7].json["p_platform"] as? String == "ios", "플랫폼은 넘긴 값 그대로(시험 호스트의 current 가 아니다)")
    }

    @Test("없는 함수(404 PGRST202)는 nil · 서버 오류는 그대로 던진다")
    func missingFunctionIsNilOtherErrorsThrow() async throws {
        let host = "ga-thin-missing"
        GomokuStubProtocol.register(host: host) { _, _, _ in gaMissing }
        let service = gaService(host)
        #expect(try await service.checkDisplayName("가") == nil)
        #expect(try await service.completeProfile(accessToken: "t", displayName: "가", ageConfirmed: true, termsVersion: "v") == nil)
        #expect(try await service.confirmAge(accessToken: "t", termsVersion: "v") == nil)
        #expect(try await service.fetchMyAccount(accessToken: "t") == nil)
        #expect(try await service.setFocusMode(accessToken: "t", on: false) == nil)
        #expect(try await service.setRankVisibility(accessToken: "t", board: .minigame, scope: .group, on: false) == nil)
        #expect(try await service.reportTarget(accessToken: "t", kind: .profile, reason: "x", targetUserID: "u") == nil)
        #expect(try await service.fetchAppNoticeFeed(accessToken: "t", platform: .macos) == nil)

        let failing = "ga-thin-500"
        GomokuStubProtocol.register(host: failing) { _, _, _ in .init(status: 500, body: #"{"message":"boom"}"#) }
        await #expect(throws: (any Error).self) { _ = try await gaService(failing).fetchMyAccount(accessToken: "t") }
    }
}
