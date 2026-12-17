import CheckCore
import CoreGraphics
import Foundation
import ImageIO
import Observation

// MARK: - 〔B9 · 판 1.0.25〕 게임 칸 그림을 서버에서 받기(GAMES-HUB §6-4 C · 인계 behavior-1208 B9 · 대표 #d_4ipI2nzxoLHP · 대표-14 ①)
//
// 안드로이드 ee92f618f `GamesHubRemoteArt.kt`(`GamesHubArtRules` · `GamesHubArt`)와 같은 표. 받기 꼴은 탱크 그림(`GamesTankArt`) 그대로.
// 칸 그림 차례: 1) 받은 그림(운영 Storage 공개 버킷 `game-art/hub/<artKey>.webp` · 캐시 `Caches/check.game-art/hub`)
//   2) 없으면 앱 안 그림(`hub-<artKey>.webp`) 3) 그것도 없으면 칸 `backdrop` 단색.
// 게임 고르기가 처음 뜰 때 프로세스당 한 번 조건부 요청(If-None-Match · If-Modified-Since). 받은 그림은 앱 안 그림 위로 150ms 겹쳐 바뀐다.
// 검사: 정사각(±2%) · 한 변 256~2048px · 2MB 이하 — 어긋나면 버리고 이전 그림. 400 · 404(서버에 없음) = 캐시를 지우고 앱 안 그림으로.
// 서버에 그림을 올리는 일은 운영 쓰기라 이 코드 밖이다(올리기 전에는 늘 400/404 → 앱 안 그림 · 지금 화면 그대로).
// **데모 · 시험에서는 받지 않는다**(시험은 저장소를 따로 만들어 `absorb` 를 바로 부른다). UIKit 을 쓰지 않는다 — 맥 `swift test` 가 잰다.

/// 칸 그림 받기 판정(안드로이드 `GamesHubArtRules` 와 같은 값).
package enum GamesHubArtRules {
    /// 받는 그림 상한(바이트).
    package static let maxBytes = 2 * 1024 * 1024
    package static let minSide = 256
    package static let maxSide = 2048
    /// 정사각 허용(비율 ±2%).
    package static let squareTolerance = 0.02
    /// 12-09 대표 지시로 내린 게임(윷 · 줄다리기) — 서버 그림을 묻지 않는다. 목록은 `GamesTakedown.hidden` 한 곳(안드로이드 `GamesTakedown.hides` 와 같은 둘).
    package static var takenDownBlockKeys: Set<String> { GamesTakedown.hidden }

    /// Storage 자리(공개 버킷 `game-art` 뒤).
    package static func objectPath(_ artKey: String) -> String { "hub/\(artKey).webp" }

    package static func remoteURL(_ artKey: String, projectURL: URL) -> URL {
        projectURL.appendingPathComponent("storage/v1/object/public/game-art/\(objectPath(artKey))")
    }

    package static func isAcceptable(width: Int, height: Int) -> Bool {
        guard (minSide...maxSide).contains(width), (minSide...maxSide).contains(height) else { return false }
        return abs(Double(width) / Double(height) - 1) <= squareTolerance
    }

    /// `decoded` = 본문을 읽어 낸 그림 크기(못 읽었으면 nil). 400 은 Storage 가 없는 개체에 주는 답(404 와 같게 본다).
    package static func outcome(status: Int, byteCount: Int, decoded: (width: Int, height: Int)?) -> GamesHubArtOutcome {
        switch status {
        case 200:
            guard byteCount <= maxBytes, let decoded, isAcceptable(width: decoded.width, height: decoded.height) else { return .keep }
            return .replace
        case 400, 404: return .revert
        default: return .keep
        }
    }

    /// 받을 그림 이름(목록 차례 · 겹치면 한 번 · 내린 게임 뺌).
    package static func artKeys() -> [String] {
        var keys: [String] = []
        for entry in GamesHubCatalog.entries where !takenDownBlockKeys.contains(entry.blockKey) && !keys.contains(entry.artKey) {
            keys.append(entry.artKey)
        }
        return keys
    }

    /// 그림 바이트 → 픽셀 크기(못 읽으면 nil).
    package static func pixelSize(of data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (w, h)
    }
}

/// 받은 답을 어떻게 하나.
package enum GamesHubArtOutcome: Equatable, Sendable {
    case keep
    case revert
    case replace
}

