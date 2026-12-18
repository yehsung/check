import CheckCore
import Foundation
import Testing
@testable import CheckMobileKit

/// 〔B9 · 새 디자인 동작 바뀜 — 대표 #d_4ipI2nzxoLHP(대표-14 ①) · GAMES-HUB §6-4 C · 인계 behavior-1208 B9〕 게임 칸 그림을 서버에서 받는다.
/// 안드로이드 ee92f618f `GamesHubArtTest` 와 같은 표: 서버 없음/400 → 앱 안 그림 · 새 그림 → 바뀜 + 캐시 · 다음 실행 조건부 · 어긋난 그림 버림 ·
/// 404 면 캐시 지움 · 데모 · 시험은 받지 않음. 옛 길(앱 안 그림만)이면 '바뀜' 시험이 빨강이다.
@MainActor
@Suite("새 디자인 B9 — 게임 칸 그림 서버 받기")
struct V1025DesignHubArtTests {
    private static func store() -> GamesHubRemoteArt {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("hub-art-\(UUID().uuidString)", isDirectory: true)
        return GamesHubRemoteArt(cacheDirectory: dir, readsCache: true, usesNetwork: false)
    }

    @Test("판정 표 — 정사각 ±2% · 한 변 256~2048 · 2MB · 200 = 바꿈(맞을 때만) · 400/404 = 되돌림 · 304/5xx = 그대로")
    func rules() {
        #expect(GamesHubArtRules.isAcceptable(width: 256, height: 256) && GamesHubArtRules.isAcceptable(width: 2048, height: 2048))
        #expect(!GamesHubArtRules.isAcceptable(width: 255, height: 255) && !GamesHubArtRules.isAcceptable(width: 2049, height: 2049))
        #expect(GamesHubArtRules.isAcceptable(width: 1000, height: 1019), "2% 안인데 버렸다")
        #expect(!GamesHubArtRules.isAcceptable(width: 1000, height: 1030), "정사각이 아닌데 받았다")
        let good = (width: 512, height: 512)
        #expect(GamesHubArtRules.outcome(status: 200, byteCount: 1000, decoded: good) == .replace)
        #expect(GamesHubArtRules.outcome(status: 200, byteCount: GamesHubArtRules.maxBytes + 1, decoded: good) == .keep)
        #expect(GamesHubArtRules.outcome(status: 200, byteCount: 1000, decoded: nil) == .keep)
        #expect(GamesHubArtRules.outcome(status: 400, byteCount: 0, decoded: nil) == .revert)
        #expect(GamesHubArtRules.outcome(status: 404, byteCount: 0, decoded: nil) == .revert)
        #expect(GamesHubArtRules.outcome(status: 304, byteCount: 0, decoded: nil) == .keep)
        #expect(GamesHubArtRules.outcome(status: 503, byteCount: 0, decoded: nil) == .keep)
        // 받을 이름: 목록 차례 · 겹치면 한 번 · 내린 게임(윷 · 줄다리기) 뺌 · 자리 = 공개 버킷 game-art/hub/<이름>.webp.
        let keys = GamesHubArtRules.artKeys()
        // 〔12-12〕 내린 게임 몫은 스위치를 따른다(언덕 · 축구 · 탱크 — `GamesTakedown`). 열면 다시 13장.
        let shownArt = Set(GamesHubCatalog.entries.filter { !GamesTakedown.hides($0.blockKey) }.map(\.artKey))
        // 〔12-18 다시 엶 · #d_uplcKyndgOiX〕 윷 · 줄다리기 칸 그림은 다시 묻는다.
        #expect(keys.count == Set(keys).count && keys.count == shownArt.count && keys.contains("yut") && keys.contains("tug"))
        #expect(keys.first == "timing" && keys.contains("hill") == !GamesTakedown.hides("hill")
                && keys.contains("bump_soccer") == !GamesTakedown.hides("bump_soccer") && keys.contains("tank") == !GamesTakedown.hides("tank"))
        let project = URL(string: "https://example.supabase.co")!
        #expect(GamesHubArtRules.remoteURL("hill", projectURL: project).absoluteString
                == "https://example.supabase.co/storage/v1/object/public/game-art/hub/hill.webp")
    }

    @Test("받아들이기 — 서버 없음 = 앱 안 그림 · 새 그림 = 바뀜 + 캐시 + 다음 조건부 · 어긋난 그림 = 그대로 · 404 = 캐시 지움")
    func absorb() throws {
        let art = Self.store()
        let project = URL(string: "https://example.supabase.co")!
        // 지금 서버에는 hub/ 가 없다 — 400 → 받은 그림 없음(앱 안 그림 그대로).
        #expect(art.absorb(artKey: "hill", status: 400, data: Data(#"{"error":"not_found"}"#.utf8)) == .revert)
        #expect(art.image("hill") == nil)
        #expect(art.conditionalRequest("hill", projectURL: project).value(forHTTPHeaderField: "If-None-Match") == nil)

        // 새 그림 → 바뀜 · 캐시 · 다음 요청은 조건부.
        let png = try MeStoreTests.pngData(width: 512, height: 512)
        #expect(art.absorb(artKey: "hill", status: 200, data: png, etag: "\"v1\"", lastModified: "Thu, 10 Dec 2026 00:00:00 GMT") == .replace)
        let shown = try #require(art.image("hill"), "받은 그림이 칸에 안 섰다")
        #expect(shown.width == 512 && FileManager.default.fileExists(atPath: art.cacheFile("hill").path))
        let next = art.conditionalRequest("hill", projectURL: project)
        #expect(next.value(forHTTPHeaderField: "If-None-Match") == "\"v1\"" && next.value(forHTTPHeaderField: "If-Modified-Since") != nil)
        // 새 실행(저장소를 새로 만듦)도 캐시를 바로 올린다.
        let relaunched = GamesHubRemoteArt(cacheDirectory: art.cacheDirectory, readsCache: true, usesNetwork: false)
        #expect(relaunched.image("hill")?.width == 512, "캐시가 다음 실행에 안 올라왔다")

        // 304 · 5xx · 어긋난 그림(작음 · 정사각 아님) = 그대로.
        #expect(art.absorb(artKey: "hill", status: 304, data: Data()) == .keep)
        #expect(art.absorb(artKey: "hill", status: 500, data: Data()) == .keep)
        #expect(art.absorb(artKey: "hill", status: 200, data: try MeStoreTests.pngData(width: 128, height: 128)) == .keep)
        #expect(art.absorb(artKey: "hill", status: 200, data: try MeStoreTests.pngData(width: 512, height: 300)) == .keep)
        #expect(art.image("hill")?.width == 512, "어긋난 그림에 이전 그림을 잃었다")

        // 서버에서 내렸다(404) → 캐시 지우고 앱 안 그림.
        #expect(art.absorb(artKey: "hill", status: 404, data: Data()) == .revert)
        #expect(art.image("hill") == nil && !FileManager.default.fileExists(atPath: art.cacheFile("hill").path))
        #expect(art.image("tank") == nil, "받은 적 없는 칸에 그림이 섰다")
    }

    @Test("받기 문 — 데모 · 시험은 받지 않음 · 앱 한 벌은 시험에서 망을 안 쓴다")
    func neverFetchesInDemoOrTests() {
        let project = URL(string: "https://example.supabase.co")!
        let networked = GamesHubRemoteArt(cacheDirectory: FileManager.default.temporaryDirectory, readsCache: false, usesNetwork: true)
        networked.refreshIfNeeded(projectURL: project, isDemo: true)
        #expect(networked.pendingRefresh == nil, "데모에서 서버 그림을 물었다")
        #expect(!GamesHubRemoteArt.shared.usesNetwork && !GamesHubRemoteArt.shared.readsCache)
        GamesHubRemoteArt.shared.refreshIfNeeded(projectURL: project, isDemo: false)
        #expect(GamesHubRemoteArt.shared.pendingRefresh == nil)
    }

    @Test("화면 배선(소스) — 칸 그림 차례 = 받은 그림 → 앱 안 그림 → 단색 · 150ms 겹쳐 바꿈 · 게임 고르기 · 무리 격자가 받기를 연다")
    func wiring() throws {
        let views = try IntegrationContractTests.code("Sources/CheckMobileKit/Games/GamesHubViews.swift")
        let art = try GamesChessSpectateTests.block(of: "struct GamesHubTileArt: View", in: views)
        let order = ["Rectangle().fill(GamesHubTileArt.color(entry.backdrop))", "MobileArt.hubTile(entry.artKey)", "if let remote {"]
            .map { art.range(of: $0)?.lowerBound }
        #expect(order.allSatisfy { $0 != nil } && zip(order, order.dropFirst()).allSatisfy { $0.0! < $0.1! }, "칸 그림 차례가 틀렸다")
        #expect(art.contains("GamesHubRemoteArt.shared.image(entry.artKey)") && art.contains(".transition(.opacity)")
                && art.contains(".linear(duration: 0.15)") && art.contains("reduceMotion ? nil"))
        let refresh = "GamesHubRemoteArt.shared.refreshIfNeeded(projectURL: store.context.service.projectURL, isDemo: store.context.isDemo)"
        #expect(views.components(separatedBy: refresh).count - 1 == 2, "게임 고르기 · 무리 격자 둘 다 받기를 열어야 한다")
    }
}
