// 판 안 빠른 문구(계약 §3-9 `duel_quick_phrases()` → `{status, items:[{id, text}]}` · §1-9 `duel_quick_phrases` 표 · 결정 DU-06).
//
// DU-06 "모든 판을 빠른 문구 · 이모티콘만" — 오목 · 알까기의 자유 입력을 없애고 서버가 정본인 문구 목록만 오간다.
//  · 오목: 지금처럼 `kind:'quick'` + **문구 id**(`GomokuQuickPhrase` 여덟 코드와 같은 자리). 서버는 id · text 둘 다 받는다.
//  · 알까기: 본문 하나뿐인 채팅이라 **문구 text** 를 본문으로 그대로 보낸다.
//  · 받는 쪽은 지금처럼 그린다(오목은 코드 → 글, 모르는 코드는 `chatUnknownQuick` 한 줄).
// 함수가 서버에 아직 없으면(PGRST202 → `.databaseSchemaMissing` — 앱이 db push 보다 먼저 나간 창) 오목 여덟 문구로 대신한다.
import Foundation

/// 빠른 문구 한 줄(서버 `duel_quick_phrases` 표 한 행).
package nonisolated struct DuelQuickPhrase: Decodable, Equatable, Hashable, Identifiable, Sendable {
    package var id: String
    package var text: String

    package init(id: String, text: String) {
        self.id = id
        self.text = text
    }

    /// 서버 목록이 없을 때 — 지금 오목 여덟 문구(코드 · 글 그대로).
    package static let fallback: [DuelQuickPhrase] = GomokuQuickPhrase.allCases.map {
        DuelQuickPhrase(id: $0.rawValue, text: $0.text)
    }

    private enum CodingKeys: String, CodingKey { case id, text }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        text = try c.decode(String.self, forKey: .text)
    }
}

/// `duel_quick_phrases()` 응답. 줄 하나가 깨져도 나머지는 산다.
package nonisolated struct DuelQuickPhrasesResponse: Decodable, Equatable, Sendable {
    package var status: String
    package var items: [DuelQuickPhrase]

    package init(status: String, items: [DuelQuickPhrase]) {
        self.status = status
        self.items = items
    }

    private enum CodingKeys: String, CodingKey { case status, items }

    package init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        status = (try? c.decode(String.self, forKey: .status)) ?? "unknown"
        let rows = (try? c.decodeIfPresent([Lossy].self, forKey: .items)) ?? nil
        items = (rows ?? []).compactMap(\.value).filter { !$0.id.isEmpty && !$0.text.isEmpty }
    }

    private struct Lossy: Decodable {
        let value: DuelQuickPhrase?
        init(from decoder: any Decoder) throws { value = try? DuelQuickPhrase(from: decoder) }
    }
}

/// 인자 없는 RPC 본문(`{}`).
private nonisolated struct DuelEmptyRequest: Encodable, Sendable {}

extension SupabaseWorkService {
    /// 빠른 문구 목록 한 번(읽기 — 교착 재시도 없음).
    package func duelQuickPhrases(accessToken: String) async throws -> DuelQuickPhrasesResponse {
        try await duelRPC("duel_quick_phrases", body: DuelEmptyRequest(), accessToken: accessToken)
    }
}

extension DuelQuickPhrase {
    /// 조회 결과 → (쓸 목록, 다시 부르지 않아도 되는가).
    /// ok + 줄 있음 → 서버 목록. 함수 없음(PGRST202) → 오목 여덟 문구이고 이 세션에서 다시 부르지 않는다.
    /// 그 밖(연결 · 거절 · 빈 목록) → 들고 있던 목록 그대로이고 다음 계기에 다시 부른다.
    package static func resolve(
        _ result: Result<DuelQuickPhrasesResponse, any Error>, current: [DuelQuickPhrase]
    ) -> (phrases: [DuelQuickPhrase], loaded: Bool) {
        switch result {
        case .success(let response):
            guard response.status == "ok", !response.items.isEmpty else { return (current, false) }
            return (response.items, true)
        case .failure(let error):
            if (error as? SupabaseWorkServiceError) == .databaseSchemaMissing { return (fallback, true) }
            return (current, false)
        }
    }

    /// 운영 배선 한 번(세션 복구 포함). 세션이 없거나 세대가 밀렸으면 nil(아무것도 바꾸지 않는다).
    @MainActor
    package static func load(host: any GomokuStoreHost) async -> Result<DuelQuickPhrasesResponse, any Error>? {
        guard let userID = host.session?.userID else { return nil }
        let generation = host.sessionGeneration
        let service = host.service
        do {
            let response = try await host.withSessionRetry { session in
                guard host.sessionGeneration == generation, session.userID == userID else { throw CancellationError() }
                return try await service.duelQuickPhrases(accessToken: session.accessToken)
            }
            guard host.sessionGeneration == generation, host.session?.userID == userID else { return nil }
            return .success(response)
        } catch is CancellationError {
            return nil
        } catch {
            guard host.sessionGeneration == generation else { return nil }
            if case .cancelled = host.classifyAuthError(error) { return nil }
            return .failure(error)
        }
    }
}

extension DuelGroupState {
    /// 빠른 문구를 서버에서 받는다(세션마다 한 번 — 받았거나 함수가 없다고 들었으면 다시 안 부른다).
    package func refreshQuickPhrases(host: (any GomokuStoreHost)?) async {
        guard !quickPhrasesLoaded, let host, let result = await DuelQuickPhrase.load(host: host) else { return }
        let resolved = DuelQuickPhrase.resolve(result, current: quickPhrases)
        applyQuickPhrases(resolved.phrases, loaded: resolved.loaded)
    }

    /// 이 본문이 빠른 문구인가(알까기 — 본문이 문구 글 그대로다). 앞뒤 빈칸은 본다.
    package func isQuickPhraseText(_ body: String) -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return quickPhrases.contains { $0.text == trimmed }
    }
}
