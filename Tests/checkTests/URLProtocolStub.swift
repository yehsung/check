import Foundation
@testable import check
@testable import CheckCore

extension URLSessionConfiguration {
    static var stubbed: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        return configuration
    }
}

final class URLProtocolStub: URLProtocol {
    // 기록 버퍼(요청/본문)는 여러 URLSession 워커 스레드가 동시에 append 하고 테스트 스레드가 읽으므로
    // 단일 NSLock 으로 모든 접근을 직렬화한다. 외부는 아래 정적 헬퍼로만 접근한다(직접 노출 금지).
    private nonisolated(unsafe) static var requests: [URLRequest] = []
    private nonisolated(unsafe) static var bodiesByHost: [String: [String]] = [:]
    private static let stateLock = NSLock()
    nonisolated(unsafe) static var patchWorkSessionsShouldFail = false
    nonisolated(unsafe) static var delayedHosts: Set<String> = []
    nonisolated(unsafe) static var responseDelay: TimeInterval = 0.15
    /// 이 접두어로 시작하는 호스트는 **항상** 지연 응답한다. delayedHosts 는 테스트마다 통째로 대입/초기화하는
    /// 프로세스 전역 값이라, 병렬로 도는 다른 스위트의 defer 가 내 지연을 지워 레이스 재현이 무음으로 깨진다
    /// (실제로 그렇게 사라져 in-flight 창이 0이 된 적이 있다). 접두어 규약은 아무도 대입하지 않아 안전하다.
    static let alwaysDelayedHostPrefix = "delayed-"

    private var isStopped = false

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        // 본문은 **한 번만** 읽는다 — httpBodyStream 은 소비되면 두 번째 읽기가 빈 문자열이라, 기록과 판정이
        // 같은 값을 봐야 한다(PostgREST 규칙 재현이 본문을 본다).
        let body = Self.bodyText(from: request)
        Self.record(request: request, bodyText: body)
        // 0.4.9: abandoned-session · stale-today 호스트군의 닫기 PATCH 를 기억한다(넛지 재개의 그 행 GET 이 돌려줄 값 — 아래 MARK).
        Self.rememberCloseFactsPatch(request: request, body: body)

        // 상태를 **바꾸는** 호스트(23505 재현)는 요청당 **한 번만** 판정해야 한다. 아래 responseData 와
        // statusCode 는 서로 다른 호출이라, 둘 다에서 판정하면 같은 INSERT 가 표에 두 번 들어가고
        // (열린 행이 둘) PATCH 도 두 번 닫힌다 — 상태 없는 분기들에는 없던 함정이다.
        // 그래서 여기서 한 번 접고, 그 결과를 상태코드와 본문에 **같이** 쓴다.
        let outcome = Self.statefulOutcome(for: request, body: body)
        let responseData = outcome?.data ?? Self.responseData(for: request, body: body)
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: outcome?.statusCode ?? Self.statusCode(for: request, body: body),
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!

