import Foundation

extension SupabaseWorkService {
    package func sendNoBody<Body: Encodable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        body: Body,
        accessToken: String,
        prefer: String?
    ) async throws {
        _ = try await send(
            path: path,
            method: method,
            queryItems: queryItems,
            body: body,
            accessToken: accessToken,
            prefer: prefer
        )
    }

    package func sendData(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        body: Data,
        contentType: String,
        accessToken: String,
        extraHeaders: [String: String] = [:]
    ) async throws -> Data {
        guard anonKey != nil else {
            throw SupabaseWorkServiceError.missingAnonKey
        }

        var request = try authorizedRequest(
            url: try url(path: path, queryItems: queryItems),
            method: method,
            accessToken: accessToken,
            contentType: contentType
        )
        for (name, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: name)
        }
        request.httpBody = body

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              200..<300 ~= httpResponse.statusCode
        else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw serviceError(statusCode: statusCode, data: data)
        }
        return data
    }

    package func send<Body: Encodable>(
        path: String,
        method: String,
        queryItems: [URLQueryItem] = [],
        body: Body?,
        accessToken: String?,
        prefer: String?
    ) async throws -> Data {
        guard anonKey != nil else {
            throw SupabaseWorkServiceError.missingAnonKey
        }

        var request = try authorizedRequest(
            url: try url(path: path, queryItems: queryItems),
            method: method,
            accessToken: accessToken,
            contentType: body == nil ? nil : "application/json",
            prefer: prefer
        )
        if let body {
            request.httpBody = try encoder.encode(body)
        }

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              200..<300 ~= httpResponse.statusCode
        else {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw serviceError(statusCode: statusCode, data: data)
        }
        return data
    }

    /// 우리 서버로 가는 요청 한 장의 머리글을 **한 곳에서** 만든다(그룹 개편 설계 §2-1): apikey · Bearer · Accept ·
    /// Content-Type · Prefer · `x-aing-client`. 새 몸통(직접 `URLRequest` 를 만드는 자리)을 만들지 말고 이것을 부른다 —
    /// 켜는 날부터 문지기가 `x-aing-client` 없는 요청을 426 으로 막으므로, 한 자리라도 빠지면 그 기능만 조용히 죽는다
    /// (소스 계약 시험 `GroupClientHeaderTests` 가 CheckCore 의 `URLRequest(` 를 센다).
    ///
    /// Bearer 는 토큰이 없으면 anon 키다(지금 `send` 규칙 그대로). `x-aing-client` 는 주소 호스트가 projectURL 과 같을 때만,
    /// 정체(빌드)를 알 때만 싣는다. 세션 설정(`httpAdditionalHeaders`)에 넣지 않는 이유: 스텁 세션 시험이 빠짐을 못 잡는다.
    package nonisolated func authorizedRequest(
        url: URL,
        method: String,
        accessToken: String?,
        accept: String = "application/json",
        contentType: String? = nil,
        prefer: String? = nil
    ) throws -> URLRequest {
        guard let anonKey else {
            throw SupabaseWorkServiceError.missingAnonKey
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(accessToken ?? anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue(accept, forHTTPHeaderField: "Accept")
        if let prefer {
            request.setValue(prefer, forHTTPHeaderField: "Prefer")
        }
        if let contentType {
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        attachClientIdentity(to: &request)
        return request
    }

    /// `x-aing-client` 한 줄(같은 호스트 · 정체를 알 때만). `authorizedRequest` 가 부른다.
    package nonisolated func attachClientIdentity(to request: inout URLRequest) {
        guard let clientIdentity, let url = request.url,
              AingClientIdentity.shouldAttach(to: url, projectURL: projectURL)
        else { return }
        request.setValue(clientIdentity.headerValue, forHTTPHeaderField: AingClientIdentity.headerName)
    }

    package func serviceError(statusCode: Int, data: Data) -> SupabaseWorkServiceError {
        // ★ 옛 판 막기(그룹 개편 §7 문지기) — 426 또는 본문 code `AING_UPDATE_REQUIRED` 는 **무엇보다 먼저** 가른다.
        //   지금까지 이 응답은 아래 `.authMessage` 로 접혀 푸터에 문구만 떴다. 이제는 걸쇠를 세워 막기 화면이 뜨게 하고,
        //   처분은 `.transient`(로그아웃하지 않음 — AuthErrorRules). 426 은 다른 갈래(23505·5xx·429·401)와 겹치지 않으므로
        //   맨 앞에 둬도 기존 분류는 한 갈래도 바뀌지 않는다(그 갈래들의 입력은 426 도 아니고 이 code 도 없다).
        if let refusal = UpdateRequiredRefusal.detect(statusCode: statusCode, data: data) {
            updateRequiredLatch.trip(message: refusal.message)
            return .updateRequired(message: refusal.message)
        }

        // Postgres 유니크 위반 코드(23505)는 GoTrue 의 정수 code 와 타입이 섞여 안전하게 디코드할 수 없으므로
        // 원문 본문에서 직접 식별한다(제약명 또는 SQLSTATE). 디코드 성패와 무관하게 우선 판정한다.
        let rawBody = String(decoding: data, as: UTF8.self).lowercased()
        if rawBody.contains("work_sessions_one_open_per_user")
            || rawBody.contains("23505")
            || (rawBody.contains("duplicate key") && rawBody.contains("work_sessions")) {
            return .sessionAlreadyOpen
        }

        // ★ 상태코드 게이트 — 본문 메시지 폴딩(.authMessage)보다 **먼저** 건다. GoTrue 는 5xx/429 에도
        //   {"msg":...} 본문을 실어 주는데, 그걸 .authMessage 로 접으면 classifyAuthError 가 .fatal 로 봐
        //   무료플랜 일시정지(5xx)·레이트리밋(429) 같은 일시 장애가 refresh 경로에서 **강제 로그아웃**이 됐다
        //   (transient 분기가 .invalidResponse(5xx)/.rateLimited 만 받으므로 여기서 그 모양으로 던져야 산다).
        //   4xx 의미는 불변이다 — 400 invalid_grant(회전 실패)·401/403 은 아래 기존 분류를 그대로 지난다.
        if statusCode >= 500 {
            return .invalidResponse(statusCode)
        }
        if statusCode == 429 {
            // 남은 초는 본문("…after N seconds")에서 뽑고, 못 뽑으면 nil 이다(0으로 지어내면 재시도가 바로 열린다).
            return .rateLimited(retryAfterSeconds: Self.retryAfterSeconds(in: rawBody))
        }

        guard let response = try? decoder.decode(SupabaseErrorResponse.self, from: data) else {
            return statusCode == 401 ? .sessionExpired : .invalidResponse(statusCode)
        }

        let message = [
            response.message,
            response.msg,
            response.errorDescription,
            response.error
        ]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }

        let lowercased = [message, response.errorCode]
            .compactMap { $0?.lowercased() }
            .joined(separator: " ")

        if lowercased.contains("schema cache") || lowercased.contains("could not find the table") {
            return .databaseSchemaMissing
        }
        if lowercased.contains("invalid api key") {
            return .invalidAPIKey
        }
        // 〔C03 3차 · 12-18〕 PostgREST 는 JWT 거절의 갈래를 **`code`** 에 싣는다. 위 `lowercased` 는 message · error_code 만 엮어
        // 'pgrst301' 글자는 거기 나타난 적이 없다 — 서명이 틀린 토큰의 401 `{"code":"PGRST301","message":"JWSError JWSInvalidSignature"}`
        // (판에 따라 "No suitable key or wrong key type" 등)은 jwt · expired 글자도 없어 `.authMessage` 로 접혔고, 갱신 · 재시도
        // (`withSessionRetry` · `withMobileSessionRetry`)를 못 타 영문 원문만 떴다. 실행 복원의 만료 자리표시
        // (`SupabaseSession.expiredAccessTokenPlaceholder`)가 실행 갱신 일시 실패 뒤 서버에 닿으면 받는 답이 바로 이것이다.
        // PGRST301(토큰 형식 · 서명 거절)은 refresh 로 새 토큰을 받으면 풀리는 거절이라 만료와 같은 갈래로 본다.
        if lowercased.contains("jwt expired") || lowercased.contains("pgrst301")
            || response.code?.uppercased() == "PGRST301"
            || (statusCode == 401 && (lowercased.contains("jwt") || lowercased.contains("expired"))) {
            return .sessionExpired
        }
        // 리프레시 토큰 만료/재사용은 "Invalid Refresh Token: Already Used" 로 오는데, 아래 "already" 가드가
        // 이걸 먼저 삼켜 로그인 화면에 "이미 가입된 이메일"로 뜬다(사용자는 계정이 잠긴 줄 안다). 반드시 그 앞에서
        // 세션 만료로 분류한다 — 가입 응답엔 refresh token 문구가 없으므로 중복 가입 분류는 그대로 살아 있다.
        if lowercased.contains("refresh token") || lowercased.contains("refresh_token")
            || lowercased.contains("invalid_grant") {
            return .sessionExpired
        }
        // A45(12-08 계약 앱 몫 6): 다른 기기에서 이 기기를 빼면 서버가 로그인 세션 줄을 지운다. 새로 고침이 그때
        // GoTrue 오류 코드 `session_not_found` · `session_expired` 로 오면 위 글자에 안 걸린다 — 같은 '세션 만료'로 본다.
        // 〔C03 3차〕 GoTrue 가 서명 · 만료가 틀린 access token 을 거절하는 모양은 403 `error_code: bad_jwt`("invalid JWT: unable to parse or
        // verify signature, …")다 — 401 이 아니라 위 jwt 줄에 안 걸린다. 같은 '세션 만료'로 본다(갱신하면 풀린다).
        if response.errorCode.map({ ["session_not_found", "session_expired", "bad_jwt"].contains($0.lowercased()) }) == true {
            return .sessionExpired
        }
        if lowercased.contains("invalid login credentials") {
            return .invalidLoginCredentials
        }
        if lowercased.contains("email not confirmed") || lowercased.contains("email_not_confirmed") {
            return .emailNotConfirmed
        }
        if lowercased.contains("already") || lowercased.contains("registered") || lowercased.contains("exists") {
            return .emailAlreadyRegistered
        }
        if lowercased.contains("signup") && lowercased.contains("disable") {
            return .signupDisabled
        }
        // ★ 아래 "password" 가드보다 **먼저** 걸러야 한다. GoTrue 의 "New password should be different from
        //   the old password." 도 password 를 포함하므로, 순서가 바뀌면 재사용 거절이 통째로 .weakPassword 로
        //   뭉개져 사용자는 "예전과 같은 비밀번호는 안 돼요" 대신 "비밀번호 조건 확인"을 본다(무엇을 고쳐야
        //   하는지 알 수 없는 안내다). 여기서 판정하지 못하면 페이로드가 사라져 사후 복구도 불가능하다.
        if lowercased.contains("different from the old password") || lowercased.contains("same_password") {
            return .samePasswordReuse
        }
        if lowercased.contains("password") {
            return .weakPassword
        }
        if let message {
            return .authMessage(message)
        }
        return .invalidResponse(statusCode)
    }

    package func url(path: String, queryItems: [URLQueryItem]) throws -> URL {
        var components = URLComponents(url: projectURL.appending(path: path), resolvingAgainstBaseURL: false)
        components?.queryItems = queryItems.isEmpty ? nil : queryItems
        guard let url = components?.url else {
            throw URLError(.badURL)
        }
        return url
    }
}