/// 칸 그림 저장소(앱에 한 벌 — `shared`). 화면은 `image(_:)` 를 읽고, 받기가 끝나면 `revision` 이 올라 칸이 다시 그린다.
package final class GamesHubRemoteArt: @unchecked Sendable {
    package static let shared = GamesHubRemoteArt()

    package let cacheDirectory: URL
    package let readsCache: Bool
    package let usesNetwork: Bool
    package let session: URLSession
    private let keys: () -> [String]

    private let lock = NSLock()
    private var decoded: [String: CGImage] = [:]
    private var missing: Set<String> = []
    private var refreshStarted = false
    private var refreshTask: Task<Void, Never>?
    /// 그림이 바뀐 횟수(관찰 값 — 칸이 다시 그린다).
    package let revision = GamesTankArtRevision()

    /// - Parameters:
    ///   - readsCache: 디스크 캐시를 읽는가(앱 = 참 · 시험 기본 = 거짓 — 시험은 따로 저장소를 만들 때 참으로 준다).
    ///   - usesNetwork: 첫 조회 때 조건부 요청을 여는가(앱 = 참 · 시험 = 거짓).
    package init(cacheDirectory: URL = GamesHubRemoteArt.defaultCacheDirectory,
                 readsCache: Bool = !CheckPanelVisibility.isRunningTests,
                 usesNetwork: Bool = !CheckPanelVisibility.isRunningTests,
                 session: URLSession = .shared,
                 keys: @escaping () -> [String] = GamesHubArtRules.artKeys) {
        self.cacheDirectory = cacheDirectory
        self.readsCache = readsCache
        self.usesNetwork = usesNetwork
        self.session = session
        self.keys = keys
    }

    package static var defaultCacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("check.game-art/hub", isDirectory: true)
    }

    package func cacheFile(_ artKey: String) -> URL { cacheDirectory.appendingPathComponent("\(artKey).webp") }
    func metaFile(_ artKey: String) -> URL { cacheDirectory.appendingPathComponent("\(artKey).json") }

    // MARK: 읽기

    /// 받은 그림(캐시에 있고 쓸 만하면). 없으면 nil — 칸은 앱 안 그림. 관찰 값(`revision`)을 읽는다.
    package func image(_ artKey: String) -> CGImage? {
        _ = revision.count
        lock.lock()
        defer { lock.unlock() }
        if let hit = decoded[artKey] { return hit }
        if missing.contains(artKey) { return nil }
        guard readsCache, let data = try? Data(contentsOf: cacheFile(artKey)), data.count <= GamesHubArtRules.maxBytes,
              let size = GamesHubArtRules.pixelSize(of: data), GamesHubArtRules.isAcceptable(width: size.width, height: size.height),
              let image = GamesTankArt.decode(data) else {
            missing.insert(artKey)
            return nil
        }
        decoded[artKey] = image
        return image
    }

    // MARK: 받기

    /// 조건부 요청(캐시가 쓸 만할 때만 ETag · Last-Modified 를 붙인다).
    package func conditionalRequest(_ artKey: String, projectURL: URL) -> URLRequest {
        var request = URLRequest(url: GamesHubArtRules.remoteURL(artKey, projectURL: projectURL), cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: 15)
        let hasCache = (try? Data(contentsOf: cacheFile(artKey))).flatMap(GamesHubArtRules.pixelSize(of:)) != nil
        let meta = readMeta(artKey)
        if hasCache, let etag = meta["etag"] { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        if hasCache, let modified = meta["last_modified"] { request.setValue(modified, forHTTPHeaderField: "If-Modified-Since") }
        return request
    }

    /// 응답 하나를 받아들인다(네트워크와 떨어져 있어 시험이 바로 부른다). 반환 = 판정.
    @discardableResult
    package func absorb(artKey: String, status: Int, data: Data, etag: String? = nil, lastModified: String? = nil) -> GamesHubArtOutcome {
        let size = status == 200 && data.count <= GamesHubArtRules.maxBytes ? GamesHubArtRules.pixelSize(of: data) : nil
        let outcome = GamesHubArtRules.outcome(status: status, byteCount: data.count, decoded: size)
        let fm = FileManager.default
        switch outcome {
        case .keep:
            return outcome
        case .revert:
            let hadCache = fm.fileExists(atPath: cacheFile(artKey).path)
            try? fm.removeItem(at: cacheFile(artKey))
            try? fm.removeItem(at: metaFile(artKey))
            guard hadCache else { return outcome }
        case .replace:
            try? fm.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            do {
                try data.write(to: cacheFile(artKey), options: .atomic)
            } catch {
                return .keep
            }
            var meta: [String: String] = [:]
            meta["etag"] = etag
            meta["last_modified"] = lastModified
            if let encoded = try? JSONEncoder().encode(meta) { try? encoded.write(to: metaFile(artKey), options: .atomic) }
        }
        lock.lock()
        decoded[artKey] = nil
        missing.remove(artKey)
        lock.unlock()
        announceChange()
        return outcome
    }

    /// 게임 고르기가 처음 뜰 때 한 번 — 그림을 목록 차례로 조건부 요청한다. 데모 · 시험(`usesNetwork` 거짓)에서는 아무것도 안 한다.
    package func refreshIfNeeded(projectURL: URL, isDemo: Bool) {
        guard usesNetwork, !isDemo else { return }
        lock.lock()
        let first = !refreshStarted
        refreshStarted = true
        lock.unlock()
        guard first else { return }
        let keys = keys()
        let task = Task.detached(priority: .utility) { [self] in
            for key in keys { await self.refresh(key, projectURL: projectURL) }
        }
        lock.withLock { refreshTask = task }
    }

    /// 지금 도는 받기(시험이 끝을 기다린다). 받기를 안 열었으면 nil.
    package var pendingRefresh: Task<Void, Never>? { lock.withLock { refreshTask } }

    private func refresh(_ artKey: String, projectURL: URL) async {
        guard let (data, response) = try? await session.data(for: conditionalRequest(artKey, projectURL: projectURL)),
              let http = response as? HTTPURLResponse else { return }
        absorb(artKey: artKey, status: http.statusCode, data: data,
               etag: http.value(forHTTPHeaderField: "ETag"), lastModified: http.value(forHTTPHeaderField: "Last-Modified"))
    }

    /// 관찰 값 올리기는 메인 스레드에서(받기는 떼어 낸 작업에서 끝난다).
    private func announceChange() {
        if Thread.isMainThread {
            revision.bump()
        } else {
            let revision = revision
            DispatchQueue.main.async { revision.bump() }
        }
    }

    private func readMeta(_ artKey: String) -> [String: String] {
        guard let data = try? Data(contentsOf: metaFile(artKey)),
              let meta = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return meta
    }
}