        let delivery = StubDelivery(proto: self, response: response, data: responseData)
        if let host = request.url?.host,
           Self.delayedHosts.contains(host) || host.hasPrefix(Self.alwaysDelayedHostPrefix) {
            DispatchQueue.global().asyncAfter(deadline: .now() + Self.responseDelay) {
                delivery.run()
            }
        } else {
            delivery.run()
        }
    }

    override func stopLoading() {
        isStopped = true
    }

    private final class StubDelivery: @unchecked Sendable {
        let proto: URLProtocolStub
        let response: HTTPURLResponse
        let data: Data

        init(proto: URLProtocolStub, response: HTTPURLResponse, data: Data) {
            self.proto = proto
            self.response = response
            self.data = data
        }

        func run() {
            guard !proto.isStopped else { return }
            proto.client?.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            proto.client?.urlProtocol(proto, didLoad: data)
            proto.client?.urlProtocolDidFinishLoading(proto)
        }
    }

    // 기록 헬퍼. 요청과 그 본문을 잠금 아래에서 원자적으로 함께 적재한다(zip 정합성 유지).
    private static func record(request: URLRequest, bodyText: String) {
        stateLock.lock()
        defer { stateLock.unlock() }
        requests.append(request)
        bodiesByHost[request.url?.host ?? "", default: []].append(bodyText)
    }

    static func requests(forHost host: String) -> [URLRequest] {
        stateLock.lock()
        defer { stateLock.unlock() }
        return requests.filter { $0.url?.host == host }
    }

    static func bodyText(forHost host: String) -> String {
        stateLock.lock()
        defer { stateLock.unlock() }
        return bodiesByHost[host, default: []].joined(separator: "\n")
    }

    // 호스트별 본문 배열. requests(forHost:)와 순서가 대응하므로 zip 으로 요청-본문을 짝지을 수 있다.
    static func bodies(forHost host: String) -> [String] {
        stateLock.lock()
        defer { stateLock.unlock() }
        return bodiesByHost[host, default: []]
    }

    private static func bodyText(from request: URLRequest) -> String {
        if let body = request.httpBody {
            return String(data: body, encoding: .utf8) ?? ""
        }

        guard let stream = request.httpBodyStream else {
            return ""
        }

        stream.open()
        defer { stream.close() }

        var data = Data()
        let bufferSize = 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }

        while stream.hasBytesAvailable {
            let count = stream.read(buffer, maxLength: bufferSize)
            if count <= 0 {
                break
            }
            data.append(buffer, count: count)
        }

        return String(data: data, encoding: .utf8) ?? ""
    }

    /// PostgREST 규칙: **배열 본문의 키 집합이 행마다 다르면** 스키마를 보기도 전에 400 PGRST102 로 통째 거절된다
    /// ("All object keys must match" — 프로덕션 PostgREST 14.5 실측). 이 스텁이 그 규칙을 흉내내지 않던 동안,
    /// codex_account 가 있는 날과 없는 날이 섞인 일별 upsert 본문이 계약 테스트에서 초록으로 통과했다(v0.2.41 리뷰 P0) —
    /// 그 모양은 실제 서버에 **단 한 줄도** 저장되지 않는다. 모든 /rest/v1 POST 에 걸어 새 배열 업로드도 함께 막는다.
    static func hasMismatchedObjectKeys(_ body: String) -> Bool {
        guard let rows = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [[String: Any]], rows.count > 1
        else { return false }
        return Set(rows.map { Set($0.keys) }).count > 1
    }

    private static func statusCode(for request: URLRequest, body: String) -> Int {
        if request.url?.path.hasPrefix("/rest/v1/") == true, request.httpMethod == "POST",
           hasMismatchedObjectKeys(body) {
            return 400
        }
        // 일별 토큰 upsert 만 5xx 로 떨어뜨리는 호스트(v0.2.41): 실패가 장부를 갱신하지 않고 재시도 플래그를 세우는지,
        // 그리고 서버 조회 실패가 잔디를 얼리지 않는지 검증용. 월간 표는 정상 응답해야 '일별 실패는 독립'을 볼 수 있다.
        if request.url?.host?.hasPrefix("v0241-daily-fails") == true,
           request.url?.path == "/rest/v1/token_usage_device_daily" {
            return 500
        }
        // 일별 토큰 **조회**만 5xx 인 호스트: performLoadInsights 의 catch(tokenRows = nil) 와 폴백 겹치기를 실제로 태운다.
        if request.url?.host == "insights-token-get-fails",
           request.url?.path == "/rest/v1/token_usage_device_daily",
           request.httpMethod == "GET" {
            return 500
        }
        if request.url?.host == "invalid-key" {
            return 401
        }
        if request.url?.host == "invalid-login" && request.url?.path == "/auth/v1/token" {
            return 400
        }
        if request.url?.host == "email-not-confirmed" && request.url?.path == "/auth/v1/token" {
            return 400
        }
        // 접두어 매칭이다(`v0241-daily-fails` 와 같은 규약): 요청 **수를 세는** 테스트는 자기만의 호스트가
        // 필요하다 — 공용 이름 하나를 쓰면 병렬로 도는 다른 스위트의 POST 가 그 집계에 섞인다.
        if request.url?.host?.hasPrefix("schema-missing") == true, request.url?.path.hasPrefix("/rest/v1/") == true {
            return 404
        }
        // v0.3.37 옛 서버 재현: `p_week_offset` 을 **아직 모르는** team_weekly_leaderboard.
        // PostgREST 는 본문 키로 함수를 고르므로, 그 키가 실린 요청만 PGRST202 로 떨어지고 무인자 `{}` 는 성공한다
        // — 클라의 '한 번에 한해 옛 모양으로 물러서기'가 실제로 도는지 보려면 이 비대칭이 필요하다.
        if isLegacyLeagueMiss(request, body: body) {
            return 404
        }
        // 만료 access token 재현. 정확 일치가 아니라 **접미어** 매칭인 이유는 지연 응답 규약(alwaysDelayedHostPrefix)
        // 과 조합해야 하기 때문이다 — "delayed-expired-token" 처럼 접두어+접미어를 동시에 만족하는 호스트로만
        // "grant 가 in-flight 인 사이에 낡은 토큰으로 요청이 나가면 두 번째 grant 가 터진다"를 재현할 수 있다.
        if request.url?.host?.hasSuffix("expired-token") == true,
           request.url?.path.hasPrefix("/rest/v1/") == true,
           request.value(forHTTPHeaderField: "Authorization") == "Bearer old-access-token" {
            return 401
        }
        // 〔C03 3차〕 같은 호스트군이 실행 복원의 만료 자리표시(`SupabaseSession.expiredAccessTokenPlaceholder` — 서명 가짜)도 거절한다.
        // 본문은 아래 responseData 의 짝: 서명 검사에서 먼저 떨어지는 PostgREST 의 실제 모양(PGRST301 · JWSInvalidSignature).
        if request.url?.host?.hasSuffix("expired-token") == true,
           request.url?.path.hasPrefix("/rest/v1/") == true,
           request.value(forHTTPHeaderField: "Authorization") == "Bearer \(SupabaseSession.expiredAccessTokenPlaceholder)" {
            return 401
        }
        // 〔C03 3차〕 `revoked-` 호스트는 refresh grant 를 GoTrue 처럼 거절한다(회전 전 토큰 재사용 · 세션 가족 폐기) — 치명 갈래 재현.
        if request.url?.host?.hasPrefix("revoked-") == true, request.url?.path == "/auth/v1/token" {
            return 400
        }
        if request.url?.host == "stop-fails",
           request.url?.path == "/rest/v1/work_sessions",
           request.httpMethod == "PATCH" {
            return 500
        }
        // 참여코드 RPC 만 일시 실패(500)시키는 호스트 — loadMyInviteCode do/catch 가 기존 코드를 지우지 않는지 검증용.
        if request.url?.host == "invite-code-fails",
           request.url?.path == "/rest/v1/rpc/my_team_invite_code" {
            return 500
        }
        // 개인 기록 조회만 실패(500)시키는 호스트 — 실패가 "불러오는 중…"에 갇히지 않는지(insightsFailed) 검증용.
        if request.url?.host == "insights-fetch-fails",
           request.url?.path == "/rest/v1/work_sessions",
           request.httpMethod == "GET" {
            return 500
        }
        // 토큰 순위 RPC 만 일시 실패(500)시키는 호스트 — 월 이동 중 실패가 본문에 동기화 문구를 남기지 않는지
        // (tokenBoardFailed) 검증용. 다른 조회(멤버십 등)는 정상 응답해야 스토어 준비가 된다.
        if request.url?.host == "token-board-fails",
           request.url?.path == "/rest/v1/rpc/token_usage_board" {
            return 500
        }
        // 팀 리그 RPC 만 일시 실패(500)시키는 호스트(v0.3.37) — 과거 주 조회 실패가 "그 주엔 아무도 안 일했다"는
        // **사실로 읽히지 않는지**(leagueFailed) 검증용. 404 계열을 쓰면 옛 서버 폴백으로 접혀 실패가 안 된다.
        if request.url?.host?.contains("league-fails") == true,
           request.url?.path == "/rest/v1/rpc/team_weekly_leaderboard" {
            return 500
        }
        // 새 기기별 표만 없는 서버(= v0.2.11 마이그레이션 미적용) 재현 호스트: 옛 표 업로드는 성공하고
        // 새 표만 404(PGRST205)로 거부된다 — 스키마 부재가 화면 문구로 드러나는지 검증용.
        if request.url?.host == "device-table-missing",
           request.url?.path == "/rest/v1/token_usage_device_monthly" {
            return 404
        }
        // v0.2.40 스캐너 하트비트만 5xx 로 떨어뜨리는 호스트. 도장(lastTokenScanHeartbeatAt)이 **성공에만**
        // 찍혀 실패한 스캔이 다음 주기에 그대로 재시도되는지 검증용 — 실패에도 도장을 찍으면 그 스캔의 사실은
        // 영영 서버에 안 남고, "안 씀"과 "스캐너 죽음"을 가를 신호가 그 창에서 사라진다.
        if request.url?.host?.hasPrefix("v0240-hb-fails") == true,
           request.url?.path == "/rest/v1/token_usage_device_monthly" {
            return 500
        }
        // 기기별 소유 주장 표만 없는 서버(= 이 릴리스의 마이그레이션 미적용) 재현 호스트.
        // 팀 상태 폴링이 이 404 하나로 통째로 죽지 않는지(= 앱이 서버 배포 순서에 인질로 잡히지 않는지) 검증용.
        if request.url?.host == "status-device-table-missing",
           request.url?.path == "/rest/v1/work_status_devices" {
            return 404
        }
        // ultra_wallet_sync RPC 가 **아직 없는 서버**(브루 배포가 db push 보다 앞선 창) 재현 호스트.
        // 404 + "schema cache" 문구가 PGRST202 의 실제 모양이고, 서비스가 그걸 .ultraWalletUnavailable 로
        // 접는지 검증한다(재던지면 "네트워크 실패"와 구별이 사라진다).
        if request.url?.host?.contains("wallet-missing") == true,
           request.url?.path == "/rest/v1/rpc/ultra_wallet_sync" {
            return 404
        }
        if request.url?.host == "retry-toggle",
           request.url?.path == "/rest/v1/work_sessions",
           request.httpMethod == "PATCH" {
            return patchWorkSessionsShouldFail ? 500 : 200
        }

        // 미니게임 점수 upsert(return=minimal)는 실서버처럼 204 빈 본문이다.
        if request.url?.path == "/rest/v1/minigame_daily_scores", request.httpMethod == "POST" {
            return 204
        }

        return request.url?.path == "/rest/v1/work_sessions" ? 201 : 200
    }

    private static func responseData(for request: URLRequest, body: String) -> Data {
        // 위 statusCode 의 400 과 짝. 실제 PostgREST 응답 모양 그대로다(code/message).
        if request.url?.path.hasPrefix("/rest/v1/") == true, request.httpMethod == "POST",
           hasMismatchedObjectKeys(body) {
            return Data(#"{"code":"PGRST102","message":"All object keys must match","details":null,"hint":null}"#.utf8)
        }
        if request.url?.host == "invalid-key" {
            return Data(
                """
                {"message":"Invalid API key","hint":"Double check your Supabase `anon` or `service_role` API key."}
                """.utf8
            )
        }
        if request.url?.host == "invalid-login" && request.url?.path == "/auth/v1/token" {
            return Data(#"{"msg":"Invalid login credentials","code":400}"#.utf8)
        }
        if request.url?.host == "email-not-confirmed" && request.url?.path == "/auth/v1/token" {
            return Data(#"{"msg":"Email not confirmed","code":400}"#.utf8)
        }
        // 상태 코드 쪽과 **같은 접두어 규약**이다 — 둘이 갈리면 `schema-missing-…` 호스트가 404 를 받으면서
        // 본문만 다른 모양이 되고, 그 어긋남은 다음 사람이 디버깅으로만 알게 된다.
        if request.url?.host?.hasPrefix("schema-missing") == true, request.url?.path.hasPrefix("/rest/v1/") == true {
            return Data(#"{"code":"PGRST205","message":"Could not find the table 'public.work_statuses' in the schema cache"}"#.utf8)
        }
        if isLegacyLeagueMiss(request, body: body) {
            // 2026-09-12 사고 때 실서버가 돌려준 본문 모양 그대로(함수·인자 이름만 이 건의 것으로).
            return Data(#"{"code":"PGRST202","details":"Searched for the function public.team_weekly_leaderboard with parameter p_week_offset, but no matches were found in the schema cache.","hint":null,"message":"Could not find the function public.team_weekly_leaderboard(p_week_offset) in the schema cache"}"#.utf8)
        }
        if request.url?.host?.hasSuffix("expired-token") == true,
           request.url?.path.hasPrefix("/rest/v1/") == true,
           request.value(forHTTPHeaderField: "Authorization") == "Bearer old-access-token" {
            return Data(#"{"code":"PGRST301","message":"JWT expired"}"#.utf8)
        }
        if request.url?.host?.hasSuffix("expired-token") == true,
           request.url?.path.hasPrefix("/rest/v1/") == true,
           request.value(forHTTPHeaderField: "Authorization") == "Bearer \(SupabaseSession.expiredAccessTokenPlaceholder)" {
            return Data(#"{"code":"PGRST301","details":null,"hint":null,"message":"JWSError JWSInvalidSignature"}"#.utf8)
        }
        if request.url?.host?.hasPrefix("revoked-") == true, request.url?.path == "/auth/v1/token" {
            return Data(#"{"code":400,"error_code":"refresh_token_already_used","msg":"Invalid Refresh Token: Already Used"}"#.utf8)
        }
        if request.url?.host == "device-table-missing",
           request.url?.path == "/rest/v1/token_usage_device_monthly" {
            return Data(
                #"{"code":"PGRST205","message":"Could not find the table 'public.token_usage_device_monthly' in the schema cache"}"#.utf8
            )
        }
        if request.url?.host == "status-device-table-missing",
           request.url?.path == "/rest/v1/work_status_devices" {
            return Data(
                #"{"code":"PGRST205","message":"Could not find the table 'public.work_status_devices' in the schema cache"}"#.utf8
            )
        }
        // take_pokes 는 인자 없는 RPC 라 '받을 게 없음'의 정상 응답이 빈 배열이다. 미등록으로 두면 Data() 가
        // 돌아가 [TakenPokeRow] 디코드가 조용히 throw 되는데, 스토어의 catch 가 그걸 삼켜 "요청은 나갔는데
        // 전달 경로만 죽은" 상태가 테스트에 전혀 드러나지 않는다(건수만 세는 테스트는 통과해 버린다).
        if request.url?.path == "/rest/v1/rpc/take_pokes" {
            return Data("[]".utf8)
        }
        // 미니게임 순위 RPC 둘도 '아무도 없음'의 정상 응답이 빈 배열이다(take_pokes 와 같은 이유 — Data() 는 디코드 throw).
        if request.url?.path == "/rest/v1/rpc/minigame_board" || request.url?.path == "/rest/v1/rpc/minigame_yesterday_winner" {
            return Data("[]".utf8)
        }
        // 내 공개 설정 조회(profiles GET)도 정상 1행을 돌려준다. 미등록이면 loadTokenUsagePrivacyIfNeeded 의
        // loaded 래치가 영영 안 서서 폴링 tick 마다 같은 GET 이 재발사되고, 요청 건수를 세는 테스트가 흔들린다.
        if request.url?.path == "/rest/v1/profiles", request.httpMethod == "GET" {
            return Data(#"[{"token_usage_public":true}]"#.utf8)
        }
        // v0.3.47 기기 축: 메인 맥 고르개가 읽는 두 조회. **등록해야 한다** — 미등록이면 `Data()` 가 돌아가
        // 디코드가 조용히 throw 되고, 그러면 "목록을 못 받았다"와 "내 맥이 하나도 없다"를 가를 수 없다
        // (고르개가 안 보이는 두 이유가 테스트에서 같은 모양이 된다).
        if request.url?.path == "/rest/v1/ai_limits", request.httpMethod == "GET" {
            return aiLimitsRosterData(for: request)
        }
        if request.url?.path == "/rest/v1/ai_limits_prefs", request.httpMethod == "GET" {
            return aiLimitsPrefsData(for: request)
        }
        if request.url?.path == "/rest/v1/rpc/ultra_wallet_sync" {
            return ultraWalletSyncData(for: request)
        }
        if request.url?.path == "/rest/v1/rpc/lookup_team_by_code" {
            return lookupTeamByCodeData(for: request)
        }
        if request.url?.path == "/rest/v1/rpc/join_team" {
            return joinTeamData(for: request)
        }
        if request.url?.path == "/rest/v1/rpc/create_team" {
            return createTeamData()
        }
        if request.url?.path == "/rest/v1/rpc/my_team_invite_code" {
            return myInviteCodeData(for: request)
        }
        if request.url?.path == "/rest/v1/rpc/team_weekly_leaderboard" {
            return teamLeaderboardData(for: request, body: body)
        }
        if request.url?.path == "/rest/v1/memberships", request.httpMethod == "GET" {
            return membershipsData(for: request)
        }
        if request.url?.path == "/rest/v1/work_statuses" {
            return workStatusesData(for: request)
        }
        if request.url?.path == "/rest/v1/work_status_devices", request.httpMethod == "GET" {
            return workStatusDevicesData(for: request)
        }
        if request.url?.path == "/rest/v1/work_sessions", request.httpMethod == "GET" {
            return workSessionsData(for: request)
        }
        // 세션 열기 POST 는 **들어간 행을 돌려준다** — 실서버 PostgREST 가 `Prefer: return=representation`
        // 에 하는 그대로다(v0.3.45). 빈 본문을 돌려주면 `startWork` 가 "행을 못 받았다"로 읽어
        // 세션 확인 도장이 안 찍히고, 그러면 공유 행 게이트가 닫혀 **정상 근무의 하트비트까지 죽는다** —
        // 스텁이 서버보다 가난해서 제품 코드가 빨개지는 전형적인 자리라 여기서 사실을 맞춘다.
        // 닫는 PATCH(ended_at 포함)는 기존 분기들이 맡는다.
        if request.url?.path == "/rest/v1/work_sessions",
           request.httpMethod == "POST",
           (request.value(forHTTPHeaderField: "Prefer") ?? "").contains("return=representation"),
           let object = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any],
           let id = object["id"] as? String {
            let echoed: [String: Any] = [
                "id": id.lowercased(),
                "user_id": object["user_id"] as? String ?? "",
                "started_at": object["started_at"] as? String ?? "",
                "ended_at": object["ended_at"] as Any,
                "duration_seconds": object["duration_seconds"] as Any,
            ].compactMapValues { $0 is NSNull ? nil : $0 }
            return (try? JSONSerialization.data(withJSONObject: [echoed])) ?? Data("[]".utf8)
        }
        if request.url?.path == "/rest/v1/token_usage_monthly", request.httpMethod == "GET" {
            return legacyTokenUsageData(for: request)
        }
        // 일별 토큰 표(v0.2.41 토큰 잔디) 조회. 미등록이면 Data() 가 돌아가 [TokenUsageDailyRow] 디코드가 throw 되고,
        // 스토어는 그것을 '독립 실패'로 삼켜 토큰 잔디만 조용히 비운다 — 근무 기록 테스트가 초록인 채로 토큰 경로가
        // 한 번도 성공하지 않는다. 기본은 빈 배열(행 없음), 픽스처 호스트는 아래에서 갈라 준다.
        if request.url?.path == "/rest/v1/token_usage_device_daily", request.httpMethod == "GET" {
            return tokenDailyData(for: request)
        }
        if request.url?.path == "/auth/v1/token",
           request.url?.query?.contains("grant_type=refresh_token") == true
        {
            return Data(
                """
                {
                  "access_token": "refreshed-token",
                  "refresh_token": "next-refresh-token",
                  "user": { "id": "00000000-0000-0000-0000-000000000002" }
                }
                """.utf8
            )
        }
        if request.url?.path == "/auth/v1/token" {
            return Data(
                """
                {
                  "access_token": "signed-in-token",
                  "refresh_token": "signed-in-refresh-token",
                  "user": { "id": "00000000-0000-0000-0000-000000000002" }
                }
                """.utf8
            )
        }

        guard request.url?.path == "/auth/v1/signup" else {
            return Data()
        }

        return Data(
            """
            {
              "access_token": "signed-up-token",
              "refresh_token": "signed-up-refresh-token",
              "user": { "id": "00000000-0000-0000-0000-000000000002" }
            }
            """.utf8
        )
    }

    /// `ai_limits?select=device_id,device_label,observed_at` 픽스처(v0.3.47 · 메인 맥 고르개).
    /// 호스트 **조각**으로 모양을 가른다(조각이라 `ai-devices-two-ai-prefs-chosen` 처럼 겹쳐 쓸 수 있다).
    /// 기본은 빈 배열 = "서버에 내 행이 없다"(고르개가 안 보이는 정상 상태).
    ///
    /// ★ `ai-devices-two` 의 행 순서와 라벨은 **일부러 심술궂다**: 최근에 일한 맥(MAC-B)이 **뒤에** 오고,
    ///   MAC-A 의 **가장 새 행은 라벨이 null** 이다(이름을 모르던 옛 빌드가 마지막으로 쓴 행). 접기가
    ///   정렬을 실제로 하는지, 그리고 그 null 이 이름을 **지우지 않는지**를 이 모양만이 가른다.
    private static func aiLimitsRosterData(for request: URLRequest) -> Data {
        let host = request.url?.host ?? ""
        if host.contains("ai-devices-two") {
            let rows = #"[{"device_id":"MAC-A","device_label":"Mac mini","observed_at":"2026-10-08T01:00:00Z"},"#
                + #"{"device_id":"MAC-A","device_label":null,"observed_at":"2026-10-08T02:00:00Z"},"#
                + #"{"device_id":"MAC-B","device_label":"예성의 MacBook Pro","observed_at":"2026-10-08T03:00:00Z"}]"#
            return Data(rows.utf8)
        }
        if host.contains("ai-devices-one") {
            return Data(#"[{"device_id":"MAC-A","device_label":"Mac mini","observed_at":"2026-10-08T01:00:00Z"}]"#.utf8)
        }
        return Data("[]".utf8)
    }

    /// `ai_limits_prefs?select=main_device_id` 픽스처. 기본은 **빈 배열** = 아직 안 골랐다
    /// (가입 트리거가 이 행을 만들지 않으므로 0행이 정상이다).
    ///   · `ai-prefs-chosen` → MAC-B 를 골랐다
    ///   · `ai-prefs-gone`   → 목록에 **없는** 식별자를 골랐다(그 맥의 행이 사라진 경우 — 클라가 접어야 한다)
    private static func aiLimitsPrefsData(for request: URLRequest) -> Data {
        let host = request.url?.host ?? ""
        if host.contains("ai-prefs-chosen") {
            return Data(#"[{"main_device_id":"MAC-B"}]"#.utf8)
        }
        if host.contains("ai-prefs-gone") {
            return Data(#"[{"main_device_id":"MAC-SOLD-LAST-WEEK"}]"#.utf8)
        }
        return Data("[]".utf8)
    }

    /// 랩 하나의 길이(3시간). 서버 `mission_work_seconds()` 와 같은 값이다.
    static let walletFixtureLapSeconds = 10_800
    /// **현재 랩**의 진행(15분). 0 으로 두면 "진행이 그날 총합이 아니라 현재 랩 기준인가"를 묻는 단언이
    /// 0 == 0 으로 우연히 통과해 버린다 — 그래서 총합과 절대 같아질 수 없는 값을 심는다.
    static let walletFixtureLapProgressSeconds = 900

    /// ultra_wallet_sync 픽스처. 기본은 "오늘 3시간짜리 랩을 하나 정산해 +1 을 방금 받았다" 이고,
    /// host 에 "wallet-missing" 이 들어가면 RPC 부재(PGRST202)를, "wallet-claimed" 가 들어가면
    /// **이번 호출에서는 안 받았다**(granted_now=false)를 돌려준다 — 연출 트리거가 claimed 가 아니라
    /// granted_now 인지 가르는 유일한 픽스처 쌍이다.
    /// host 에 "wallet-lapsN" 이 들어가면 오늘 랩을 N 개 정산한 상태가 된다(안 적으면 1개).
    ///
    /// ★ 2026-09-01 랩 전환 뒤 **새 서버가 실제로 보내는 모양**이다. 세 가지가 예전과 다르다:
    ///   ① `claimed` 는 언제나 false — 랩이 또 열려 있으니 "오늘 치는 받았다"로 닫을 수가 없다.
    ///   ② `progress_seconds` 는 그날 총합이 아니라 **현재 랩의 진행**이다.
    ///   ③ 그날 총합은 새 키 `worked_seconds` 로 옮겨 갔고, 받은 랩 수는 `laps_granted` 가 말한다.
    ///   옛 모양(claimed=true + progress_seconds=총합)을 픽스처에 남겨 두면, 스텁만 보는 테스트들이
    ///   실서버에서 이미 사라진 화면을 계속 초록으로 지킨다.
    private static func ultraWalletSyncData(for request: URLRequest) -> Data {
        let host = request.url?.host ?? ""
        if host.contains("wallet-missing") {
            return Data(#"{"code":"PGRST202","message":"Could not find the function public.ultra_wallet_sync(p_days_back) in the schema cache"}"#.utf8)
        }
        let grantedNow = host.contains("wallet-claimed") ? "false" : "true"
        let laps = walletFixtureLapCount(in: host)
        // 그날 총합 = 정산한 랩들 + 지금 돌고 있는 랩의 진행. 이 항등식이 깨진 픽스처는
        // 서버가 절대 못 보내는 상태라, 그걸로 초록이 된 코드는 실서버에서 무슨 짓을 할지 모른다.
        let workedSeconds = laps * walletFixtureLapSeconds + walletFixtureLapProgressSeconds
        return Data(
            """
            {"status":"ok","balance":1,"balance_cap":3,"daily_floor":1,"day":"2026-08-19",
             "floor_applied":true,
             "missions":[{"key":"work3h","kst_day":"2026-08-19","target_seconds":\(walletFixtureLapSeconds),
                          "progress_seconds":\(walletFixtureLapProgressSeconds),"claimed":false,
                          "granted_now":\(grantedNow),"capped":false,
                          "laps_settled":\(laps),"laps_granted":\(laps),"worked_seconds":\(workedSeconds)}],
             "worked_seconds_closed":\(workedSeconds),"worked_seconds_open":0,
             "streak_days":3,"streak_includes_today":true,"measured_at":1787098516}
            """.utf8
        )
    }

    /// host 의 "wallet-lapsN" 에서 N 을 읽는다(없으면 1). 호스트 이름으로 고르는 이유는 이 스텁의
    /// 다른 분기(wallet-missing / wallet-claimed)와 같다 — 테스트마다 고유 호스트를 쓰므로
    /// 병렬 실행에서 서로의 픽스처를 덮어쓸 수 없다.
    private static func walletFixtureLapCount(in host: String) -> Int {
        guard let marker = host.range(of: "wallet-laps") else { return 1 }
        let digits = host[marker.upperBound...].prefix { $0.isNumber }
        return Int(digits) ?? 1
    }

    // 스텁 팀 픽스처가 반환하는 기본 팀 id. 스토어 테스트가 currentTeamID 를 직접 세팅할 때도 사용한다.
    static let stubTeamID = "10000000-0000-0000-0000-000000000001"
    /// 주간 누적 픽스처의 고정 기준시각(2026-07-14 12:33 KST — 화요일 낮). 주 경계(월요일 00시)에 걸려
    /// 클리핑이 0이 되는 시각 의존을 없애려고, 이 값을 쓰는 테스트는 같은 값을 서비스에 now 로 주입한다.
    static let weeklyFixtureNow = Date(timeIntervalSince1970: 1_784_000_000)
    /// v0.3.37 리그 주 왕복 픽스처의 시계(2026-09-22 화 10:00 KST — 그 주 월요일은 09-21). host 에 `leagueFixedClockHostToken` 이
    /// 들어간 리그 요청은 week_start 를 벽시계가 아니라 이 시각으로 센다. 스토어도 같은 값을 `clock` 으로 주입받아, 요청한 오프셋과
    /// 서버가 답한 주가 **같은 달력**에서 만난다. 벽시계면 '서버가 답한 주 우선' 규칙이 픽스처 주를 실제 주로 되튕겨 왕복 테스트가
    /// 쓰인 주에만 초록이었다(2026-09-30 실측: 09-28 월요일부터 빨강).
    static let leagueWeekFixtureNow = Date(timeIntervalSince1970: 1_790_038_800)
    static let leagueFixedClockHostToken = "league-fixed-clock"
    /// 팀 픽스처(team-hours-test 와 같은 행)지만 근무 멤버의 생존신호(last_seen_at)가 벽시계가 아니라 **weeklyFixtureNow** 인 호스트.
    /// 이 호스트를 쓰는 테스트는 스토어 시계도 같은 값으로 고정한다(refreshTeamStatusRestoresRemoteOwnSessionStart).
    ///
    /// **왜 따로 두는가**: 벽시계 픽스처는 응답을 만든 시각(URLProtocol 워커 스레드)과 스토어가 판정하는 시각(메인 액터)이 달라,
    /// 그 사이 메인 액터 대기가 자리 비움 임계(adoptedReclaimStaleSeconds = 7분)를 넘으면 "원격 세션 복원" 대신 자동 마감으로
    /// 갈라진다. B3(CheckCore 분리)로 테스트 순서가 바뀐 뒤 전체 스위트가 650초를 넘긴 회차마다 그 테스트의 startedAt·isWorking
    /// 단언이 빨갰다(검증 실측 3/4, 시계를 8분 앞당긴 프로브로 결정적 재현). team-hours-test 자체를 고정 시각으로 바꾸지 않는 것은
    /// 그 호스트를 벽시계 스토어로 쓰는 다른 테스트(멤버십 확정·목표 스로틀·재오픈)가 매번 자동 마감 갈래로 넘어가기 때문이다.
    static let ownSessionFixedClockHost = "team-hours-fixed-clock-test"

    // 옛 표(token_usage_monthly) 현재 값 조회 픽스처(덮어쓰기 전 게이트가 읽는 그 요청).
    // host 에 "legacy-bigger" 가 들어가면 **아직 v0.2.10 인 다른 맥**이 올려 둔 큰 누적치 한 줄을,
    // 그 외에는 빈 목록(그 달 행 없음 → 덮어쓰기 허용)을 돌려준다.
    private static func legacyTokenUsageData(for request: URLRequest) -> Data {
        guard request.url?.host?.contains("legacy-bigger") == true else {
            return Data("[]".utf8)
        }
        return Data(#"[{"total": 200000000}]"#.utf8)
    }

    // 코드 미리보기 픽스처. host 에 "miss" 가 들어가면 불일치(0행)로, 그 외에는 stubTeamID 팀을 돌려준다.
    private static func lookupTeamByCodeData(for request: URLRequest) -> Data {
        if request.url?.host?.contains("miss") == true {
            return Data("[]".utf8)
        }
        return Data(
            """
            [
              {"team_id": "10000000-0000-0000-0000-000000000001", "name": "아잉팀", "weekly_goal_hours": 40, "member_count": 3}
            ]
            """.utf8
        )
    }

    // 코드 합류 픽스처. host 에 "miss" 가 들어가면 불일치(0행)로, 그 외에는 합류 성공 팀 정보를 돌려준다.
    private static func joinTeamData(for request: URLRequest) -> Data {
        if request.url?.host?.contains("miss") == true {
            return Data("[]".utf8)
        }
        return Data(
            """
            [
              {"team_id": "10000000-0000-0000-0000-000000000001", "name": "아잉팀", "weekly_goal_hours": 40}
            ]
            """.utf8
        )
    }

    // 팀 만들기 픽스처. 새로 만든 팀의 참여코드(8자)를 함께 돌려준다.
    private static func createTeamData() -> Data {
        Data(
            """
            [
              {"team_id": "10000000-0000-0000-0000-000000000001", "name": "새로운 팀", "invite_code": "X7K2M9Q4", "weekly_goal_hours": 50}
            ]
            """.utf8
        )
    }

    // owner 참여코드 픽스처. host 에 "member" 가 들어가면 owner 아님(0행)으로 둔다.
    private static func myInviteCodeData(for request: URLRequest) -> Data {
        if request.url?.host?.contains("member") == true {
            return Data("[]".utf8)
        }
        return Data(#"[{"invite_code": "AINGTEAM"}]"#.utf8)
    }

    // 팀 리그 픽스처: 3팀. member_count 로 "평균 역전"을 심는다 — 총합 1위(오목교 90000)가 1인당 평균으로는
    // 2위가 되도록(오목교 90000/3=30000 < 코드 크래프터 36000/1=36000) 인원을 준다. 정렬은 총합이 아니라
    // 평균 내림차순이라, 정렬 후 평균 [36000(코드), 30000(오목교), 24000(내 팀 72000/3)] 순이어야 한다.
    // 서버 정렬(총합 desc)을 신뢰하지 않고 클라가 평균으로 다시 정렬하는지 보이려 원본은 평균순이 아니다.
    /// 팀 리그 픽스처(v0.3.37 부터 **주 오프셋을 읽는다**).
    ///
    /// · 본문에 `p_week_offset` 이 없거나 0 이면 예전 그대로의 이번 주 3팀(기존 테스트 전부가 이 갈래다).
    ///   week_start/participant_count 는 **싣지 않는다** — 옛 서버 응답 모양이 기본값이어야 Optional 폴백이 실제로 돌아 본다.
    /// · 양수 오프셋이면 그 주의 표를 낸다: **내 팀(stubTeamID)이 빠지고**(그때 없던 팀) 두 팀만 남으며,
    ///   week_start 와 participant_count 가 실린다(새 서버 모양).
    /// · host 에 "league-new-server" 가 들어가면 이번 주에도 새 칸 둘을 싣는다.
    private static func teamLeaderboardData(for request: URLRequest, body: String) -> Data {
        let host = request.url?.host ?? ""
        let offset = weekOffsetFixture(in: body)
        // 고정 시각 호스트만 벽시계 대신 leagueWeekFixtureNow 로 주를 센다(위 team-hours-test 의 weeklyFixtureNow 와 같은 관용구).
        let now = host.contains(leagueFixedClockHostToken) ? leagueWeekFixtureNow : Date()
        // host 에 "league-week-slips" 가 들어가면 **물은 주와 다른 주**로 답한다 — 조회가 날아가 있는 사이 월요일
        // 0시를 넘겨 서버가 센 '이번 주'가 클라가 센 주와 어긋난 모양이다. 클라는 서버가 답한 주를 따라야 하고,
        // 그때 진행중 표시가 남지 않아야 한다(주 키를 바꾸면 defer 의 가드가 더는 맞지 않는다).
        if host.contains("league-week-slips") {
            let answered = TeamLeagueWeekNavigator.key(offset: offset + 1, now: now)
            return Data(
                """
                [
                  {"team_id": "30000000-0000-0000-0000-000000000003", "team_name": "코드 크래프터", "weekly_goal_hours": 50, "total_seconds": 12345, "working_count": 0, "member_count": 2, "week_start": "\(answered)", "participant_count": 1}
                ]
                """.utf8
            )
        }
        guard offset > 0 else {
            guard host.contains("league-new-server") else {
                return Data(
                    """
                    [
                      {"team_id": "30000000-0000-0000-0000-000000000003", "team_name": "코드 크래프터", "weekly_goal_hours": 50, "total_seconds": 36000, "working_count": 0, "member_count": 1},
                      {"team_id": "20000000-0000-0000-0000-000000000002", "team_name": "오목교 브라더스", "weekly_goal_hours": 60, "total_seconds": 90000, "working_count": 1, "member_count": 3},
                      {"team_id": "10000000-0000-0000-0000-000000000001", "team_name": "아잉팀", "weekly_goal_hours": 40, "total_seconds": 72000, "working_count": 3, "member_count": 3}
                    ]
                    """.utf8
                )
            }
            let thisWeek = TeamLeagueWeekNavigator.currentKey(now)
            return Data(
                """
                [
                  {"team_id": "30000000-0000-0000-0000-000000000003", "team_name": "코드 크래프터", "weekly_goal_hours": 50, "total_seconds": 36000, "working_count": 0, "member_count": 1, "week_start": "\(thisWeek)", "participant_count": 1},
                  {"team_id": "20000000-0000-0000-0000-000000000002", "team_name": "오목교 브라더스", "weekly_goal_hours": 60, "total_seconds": 90000, "working_count": 1, "member_count": 3, "week_start": "\(thisWeek)", "participant_count": 2},
                  {"team_id": "10000000-0000-0000-0000-000000000001", "team_name": "아잉팀", "weekly_goal_hours": 40, "total_seconds": 72000, "working_count": 3, "member_count": 3, "week_start": "\(thisWeek)", "participant_count": 3}
                ]
                """.utf8
            )
        }
        let weekStart = TeamLeagueWeekNavigator.key(offset: offset, now: now)
        // 과거 주: working_count 는 서버가 0 으로 내린다(계약). 총합도 주마다 달라야 '주를 바꿨다'가 실제로 보인다.
        let total = 36000 + offset * 1000
        return Data(
            """
            [
              {"team_id": "30000000-0000-0000-0000-000000000003", "team_name": "코드 크래프터", "weekly_goal_hours": 50, "total_seconds": \(total), "working_count": 0, "member_count": 2, "week_start": "\(weekStart)", "participant_count": 1},
              {"team_id": "20000000-0000-0000-0000-000000000002", "team_name": "오목교 브라더스", "weekly_goal_hours": 60, "total_seconds": 90000, "working_count": 0, "member_count": 4, "week_start": "\(weekStart)", "participant_count": 3}
            ]
            """.utf8
        )
    }

    /// host 에 "league-old-server" 가 들어가고 `p_week_offset` 을 실은 리그 요청인가 — 그 조합만 PGRST202 다.
    static func isLegacyLeagueMiss(_ request: URLRequest, body: String) -> Bool {
        request.url?.host?.contains("league-old-server") == true
            && request.url?.path == "/rest/v1/rpc/team_weekly_leaderboard"
            && body.contains("p_week_offset")
    }

    /// 요청 본문에서 `p_week_offset` 값을 읽는다(없으면 0 = 무인자 옛 모양).
    private static func weekOffsetFixture(in body: String) -> Int {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any],
              let value = object["p_week_offset"] as? Int
        else { return 0 }
        return value
    }

    private static func membershipsData(for request: URLRequest) -> Data {
        // 무소속 로그인 검증 전용 호스트는 빈 배열(소속 없음)을 돌려준다.
        if request.url?.host == "no-team-test" {
            return Data("[]".utf8)
        }
        // 목표시간 폴백 검증 전용 호스트: weekly_goal_hours 필드를 아예 내려주지 않는다(누락 → 60h 폴백).
        if request.url?.host == "membership-no-goal-test" {
            return Data(
                """
                [
                  {"team_id": "10000000-0000-0000-0000-000000000001", "teams": {"name": "아잉팀"}}
                ]
                """.utf8
            )
        }
        // owner 검증 전용 호스트: role=owner 를 함께 내려준다(confirmMembership 이 참여코드를 로드하도록).
        if request.url?.host?.contains("owner") == true {
            return Data(
                """
                [
                  {"team_id": "10000000-0000-0000-0000-000000000001", "role": "owner", "teams": {"name": "아잉팀", "weekly_goal_hours": 40}}
                ]
                """.utf8
            )
        }
        // 기본 픽스처는 팀 목표시간 40시간과 member 역할을 함께 내려준다(멤버십 조회 한 번으로 목표까지 확정).
        return Data(
            """
            [
              {"team_id": "10000000-0000-0000-0000-000000000001", "role": "member", "teams": {"name": "아잉팀", "weekly_goal_hours": 40}}
            ]
            """.utf8
        )
    }

    private static func workStatusesData(for request: URLRequest) -> Data {
        let host = request.url?.host

        if host == "today-hours-test" {
            return Data(
                """
                [
                  {
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "status": "off_work",
                    "updated_at": "2026-07-10T04:00:00Z",
                    "last_seen_at": null,
                    "active_session_id": null,
                    "profiles": { "display_name": "영식", "email": "member@example.com" }
                  }
                ]
                """.utf8
            )
        }

        // 경계 클리핑 검증 전용 호스트: 누적 계산은 완료 세션(work_sessions)에서 나오므로 상태는 off_work.
        if host == "week-boundary-clip" || host == "day-boundary-clip" {
            return Data(
                """
                [
                  {
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "status": "off_work",
                    "updated_at": "2026-07-08T12:00:00Z",
                    "last_seen_at": null,
                    "active_session_id": null,
                    "profiles": { "display_name": "영식", "email": "member@example.com" }
                  }
                ]
                """.utf8
            )
        }

        // last_seen_at 파싱 검증 전용 호스트.
        if host == "presence-fetch-test" {
            return Data(
                """
                [
                  {
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "status": "working",
                    "updated_at": "2026-07-01T04:00:00Z",
                    "last_seen_at": "2026-07-01T05:00:00Z",
                    "active_session_id": "60000000-0000-0000-0000-000000000001",
                    "profiles": { "display_name": "영식", "email": "member@example.com" }
                  }
                ]
                """.utf8
            )
        }

        // 자리 비움 자동 마감 중 '오늘 시작한' 세션 전용 호스트군(자정 클리핑 계약).
        // 시각은 **고정된 절대 시각**(staleTodayFixture)에서 파생한다 — 벽시계에서 파생하면 이 픽스처가
        // 만들어지는 시각(URLProtocol 워커 스레드)과 스토어가 판정하는 시각이 달라 그 차이가 그대로 오차가
        // 되고, KST 00시대에는 2시간 전 시작이 자정으로 잘려 기대값이 통째로 붕괴한다(매일 밤 빨간 테스트).
        if let fixture = staleTodayFixture(forHost: host) {
            return Data(
                """
                [
                  {
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "status": "working",
                    "updated_at": "\(iso(fixture.sessionStart))",
                    "last_seen_at": "\(iso(fixture.lastSeenAt))",
                    "active_session_id": "50000000-0000-0000-0000-000000000002",
                    "profiles": { "display_name": "영식", "email": "member@example.com" }
                  }
                ]
                """.utf8
            )
        }

        // R1 전용 호스트군: '맥 A 가 살아 있는데 맥 B 를 켠' 상황을 신호 공백 길이만 바꿔 재현한다.
        // 전부 2시간 전 시작한 열린 세션 하나를 들고 있고, 다른 것은 마지막 신호 시각뿐이다.
        if let fixture = ownerSignalFixture(forHost: host) {
            return Data(
                """
                [
                  {
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "status": "working",
                    "updated_at": "\(iso(fixture.sessionStart))",
                    "last_seen_at": "\(iso(fixture.lastSeenAt))",
                    "active_session_id": "51000000-0000-0000-0000-000000000001",
                    "profiles": { "display_name": "영식", "email": "member@example.com" }
                  }
                ]
                """.utf8
            )
        }

        // 자리 비움 자동 마감 검증 전용 호스트군: 마지막 신호가 아주 오래되어(>90초) stale 로 판정된다.
        // 이름 포함으로 매칭해, 레이스 테스트가 지연 접두어를 붙인 자기만의 호스트(delayed-abandoned-session-…)를
        // 쓸 수 있게 한다 — 호스트를 공유하면 요청 기록 버퍼가 섞여 in-flight 시점을 잡을 수 없다.
        if host?.contains("abandoned-session") == true {
            return Data(
                """
                [
                  {
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "status": "working",
                    "updated_at": "2026-01-01T00:00:00Z",
                    "last_seen_at": "2026-01-01T00:01:00Z",
                    "active_session_id": "50000000-0000-0000-0000-000000000001",
                    "profiles": { "display_name": "영식", "email": "member@example.com" }
                  }
                ]
                """.utf8
            )
        }

        if Self.hasTeamFixture(for: request) == false {
            return Data("[]".utf8)
        }

        // 팀 픽스처의 근무중 멤버는 생존신호(last_seen_at)를 현재 시각으로 둬 stale/자동 마감으로 오판되지 않게 한다.
        // 고정 시각 호스트(ownSessionFixedClockHost)만 벽시계 대신 weeklyFixtureNow 를 싣는다 — 스토어 시계도 그 값이다.
        let lastSeenAt = host == Self.ownSessionFixedClockHost ? iso(weeklyFixtureNow) : isoNow()
        return Data(
            """
            [
              {
                "user_id": "00000000-0000-0000-0000-000000000002",
                "status": "working",
                "updated_at": "2026-07-01T01:00:00Z",
                "last_seen_at": "\(lastSeenAt)",
                "active_session_id": "30000000-0000-0000-0000-000000000001",
                "profiles": { "display_name": "영식", "email": "member@example.com" }
              }
            ]
            """.utf8
        )
    }

    // R1 픽스처의 신호 공백(초). 자리 비움 자동 마감의 계약 임계(WorkTimerStore.adoptedReclaimStaleSeconds
    // = sleepGraceSeconds + 4주기 = 7분)를 **사이에 두고** 양쪽에 하나씩 둔다.
    // 상수를 여기서 직접 참조하지 않는 이유는 그 값이 @MainActor 격리라 URLProtocol 워커 스레드에서
    // 읽을 수 없기 때문이다 — 대신 이 세 값이 실제로 임계를 감싸는지는
    // autoCloseFixturesStraddleTheContractThreshold 가 @MainActor 에서 단언한다(파생 관계는 거기서 고정된다).
    /// 맥 A 의 3분 낮잠. 이 앱의 잠자기 유예(5분) **안**이라 A 는 그대로 근무 중이다 — 마감 대상이 아니다.
    static let ownerNapSignalGap: TimeInterval = 180
    /// 임계 -60초. 계약 안이라 마감 금지.
    static let signalGapInsideContract: TimeInterval = 360
    /// 임계 +60초. 계약 밖이라 마감 + 되돌리기 제공.
    static let signalGapOutsideContract: TimeInterval = 480
    /// stale-today-session 호스트군의 신호 공백(초). 계약 임계 **밖**이어야 자동 마감이 성립한다.
    static let staleTodaySessionSignalGap: TimeInterval = 480

    // MARK: - abandoned-session 호스트군의 **박힌 시각**
    //
    // 이 호스트군만 상대 시각이 아니라 리터럴 날짜(2026-01-01)를 쓴다. 자동 재개(30분 창)의 앵커는
    // 마감된 세션의 ended_at(= 이 픽스처의 last_seen_at)이므로, 재개까지 검사하는 테스트는 시계를
    // 이 근처로 고정해야 한다(안 하면 8개월 전에 끝난 세션이 되어 창 밖으로 나간다 — 그리고 그게
    // 정답이다). 값이 세 곳에 흩어지지 않게 여기서 한 번만 정의한다.
    static let abandonedFixtureSessionStart = Date(timeIntervalSince1970: 1_767_225_600)   // 2026-01-01T00:00:00Z
    static let abandonedFixtureLastSeen = Date(timeIntervalSince1970: 1_767_225_660)       // 2026-01-01T00:01:00Z
    /// 이 픽스처에서 자동 마감이 성립하고(신호 공백 9분 > 계약 임계 7분) **재개 창(30분) 안**인 '지금'.
    /// 두 부등식이 실제로 성립하는지는 abandonedFixtureNowStraddlesBothContracts 가 못 박는다.
    static let abandonedFixtureNow = Date(timeIntervalSince1970: 1_767_226_200)            // 2026-01-01T00:10:00Z

    // MARK: - 자정 클리핑 계약 호스트군(고정 시각)

    /// 자동 마감의 '오늘 몫'(= seen − max(sessionStart, KST 자정))을 검증하는 호스트의 픽스처.
    ///
    /// **왜 벽시계가 아니라 고정 절대 시각인가**(이 구조체의 전부다): 이 계약은 KST 자정 클리핑을 지나므로
    /// 결과가 "지금이 자정에서 얼마나 떨어졌는가"에 좌우된다. 벽시계로 픽스처를 만들면
    ///   (1) KST 00:00~02:00 에는 '2시간 전 시작'이 자정으로 잘려 기대값이 붕괴하고,
    ///   (2) 픽스처 생성(워커 스레드)과 스토어 판정(메인 액터, 전체 스위트에서 수십 초 밀릴 수 있다) 사이의
    ///       지연이 클리핑이 걸린 순간 그대로 오차가 되며,
    ///   (3) 자정 직전에 시작한 실행은 픽스처와 단언이 **서로 다른 날**의 자정을 쓰게 된다.
    /// 절대 시각으로 못 박고 스토어의 주입 시계(store.clock)를 같은 값으로 맞추면 이 축이 통째로 사라진다.
    struct StaleTodayFixture {
        /// 이 시나리오의 '지금'. 테스트는 반드시 `store.clock = { fixture.now }` 로 같은 값을 주입한다.
        let now: Date
        /// 서버가 들고 있는 열린 세션의 시작 시각.
        let sessionStart: Date
        /// 마지막 생존신호. now 와의 공백이 계약 임계(7분) 밖이라 자동 마감이 성립한다.
        let lastSeenAt: Date
        /// 이 시나리오가 서 있는 KST 하루의 시작(자정). 클리핑 기대값 계산의 기준이다.
        var koreanDayStart: Date { TeamWeeklyGoal.koreanDayStart(for: now) }
    }

    /// 정오 고정: 자정에서 12시간 떨어져 있어 클리핑이 개입하지 않는다(원래 계약의 기준 배치).
    static let staleTodayNoonHost = "stale-today-session-test"
    /// KST 00:05 고정: 마감된 세션의 구간이 **전부 어제**라 '오늘 몫'이 0 이어야 한다(클리핑 그 자체).
    static let staleTodayMidnightHost = "stale-today-session-midnight-test"
    /// KST 00:45 고정: 클리핑이 실제로 자르면서도 '오늘 몫'이 유의미한 크기다 —
    /// 정오 배치와 **같은 형태의 단언**이 자정 창 안에서도 그대로 성립함을 보이는 배치.
    static let staleTodayAfterMidnightHost = "stale-today-session-after-midnight-test"

    /// 하루 스윕용 호스트 접두어. 뒤에 'KST 자정으로부터 몇 분'을 붙인다(예: stale-today-at-13 → 00:13).
    /// 이 스윕이 있어야 "특정 시각에만 무너지는" 회귀가 **매 실행마다** 잡힌다 — 벽시계로 돌던 시절엔
    /// 그 시각에 우연히 돌려야만 드러났고, 실제로 매일 밤 00시대에만 빨갛게 떴다.
    static let staleTodaySweepHostPrefix = "stale-today-at-"
    static func staleTodaySweepHost(minutesAfterMidnight: Int) -> String {
        "\(staleTodaySweepHostPrefix)\(minutesAfterMidnight)"
    }

    static func staleTodayFixture(forHost host: String?) -> StaleTodayFixture? {
        func make(minutesAfterMidnight: Int, sessionStartOffset: TimeInterval) -> StaleTodayFixture {
            let now = kst(hour: 0, minute: 0).addingTimeInterval(Double(minutesAfterMidnight) * 60)
            return StaleTodayFixture(
                now: now,
                sessionStart: now.addingTimeInterval(-sessionStartOffset),
                lastSeenAt: now.addingTimeInterval(-staleTodaySessionSignalGap)
            )
        }
        switch host {
        case staleTodayNoonHost:
            return make(minutesAfterMidnight: 12 * 60, sessionStartOffset: 7_200)
        case staleTodayMidnightHost:
            // 8분 전 신호가 어제 23:57 이라 '오늘 몫'은 0 이다(자정 직후엔 그것이 정답이다).
            return make(minutesAfterMidnight: 5, sessionStartOffset: 7_200)
        case staleTodayAfterMidnightHost:
            // 00:05 시작 → 00:37 신호 두절 → 00:45 관측. 세션 시작이 자정 **뒤**라 클리핑이 자르지 않지만
            // 2시간 전 시작이었다면 잘렸을 창이다(= 옛 픽스처가 매일 밤 무너지던 바로 그 시간대).
            return make(minutesAfterMidnight: 45, sessionStartOffset: 2_400)
        default:
            guard let host, host.hasPrefix(staleTodaySweepHostPrefix),
                  let minutes = Int(host.dropFirst(staleTodaySweepHostPrefix.count))
            else {
                return nil
            }
            return make(minutesAfterMidnight: minutes, sessionStartOffset: 7_200)
        }
    }

    /// 고정 기준일(2026-01-15) KST 의 시각. 벽시계를 전혀 읽지 않으므로 실행 시각·날짜 경계와 무관하다.
    private static func kst(hour: Int, minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TeamWeeklyGoal.koreanTimeZone
        var components = DateComponents()
        components.year = 2026
        components.month = 1
        components.day = 15
        components.hour = hour
        components.minute = minute
        return calendar.date(from: components)!
    }

    private static func ownerSignalGap(for host: String?) -> TimeInterval? {
        switch host {
        case ownerNapHost: return ownerNapSignalGap
        case autoCloseUnderThresholdHost: return signalGapInsideContract
        case autoCloseOverThresholdHost: return signalGapOutsideContract
        default: return nil
        }
    }

    static let ownerNapHost = "owner-nap-test"
    static let autoCloseUnderThresholdHost = "autoclose-under-threshold-test"
    static let autoCloseOverThresholdHost = "autoclose-over-threshold-test"

    /// R1 호스트군('맥 A 가 살아 있는데 맥 B 를 켠' 상황)의 고정 시각 픽스처.
    ///
    /// **왜 여기도 벽시계를 못 쓰는가**: 이 호스트군은 신호 공백을 계약 임계(7분) **바로 옆 ±60초**에 둔다.
    /// 그런데 픽스처는 URLProtocol 워커 스레드가 만들고 판정은 메인 액터가 하는데, 전체 스위트에서는 메인
    /// 액터가 60초 넘게 점유되는 일이 실제로 일어난다(같은 실행에서 여러 테스트가 "62.8초 후 통과"로 찍힌다).
    /// 그 지연이 그대로 공백에 더해지므로 '계약 안(-60초)'이 '계약 밖'으로 넘어가, 살아 있는 맥의 낮잠을
    /// 마감하지 말라는 R1 단언이 **무작위로** 빨개졌다(실측: `lastAutoClosedSessionID == nil` 실패).
    /// 시각을 고정하고 스토어의 주입 시계를 같은 값으로 맞추면 지연이 판정에 들어오지 않는다.
    static func ownerSignalFixture(forHost host: String?) -> StaleTodayFixture? {
        guard let gap = ownerSignalGap(for: host) else { return nil }
        let now = kst(hour: 12, minute: 0)
        return StaleTodayFixture(
            now: now,
            sessionStart: now.addingTimeInterval(-7_200),
            lastSeenAt: now.addingTimeInterval(-gap)
        )
    }

    // 기기별 소유 주장 표(work_status_devices) 픽스처. 기본은 **빈 목록**이다 — 이 표를 모르는 서버/구버전
    // 맥만 있는 상태와 같고, 앱은 그것을 '다른 맥 없음'이 아니라 '판정 불가'로 읽어야 한다.
    // host 에 "device-claim" 이 들어가면 다른 맥이 남긴 주장 한 줄을 돌려준다(파싱·결합 검증용).
    // host 에 "legacy-device-claim" 이 들어가면 **opened_session 키가 없는** 행을 돌려준다 —
    // 그 컬럼이 아직 없는 서버에서 행 전체가 디코드 실패로 사라지지 않는지(= 반납 규칙이 조용히 죽지 않는지) 검증용.
    private static func workStatusDevicesData(for request: URLRequest) -> Data {
        let host = request.url?.host
        if host?.contains("legacy-device-claim") == true {
            return Data(
                """
                [
                  {
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "device_id": "AAAA-OTHER-MAC",
                    "session_id": "30000000-0000-0000-0000-000000000001",
                    "last_seen_at": "\(isoNow())"
                  }
                ]
                """.utf8
            )
        }
        guard host?.contains("device-claim") == true else {
            return Data("[]".utf8)
        }
        return Data(
            """
            [
              {
                "user_id": "00000000-0000-0000-0000-000000000002",
                "device_id": "AAAA-OTHER-MAC",
                "session_id": "30000000-0000-0000-0000-000000000001",
                "last_seen_at": "\(isoNow())",
                "opened_session": true
              }
            ]
            """.utf8
        )
    }

    private static func isoNow() -> String {
        ISO8601DateFormatter().string(from: Date())
    }

    /// 절대 시각 픽스처용 ISO8601 문자열(벽시계를 읽지 않는다).
    ///
    /// 여기 있던 `iso(offset:)`(= Date() + offset)은 전부 제거했다. 임계 근처의 상대 시각 픽스처는
    /// **픽스처를 만든 시각(워커 스레드)과 스토어가 판정한 시각(메인 액터)의 지연**을 그대로 오차로 흘려보내,
    /// 전체 스위트에서 메인 액터가 60초 넘게 점유될 때 계약 안/밖이 뒤집혔다. 새 픽스처가 필요하면
    /// staleTodayFixture / ownerSignalFixture 처럼 **고정 시각**을 쓰고 스토어에도 같은 값을 주입해라.
    private static func iso(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    /// 일별 토큰 표 픽스처. 호스트에 "token-daily-two-devices" 가 들어가면 기기 2대의 같은 날 행(계정값은 둘 다 1,000 —
    /// max 로 읽어야 한다)과 하루 더를 주고, 그 외에는 빈 배열이다. 날짜는 요청의 `day=gte.<since>` 를 기준으로 상대 계산한다
    /// (실제 시계로 도는 테스트가 언제 돌아도 창 안에 들어오게).
    private static func tokenDailyData(for request: URLRequest) -> Data {
        guard let host = request.url?.host, host.contains("token-daily-two-devices") else {
            return Data("[]".utf8)
        }
        // since = 잔디 창 시작(월요일). 그 다음 날(화요일)과 그 다음 주 수요일을 쓴다 — 어느 주에 돌려도 과거·창 안이다.
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let since = items.first { $0.name == "day" }?.value?.replacingOccurrences(of: "gte.", with: "") ?? "2026-01-05"
        func shifted(_ days: Int) -> String {
            let parts = since.split(separator: "-").compactMap { Int($0) }
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: "Asia/Seoul")!
            var c = DateComponents(); c.year = parts[0]; c.month = parts[1]; c.day = parts[2]
            let date = cal.date(byAdding: .day, value: days, to: cal.date(from: c)!)!
            let out = cal.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04d-%02d-%02d", out.year!, out.month!, out.day!)
        }
        return Data(
            """
            [
              {"day":"\(shifted(9))","device_id":"MAC-B","claude_total":0,"codex_total":300,"codex_account":null},
              {"day":"\(shifted(1))","device_id":"MAC-A","claude_total":1000,"codex_total":200,"codex_account":1000},
              {"day":"\(shifted(1))","device_id":"MAC-B","claude_total":500,"codex_total":100,"codex_account":1000}
            ]
            """.utf8
        )
    }

    private static func workSessionsData(for request: URLRequest) -> Data {
        let host = request.url?.host
        let openQuery = request.url?.query?.contains("ended_at=is.null") == true

        // 0.4.9: 그 행 하나를 id + 나로 읽는 조회(fetchMySessionCloseFacts) — abandoned-session · stale-today 호스트군은 7분 정리가
        // 보낸 닫기 PATCH 의 값을 돌려준다(위 rememberCloseFactsPatch). 아래 상태 없는 분기들보다 앞이다(그 분기들은 이 조회에 0행이었다).
        if let host, let data = closeFactsSelect(host: host, request: request) {
            return data
        }

        if host == "today-hours-test" {
            if openQuery {
                return Data("[]".utf8)
            }
            return Data(
                """
                [
                  {
                    "id": "40000000-0000-0000-0000-000000000001",
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "started_at": "2026-07-10T04:00:00Z",
                    "ended_at": "2026-07-10T05:00:00Z",
                    "duration_seconds": 3600
                  },
                  {
                    "id": "40000000-0000-0000-0000-000000000002",
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "started_at": "2026-07-08T04:00:00Z",
                    "ended_at": "2026-07-08T04:30:00Z",
                    "duration_seconds": 1800
                  }
                ]
                """.utf8
            )
        }

        // 주 경계 걸침: 일요일 23시(KST)~월요일 1시(KST) 세션. 저장 duration 은 2시간이나 주 기여는 1시간이어야 한다.
        if host == "week-boundary-clip" {
            if openQuery { return Data("[]".utf8) }
            return Data(
                """
                [
                  {
                    "id": "70000000-0000-0000-0000-000000000001",
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "started_at": "2026-07-05T14:00:00Z",
                    "ended_at": "2026-07-05T16:00:00Z",
                    "duration_seconds": 7200
                  }
                ]
                """.utf8
            )
        }

        // 하루 경계 걸침: 어제 23시(KST)~오늘 1시(KST) 세션. 저장 duration 은 2시간이나 오늘 기여는 1시간이어야 한다.
        if host == "day-boundary-clip" {
            if openQuery { return Data("[]".utf8) }
            return Data(
                """
                [
                  {
                    "id": "70000000-0000-0000-0000-000000000002",
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "started_at": "2026-07-07T14:00:00Z",
                    "ended_at": "2026-07-07T16:00:00Z",
                    "duration_seconds": 7200
                  }
                ]
                """.utf8
            )
        }

        // 로그인 직후 회고 배너 경로 검증용: '지난주'(KST) 월요일 10~12시 완료 세션 하나.
        // 이 한 건이면 WeeklyRetro.build 가 non-nil 회고를 만들어 배너 판정이 성립한다.
        if host == "signin-retro-banner-test" {
            if openQuery { return Data("[]".utf8) }
            let lastWeekStart = TeamWeeklyGoal.koreanWeekStart(for: Date()).addingTimeInterval(-7 * 86_400)
            let formatter = ISO8601DateFormatter()
            let started = formatter.string(from: lastWeekStart.addingTimeInterval(10 * 3_600))
            let ended = formatter.string(from: lastWeekStart.addingTimeInterval(12 * 3_600))
            return Data(
                """
                [
                  {
                    "id": "80000000-0000-0000-0000-000000000001",
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "started_at": "\(started)",
                    "ended_at": "\(ended)",
                    "duration_seconds": 7200
                  }
                ]
                """.utf8
            )
        }

        // 자정 클리핑 계약 호스트군: 열린 세션 하나만 존재(완료 세션 없음 → 서버 today 합계 0).
        // 완료 세션이 0건이어야 '오늘 누적'이 오직 이 마감분에서만 나와, 계약이 다른 값에 묻히지 않는다.
        if let fixture = staleTodayFixture(forHost: host) {
            if openQuery {
                return Data(
                    """
                    [
                      {
                        "id": "50000000-0000-0000-0000-000000000002",
                        "user_id": "00000000-0000-0000-0000-000000000002",
                        "started_at": "\(iso(fixture.sessionStart))",
                        "ended_at": null,
                        "duration_seconds": null
                      }
                    ]
                    """.utf8
                )
            }
            return Data("[]".utf8)
        }

        // R1 호스트군: 2시간 전 시작한 열린 세션 하나(완료 세션 없음 → 서버 today 합계 0).
        if let fixture = ownerSignalFixture(forHost: host) {
            if openQuery {
                return Data(
                    """
                    [
                      {
                        "id": "51000000-0000-0000-0000-000000000001",
                        "user_id": "00000000-0000-0000-0000-000000000002",
                        "started_at": "\(iso(fixture.sessionStart))",
                        "ended_at": null,
                        "duration_seconds": null
                      }
                    ]
                    """.utf8
                )
            }
            return Data("[]".utf8)
        }

        // 자리 비움 자동 마감 검증: 아주 오래 전 시작한 열린 세션만 존재(완료 세션은 없음).
        if host?.contains("abandoned-session") == true {
            if openQuery {
                return Data(
                    """
                    [
                      {
                        "id": "50000000-0000-0000-0000-000000000001",
                        "user_id": "00000000-0000-0000-0000-000000000002",
                        "started_at": "2026-01-01T00:00:00Z",
                        "ended_at": null,
                        "duration_seconds": null
                      }
                    ]
                    """.utf8
                )
            }
            return Data("[]".utf8)
        }

        guard Self.hasTeamFixture(for: request) else {
            return Data("[]".utf8)
        }

        if openQuery {
            return Data(
                """
                [
                  {
                    "id": "30000000-0000-0000-0000-000000000001",
                    "user_id": "00000000-0000-0000-0000-000000000002",
                    "started_at": "2026-07-01T01:00:00Z",
                    "ended_at": null,
                    "duration_seconds": null
                  }
                ]
                """.utf8
            )
        }

        // 완료(주간) 세션은 기준 시각의 주 안에 들도록 상대 시각으로 둔다(클리핑 후 2시간=7200 기여).
        // 주간 누적을 실제로 단언하는 team-hours-test 는 고정 기준시각(weeklyFixtureNow — KST 화요일 낮)을 쓴다.
        // 벽시계 now 를 쓰면 KST 월요일 00~02시에 'now-3h'가 지난주로 넘어가 클리핑 0이 되어 테스트가 시각 의존이 된다.
        let formatter = ISO8601DateFormatter()
        let now = (host == "team-hours-test") ? weeklyFixtureNow : Date()
        let started = formatter.string(from: now.addingTimeInterval(-3 * 3600))
        let ended = formatter.string(from: now.addingTimeInterval(-1 * 3600))
        return Data(
            """
            [
              {
                "id": "30000000-0000-0000-0000-000000000000",
                "user_id": "00000000-0000-0000-0000-000000000002",
                "started_at": "\(started)",
                "ended_at": "\(ended)",
                "duration_seconds": 7200
              }
            ]
            """.utf8
        )
    }

    // MARK: - 0.4.9: 7분 정리가 닫은 그 행을 id 로 다시 읽기 (abandoned-session · stale-today 호스트군)
    //
    // 두 호스트군은 상태가 없다(열린 세션 GET 은 늘 그 열린 행을 돌려준다 — 예전 시험들의 전제 그대로). 그런데 0.4.9 넛지 재개는
    // 되열기 직전에 그 행을 id + 나로 읽어(`fetchMySessionCloseFacts`) **서버가 정말 무엇을 들고 있는지**(사유 · 끝 시각)를 본다.
    // 그 답은 이 맥의 7분 정리가 방금 보낸 닫기 PATCH 가 정한다 — 그래서 그 PATCH 의 값(끝 시각 · 길이 · 사유)을 기억했다가 그 GET 에
    // 그대로 돌려준다. 정리가 사유를 안 실으면 사유 없는 행(= 사람이 끝낸 행과 같은 모양)이 돌아온다 — 스텁이 사유를 지어내지 않는다.
    //  · 기억하는 것: 닫기 PATCH(`ended_at=is.null` 필터 · 본문에 ended_at)와 사유 정정 PATCH(`auto_closed_reason=eq.<값>` — 실서버처럼
    //    그 사유인 닫힌 행만, `ended_at=gt.` 이면 더 늦을 때만 당김). 되열기 PATCH 는 기억을 바꾸지 않는다(되열기 뒤 이 GET 을 하는 길이 없다).
    //  · PATCH 응답은 예전 그대로(빈 본문 — stopWork 의 0행 갈래)라 다른 시험의 요청 순서는 바뀌지 않는다.
    //  · 같은 호스트를 여러 시험이 쓰지만, 이 호스트들의 닫기 PATCH 는 고정 픽스처 시각이라 값이 같다(어느 순서로 돌아도 기억이 같다).
    private static let closeFactsLock = NSLock()
    private nonisolated(unsafe) static var closeFactsRowsByHost: [String: [String: StartConflictRow]] = [:]

    static func isCloseFactsFixtureHost(_ host: String?) -> Bool {
        guard let host, !host.contains(startConflictHostToken) else { return false }
        return host.contains("abandoned-session") || staleTodayFixture(forHost: host) != nil
    }

    /// 지금 기억한 그 행(단언용). 닫기 PATCH 가 아직 없으면 nil.
    static func closeFactsRow(forHost host: String, id: String) -> StartConflictRow? {
        closeFactsLock.lock()
        defer { closeFactsLock.unlock() }
        return closeFactsRowsByHost[host]?[id]
    }

    /// 그 호스트군 세션의 시작 시각(닫기 PATCH 본문엔 없다 — 픽스처가 정한 값).
    private static func closeFactsStartedAt(forHost host: String) -> String {
        if let fixture = staleTodayFixture(forHost: host) { return iso(fixture.sessionStart) }
        return iso(abandonedFixtureSessionStart)
    }

    /// startLoading 이 모든 요청에 부른다(그 호스트군의 work_sessions PATCH 만 본다).
    static func rememberCloseFactsPatch(request: URLRequest, body: String) {
        guard let host = request.url?.host, isCloseFactsFixtureHost(host),
              request.url?.path == "/rest/v1/work_sessions", request.httpMethod == "PATCH",
              let id = startConflictIDFilter(in: request)
        else { return }
        let fields = startConflictObject(in: body)
        let endedFilter = startConflictQueryValue("ended_at", in: request)
        closeFactsLock.lock()
        defer { closeFactsLock.unlock() }
        var rows = closeFactsRowsByHost[host] ?? [:]
        if let reasonFilter = startConflictQueryValue("auto_closed_reason", in: request), reasonFilter.hasPrefix("eq.") {
            // 사유 정정 — 그 사유로 닫힌 행만.
            guard var row = rows[id], !row.isOpen, row.autoClosedReason == String(reasonFilter.dropFirst(3)) else { return }
            if let raw = endedFilter, raw.hasPrefix("gt.") {
                guard let later = startConflictParseDate(String(raw.dropFirst(3))),
                      let ended = row.endedAt.flatMap(startConflictParseDate), ended > later
                else { return }
                if let newEnded = fields["ended_at"] as? String { row.endedAt = newEnded }
                if let duration = fields["duration_seconds"] as? Int { row.durationSeconds = duration }
            }
            if let reason = fields["auto_closed_reason"] as? String { row.autoClosedReason = reason }
            rows[id] = row
        } else if endedFilter == "is.null", let endedAt = fields["ended_at"] as? String {
            // 닫기 — 본문 그대로(사유가 없으면 nil).
            rows[id] = StartConflictRow(
                id: id,
                startedAt: rows[id]?.startedAt ?? closeFactsStartedAt(forHost: host),
                endedAt: endedAt,
                durationSeconds: fields["duration_seconds"] as? Int,
                autoClosedReason: fields["auto_closed_reason"] as? String
            )
        } else {
            return
        }
        closeFactsRowsByHost[host] = rows
    }

    /// `fetchMySessionCloseFacts`(id + 나) — 기억한 그 행, 없으면 0행.
    private static func closeFactsSelect(host: String, request: URLRequest) -> Data? {
        guard isCloseFactsFixtureHost(host), let id = startConflictIDFilter(in: request) else { return nil }
        let row = closeFactsRow(forHost: host, id: id)
        return Data(startConflictRowsJSON(row.map { [$0] } ?? []).utf8)
    }

    // MARK: - 상태 있는 스텁: "이 사용자에게 다른 열린 세션이 이미 있다" (부분 유니크 23505)
    //
    // 2026-10-09 운영 사고의 모양이다. 아이맥이 세션을 열어 둔 채 남고, 맥북의 [근무 시작] INSERT 가
    // 부분 유니크 `work_sessions_one_open_per_user`(user_id **where ended_at is null**)에 걸려
    // 409/23505 로 떨어졌다. 위의 다른 분기들과 달리 이 호스트는 **요청에 따라 답이 바뀐다** —
    // 블로커를 닫으면 그 다음 열기가 성공해야 하고, 닫힌 행 INSERT 는 처음부터 성공해야 한다.
    // 그 전이가 없으면 "막힌 상태"만 재현되어 복구 경로(= 사고의 수리 대상)를 한 글자도 못 태운다.
    //
    // ★ 상태는 **호스트별 키**다(V0330MessageReadStub 와 같은 규약). 프로세스 전역 단일 변수로 두면
    //   병렬로 도는 다른 테스트가 서로의 표를 덮어 "열린 행이 있었는가"가 무작위가 된다 —
    //   위 `patchWorkSessionsShouldFail`·`delayedHosts` 주석이 경고하는 그 레이스이고, 이쪽은 쓰기까지
    //   섞이므로 더 조용히 깨진다. 테스트는 자기만의 호스트를 쓰고 시작 전에 reset 한다.
    //
    // 왜 호스트 **조각** 매칭인가: 기존 관용구(`wallet-laps2` 처럼 조각을 겹쳐 쓰는 호스트)와 같게 두어
    // `start-conflict-<테스트이름>` 으로 테스트마다 고유 호스트를 만들 수 있게 한다.
    static let startConflictHostToken = "start-conflict"

    /// 실제 PostgREST 가 이 위반에 돌려주는 본문 **그대로**다. 문구를 줄이면 서비스의 23505 판정
    /// (`SupabaseWorkHTTP.serviceError` — 제약명·SQLSTATE·"duplicate key"를 본다)이 스텁에서만
    /// 걸리는 가짜가 된다. 이 문자열이 그 판정에 실제로 걸리는지는
    /// `startConflictBodyIsClassifiedAsSessionAlreadyOpen` 이 서비스를 불러 못 박는다.
    static let startConflictDuplicateBody =
        #"{"code":"23505","message":"duplicate key value violates unique constraint \"work_sessions_one_open_per_user\"","details":null,"hint":null}"#

    /// 이 스텁이 들고 있는 `work_sessions` 한 줄. `endedAt == nil` 이 **열린 행**이고, 부분 유니크는
    /// 그 행들만 본다(닫힌 행은 몇 줄이든 공존한다).
    struct StartConflictRow: Equatable {
        var id: String
        var startedAt: String
        var endedAt: String?
        var durationSeconds: Int?
        /// `auto_closed_reason`(0.4.9 — [근무 시작]의 30분 이어 가기가 되열기 전에 본다). 닫기 PATCH · 닫힌 행 INSERT 가 본문의 값을
        /// 적고, 되열기가 비우고, 사유 정정 PATCH(`auto_closed_reason=eq.abandoned` 필터)가 실서버처럼 abandoned 행만 고친다.
        /// 기본 nil — 사유를 모르는 기존 시험의 행은 그대로다.
        var autoClosedReason: String? = nil
        var isOpen: Bool { endedAt == nil }
    }

    /// 사고 당시의 사용자(스텁 전역에서 쓰는 그 사람).
    static let startConflictUserID = "00000000-0000-0000-0000-000000000002"
    /// 아이맥이 열어 둔 채 남긴 **블로커** 세션(= 맥북의 시작을 23505 로 떨어뜨리는 행).
    static let startConflictBlockerSessionID = "90000000-0000-0000-0000-000000000001"
    static let startConflictBlockerStartedAt = "2026-10-09T01:00:00Z"
    /// 어제 정상 마감된 행. **일부러 함께 둔다** — 닫힌 행이 있어도 열기가 막히지 않는다는 것,
    /// 그리고 닫힌 행 INSERT 가 성공한다는 것을 "행이 없어서 통과"와 가르려면 이 줄이 필요하다.
    static let startConflictClosedSessionID = "90000000-0000-0000-0000-000000000002"

    static func startConflictDefaultRows() -> [StartConflictRow] {
        [
            StartConflictRow(
                id: startConflictBlockerSessionID,
                startedAt: startConflictBlockerStartedAt,
                endedAt: nil,
                durationSeconds: nil
            ),
            StartConflictRow(
                id: startConflictClosedSessionID,
                startedAt: "2026-10-08T01:00:00Z",
                endedAt: "2026-10-08T03:00:00Z",
                durationSeconds: 7_200
            )
        ]
    }

    private static let startConflictLock = NSLock()
    private nonisolated(unsafe) static var startConflictRowsByHost: [String: [StartConflictRow]] = [:]

    /// 테스트 시작마다 이 호스트의 표를 처음 상태로 돌린다(rows 를 주면 그 모양으로).
    /// 같은 호스트를 두 테스트가 쓰더라도 여기서 갈라지므로, 앞 테스트가 닫아 둔 블로커가
    /// 뒤 테스트의 "막혀 있다" 전제를 조용히 없애지 못한다.
    static func resetStartConflictFixture(forHost host: String, rows: [StartConflictRow]? = nil) {
        startConflictLock.lock()
        defer { startConflictLock.unlock() }
        startConflictRowsByHost[host] = rows ?? startConflictDefaultRows()
    }

    /// 지금 이 호스트의 표(단언용). reset 을 안 불렀으면 기본 픽스처로 읽힌다.
    static func startConflictRows(forHost host: String) -> [StartConflictRow] {
        startConflictLock.lock()
        defer { startConflictLock.unlock() }
        return startConflictRowsByHost[host] ?? startConflictDefaultRows()
    }

    private static func withStartConflictRows<T>(
        host: String,
        _ mutate: (inout [StartConflictRow]) -> T
    ) -> T {
        startConflictLock.lock()
        defer { startConflictLock.unlock() }
        var rows = startConflictRowsByHost[host] ?? startConflictDefaultRows()
        let result = mutate(&rows)
        startConflictRowsByHost[host] = rows
        return result
    }

    /// 한 요청의 **최종 응답**(상태코드 + 본문). 상태를 바꾸는 분기는 이 한 쌍을 함께 돌려야 한다 —
    /// 상태코드와 본문을 따로 계산하면 둘이 어긋난 응답(2xx + 23505 본문)이 나올 수 있다.
    struct StubOutcome {
        let statusCode: Int
        let data: Data
    }

    static func statefulOutcome(for request: URLRequest, body: String) -> StubOutcome? {
        guard let host = request.url?.host, host.contains(startConflictHostToken),
              request.url?.path == "/rest/v1/work_sessions"
        else { return nil }
        switch request.httpMethod {
        case "POST":
            return startConflictInsert(host: host, body: body)
        case "PATCH":
            return startConflictPatch(host: host, request: request, body: body)
        case "GET":
            return StubOutcome(statusCode: 200, data: startConflictSelect(host: host, request: request))
        default:
            return nil
        }
    }

    /// INSERT. 세 갈래가 **전부** 필요하다:
    ///  · 같은 id 재삽입 → 조용히 무시(2xx). 실서버도 `on_conflict=id` + `resolution=ignore-duplicates`
    ///    라 중재 인덱스가 id 라 그 충돌은 DO NOTHING 이다(큐 재재생의 멱등성이 이 갈래다).
    ///  · 새 **열린** 행 + 이미 열린 행이 있다 → 409 + 23505. 중재 인덱스(id)와 **다른** 제약이라
    ///    ON CONFLICT 가 삼켜 주지 않는다 — 사고가 난 자리가 정확히 여기다.
    ///  · 새 **닫힌** 행 → 성공. 부분 유니크는 `where ended_at is null` 이라 닫힌 행을 보지 않는다.
    ///    이 갈래를 막으면 stopWork 의 폴백 INSERT 가 영영 실패해, 재현이 "아무것도 못 쓴다"로 번진다.
    private static func startConflictInsert(host: String, body: String) -> StubOutcome {
        let incoming = startConflictInsertRows(in: body)
        return withStartConflictRows(host: host) { rows in
            let fresh = incoming.filter { candidate in !rows.contains { $0.id == candidate.id } }
            if fresh.contains(where: { $0.isOpen }), rows.contains(where: { $0.isOpen }) {
                // 한 문장이 실패하면 그 INSERT 는 통째로 롤백된다 — 먼저 적재하고 나중에 거절하면
                // 실패한 요청이 표를 바꿔 놓은, 서버가 절대 못 만드는 상태가 된다.
                return StubOutcome(statusCode: 409, data: Data(startConflictDuplicateBody.utf8))
            }
            rows.append(contentsOf: fresh)
            return StubOutcome(statusCode: 201, data: Data())
        }
    }

    /// PATCH. 본문에 `ended_at` 이 있으면 **열린 행만** 닫는다(쿼리에 `id=eq.…` 가 있으면 그 행만).
    /// 응답은 `Prefer: return=representation` 의 모양 — 닫은 행들의 배열이다(0행이면 `[]`).
    private static func startConflictPatch(host: String, request: URLRequest, body: String) -> StubOutcome {
        let fields = startConflictObject(in: body)
        // 사유 정정(stopWork 0행 갈래의 correctAutoClose — 잠자기가 서버 abandoned 마감을 고친다): 쿼리에 `auto_closed_reason=eq.<값>`.
        // 실서버처럼 **닫힌** 행 중 그 사유인 것만 고친다. `ended_at=gt.<시각>` 이 붙은 첫 PATCH 는 서버 끝 시각이 그보다 늦을 때만
        // 끝 시각을 당기고, `ended_at=not.is.null` 인 둘째 PATCH 는 사유만 고친다.
        if let reasonFilter = startConflictQueryValue("auto_closed_reason", in: request), reasonFilter.hasPrefix("eq.") {
            let wanted = String(reasonFilter.dropFirst(3))
            let idFilter = startConflictIDFilter(in: request)
            let endedFilter = startConflictQueryValue("ended_at", in: request)
            let laterThan: Date? = endedFilter.flatMap { raw in
                raw.hasPrefix("gt.") ? startConflictParseDate(String(raw.dropFirst(3))) : nil
            }
            return withStartConflictRows(host: host) { rows -> StubOutcome in
                var touched: [StartConflictRow] = []
                for index in rows.indices where !rows[index].isOpen && rows[index].autoClosedReason == wanted {
                    if let idFilter, rows[index].id != idFilter { continue }
                    if let laterThan {
                        guard let ended = rows[index].endedAt.flatMap(startConflictParseDate), ended > laterThan else { continue }
                        if let newEnded = fields["ended_at"] as? String { rows[index].endedAt = newEnded }
                        if let duration = fields["duration_seconds"] as? Int { rows[index].durationSeconds = duration }
                    }
                    if let reason = fields["auto_closed_reason"] as? String { rows[index].autoClosedReason = reason }
                    touched.append(rows[index])
                }
                return StubOutcome(statusCode: 200, data: Data(startConflictRowsJSON(touched).utf8))
            }
        }
        // 다시 열기(0.3.89 — 5분 이어 가기 · 30분 자동 재개의 `reopenSession`): 본문에 `"ended_at": null` 이 **있다**.
        // 실서버처럼 id 필터의 그 행만 되연다 — 이미 다른 열린 행이 있으면 부분 유니크 23505(409), 그 행이 없으면 0행(`[]`).
        if fields["ended_at"] is NSNull {
            let idFilter = startConflictIDFilter(in: request)
            return withStartConflictRows(host: host) { rows -> StubOutcome in
                guard let idFilter, let index = rows.firstIndex(where: { $0.id == idFilter }) else {
                    return StubOutcome(statusCode: 200, data: Data("[]".utf8))
                }
                if !rows[index].isOpen, rows.contains(where: { $0.isOpen && $0.id != idFilter }) {
                    return StubOutcome(statusCode: 409, data: Data(startConflictDuplicateBody.utf8))
                }
                rows[index].endedAt = nil
                rows[index].durationSeconds = nil
                rows[index].autoClosedReason = nil
                return StubOutcome(statusCode: 200, data: Data(startConflictRowsJSON([rows[index]]).utf8))
            }
        }
        let endedAt = fields["ended_at"] as? String
        let duration = fields["duration_seconds"] as? Int
        let idFilter = startConflictIDFilter(in: request)
        let closed = withStartConflictRows(host: host) { rows -> [StartConflictRow] in
            guard let endedAt else { return [] }
            var touched: [StartConflictRow] = []
            for index in rows.indices where rows[index].isOpen {
                if let idFilter, rows[index].id != idFilter { continue }
                rows[index].endedAt = endedAt
                rows[index].durationSeconds = duration ?? rows[index].durationSeconds
                rows[index].autoClosedReason = fields["auto_closed_reason"] as? String
                touched.append(rows[index])
            }
            return touched
        }
        return StubOutcome(statusCode: 200, data: Data(startConflictRowsJSON(closed).utf8))
    }

    /// SELECT. 지금 표를 그대로 비춘다 — `ended_at=is.null` 이 붙으면 열린 행만(다른 호스트의
    /// `openQuery` 관용구와 같다).
    private static func startConflictSelect(host: String, request: URLRequest) -> Data {
        var rows = startConflictRows(forHost: host)
        // `id=eq.<…>`(fetchMySessionCloseFacts — 0.4.9) — 그 행만.
        if let idFilter = startConflictIDFilter(in: request) {
            rows = rows.filter { $0.id == idFilter }
        }
        // `fetchMyOverlappingSessions` 의 `or=(ended_at.is.null,ended_at.gte.<since>)` — 열린 행과 since 이후에 끝난 행만.
        // 걸러 주지 않으면 since 앞에 끝난 옛 행까지 '겹치는 세션'으로 읽혀 그 조회를 쓰는 판정이 거짓 양성이 된다.
        if let since = startConflictOverlapSince(in: request) {
            let overlapping = rows.filter { row in
                guard let ended = row.endedAt else { return true }
                guard let endedDate = startConflictParseDate(ended) else { return true }
                return endedDate >= since
            }
            return Data(startConflictRowsJSON(overlapping).utf8)
        }
        let openOnly = request.url?.query?.contains("ended_at=is.null") == true
        return Data(startConflictRowsJSON(openOnly ? rows.filter { $0.isOpen } : rows).utf8)
    }

    private static func startConflictOverlapSince(in request: URLRequest) -> Date? {
        guard let url = request.url,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let raw = items.first(where: { $0.name == "or" })?.value,
              let range = raw.range(of: "ended_at.gte.")
        else { return nil }
        let tail = raw[range.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: ")"))
        return startConflictParseDate(tail)
    }

    static func startConflictParseDate(_ text: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) { return date }
        return ISO8601DateFormatter().date(from: text)
    }

    private static func startConflictRowsJSON(_ rows: [StartConflictRow]) -> String {
        let items = rows.map { row in
            let ended = row.endedAt.map { "\"\($0)\"" } ?? "null"
            let duration = row.durationSeconds.map(String.init) ?? "null"
            let reason = row.autoClosedReason.map { "\"\($0)\"" } ?? "null"
            return """
            {"id":"\(row.id)","user_id":"\(startConflictUserID)","started_at":"\(row.startedAt)",\
            "ended_at":\(ended),"duration_seconds":\(duration),"auto_closed_reason":\(reason)}
            """
        }
        return "[" + items.joined(separator: ",") + "]"
    }

    private static func startConflictObject(in body: String) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any] ?? [:]
    }

    /// 본문에서 들어오는 행들을 읽는다. PostgREST 는 객체 하나와 배열을 모두 받으므로 둘 다 본다.
    /// `ended_at` 이 **없거나 null** 이면 열린 행이다 — `StartSessionRequest` 는 그 키를 아예 싣지 않고,
    /// `CompletedSessionRequest` 는 값을 싣는다. 그 차이가 이 스텁의 유일한 갈림길이다.
    private static func startConflictInsertRows(in body: String) -> [StartConflictRow] {
        let decoded = try? JSONSerialization.jsonObject(with: Data(body.utf8))
        let objects: [[String: Any]]
        if let one = decoded as? [String: Any] {
            objects = [one]
        } else if let many = decoded as? [[String: Any]] {
            objects = many
        } else {
            objects = []
        }
        return objects.map { object in
            StartConflictRow(
                id: object["id"] as? String ?? "unknown-id",
                startedAt: object["started_at"] as? String ?? "2026-10-09T00:00:00Z",
                endedAt: object["ended_at"] as? String,
                durationSeconds: object["duration_seconds"] as? Int,
                autoClosedReason: object["auto_closed_reason"] as? String
            )
        }
    }

    private static func startConflictQueryValue(_ name: String, in request: URLRequest) -> String? {
        guard let url = request.url,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        else { return nil }
        return items.first(where: { $0.name == name })?.value
    }

    private static func startConflictIDFilter(in request: URLRequest) -> String? {
        guard let url = request.url,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let raw = items.first(where: { $0.name == "id" })?.value
        else { return nil }
        return raw.hasPrefix("eq.") ? String(raw.dropFirst(3)) : raw
    }

    private static func hasTeamFixture(for request: URLRequest) -> Bool {
        let host = request.url?.host
        return host == "team-hours-test"
            || host == ownSessionFixedClockHost
            || host == "expired-token"
            // 〔C03 3차〕 만료 자리표시로 복원한 세션의 401 → 갱신 → 재시도(V0409TokenVaultPoisonTests).
            || host == "placeholder-expired-token"
            || host == "stop-fails"
            || host == "signout-refresh-race"
            // 기기별 소유 주장 결합/스키마 부재 검증 호스트도 팀 픽스처가 필요하다(상태 행이 있어야
            // 그 행에 주장을 붙일 수 있고, 404 를 삼킨 뒤 폴링이 살아남았는지도 확인할 수 있다).
            || host?.contains("device-claim") == true
            || host == "status-device-table-missing"
            || host?.hasPrefix("korean-week-") == true
            // 토큰 잔디(v0.2.41) 호스트군: 근무 세션도 있어야 "토큰 조회가 근무 쪽을 막지 않는다"를 볼 수 있다
            // (완료 세션이 0건이면 근무 잔디가 비어 그 판정이 늘 참인 채로 의미를 잃는다).
            || host?.hasPrefix("token-daily-") == true
            || host?.hasPrefix("insights-token-") == true
    }
}

// MARK: - 확인된 진행 세션 씨뿌리기 (v0.3.45)

/// 테스트가 **"서버가 확인해 준 진행 세션"** 을 손으로 세울 때 쓴다.
///
/// 제품에서 이 상태는 한 가지 방법으로만 생긴다 — `startWork` 가 **들어간 행을 돌려받았거나**, 폴링의
/// 열린 행 id 가 내 id 와 같았을 때(`WorkTimerStore.confirmedServerSessionID` 주석의 규칙 (a)/(b)).
/// `currentSessionID` 만 세우는 것은 "이 맥이 그렇게 믿는다"일 뿐이고, 그 상태에서는 공유 행 쓰기 게이트가
/// 닫혀 하트비트가 나가지 않는다 — 그게 2026-10-09 유령 세션 사고를 막는 장치다.
///
/// 그래서 **하트비트가 나가는 것을 재는 테스트**는 이 함수로 세워야 한다. 반대로 게이트의 음성(유령은 못
/// 나간다)을 재는 테스트는 일부러 `currentSessionID` 만 세운다(V0345ConfirmedSessionGateTests).
@MainActor
func seedConfirmedSession(
    _ store: WorkTimerStore,
    _ sessionID: String,
    startedAt: Date = Date()
) {
    store.startedAt = startedAt
    store.currentSessionID = sessionID
    store.confirmedServerSessionID = WorkTimerStore.canonicalSessionID(sessionID)
}
