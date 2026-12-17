import CheckCore
import CoreGraphics
import Foundation
import ImageIO
import Observation
import SwiftUI

// MARK: - 아잉 탱크 — 폰 그림 저장소(맥 `Sources/check/TankArt.swift` · 폰 `GamesSoccerArt` 와 같은 꼴 · '굽지 않기')
//
// 점토 그림 스물여섯 장은 대표가 다시 고를 그림이다(메모리 assets-users-iterate-must-not-be-baked-in) — **앱 번들에 넣지 않는다**:
//   1) 디스크 캐시(`Caches/check.game-art/tank/<이름>@3x.png`) — 운영 Storage 공개 버킷 `game-art` 의 `tank/<이름>@3x.png` 에서 받은 것.
//   2) 없으면 **벡터 폴백**(그리는 쪽 `GamesTankPainter` 가 도형으로 그린다 — 번들 그림 0장).
// 조건부 요청(ETag · Last-Modified) — 200 = 바꿈(검사 통과 때만) · 304 = 그대로 · 없는 개체(404 · 400+not_found) = 캐시 지우고 벡터로 ·
// 그 밖(5xx · 끊김 · 못 쓰는 그림) = 그대로. 언제 받나: 탱크 화면이 처음 뜰 때 프로세스당 한 번. **데모 · 시험에서는 받지 않는다.**
// 시험 · 렌더는 `CHECK_TANK_ART_DIR=<폴더>`(파일 `<이름>@3x.png` 또는 `<이름>.png`)로 **로컬 파일을 주입**한다.
// 회전축 = 그림 한가운데 · 늘리지 않음(비율 그대로 칸 안 — `GamesTankSpriteFit`) — ART-UPLOAD.md.
//
// ── 플랫폼 ──────────────────────────────────────────────────────────────────────────────
// UIKit 을 쓰지 않는다(CGImage · ImageIO 뿐) — macOS `swift test` 가 판정 · 흡수 · 주입 읽기를 그대로 잰다.

package final class GamesTankArt: @unchecked Sendable {
    /// 그림 종류. 원시값 = Storage · 캐시 이름의 머리(맥 `TankArt.Kind` 와 같은 이름 · ART-UPLOAD.md 표).
    package enum Kind: String, CaseIterable, Sendable {
        case hullMe = "hull_me"
        case hullEnemy = "hull_en"
        case turretMe = "turret_me"
        case turretEnemy = "turret_en"
        case turretTriple = "turret_triple"
        case hullBoss = "hull_boss"
        case turretBoss = "turret_boss"
        case riderMe = "rider_me"
        case riderEnemy = "rider_en"
        case riderEnemySleep = "rider_en_sleep"
        case riderEnemyAngry = "rider_en_angry"
        case riderEnemyHappy = "rider_en_happy"
        case riderBoss = "rider_boss"
        case riderMeHurt = "rider_me_hurt"
        case shield
        case propSticky = "prop_sticky"
        case propBlocks = "prop_blocks"
        case blockSolid = "block_solid"
        case barSolidEnd = "bar_solid_end"
        case barSolidMid = "bar_solid_mid"
        case blockBreak = "block_break"
        case blockBreakCrack = "block_break_crack"
        case shardA = "shard_a"
        case shardB = "shard_b"
        case stickyFloor = "sticky_floor"
        case shellMe = "shell_me"
        case shellEnemy = "shell_en"
        case mine0 = "mine_0"
        case mine1 = "mine_1"
        case mine2 = "mine_2"
        case fxHit = "fx_hit"
        case fxBoom = "fx_boom"
        case floor

        /// 세로/가로 허용 범위(맥과 같은 표). 칸 그림과 동그란 것은 정사각형 언저리, 나머지는 넉넉히 — 잘못 올린 그림(시트 통째 등)만 거른다.
        package var aspectRange: ClosedRange<Double> {
            switch self {
            case .blockSolid, .barSolidMid, .blockBreak, .blockBreakCrack, .stickyFloor,
                 .shellMe, .shellEnemy, .mine0, .mine1, .mine2, .fxHit, .fxBoom:
                return 0.8...1.25
            case .floor: return 0.7...1.0
            default: return 0.4...2.5
            }
        }

        /// Storage · 캐시 파일 이름(`<이름>@3x.png`).
        package var fileName: String { "\(rawValue)@\(GamesTankArt.phoneScale)x.png" }
        /// 공개 버킷 `game-art` 안 경로.
        package var remotePath: String { "tank/\(fileName)" }
    }

    /// 조건부 요청 결과 → 할 일(맥 · 이슬 그림과 같은 어휘).
    package enum Outcome: Equatable, Sendable {
        case replace
        case keep
        case revert
    }

    /// 폰이 받는 배.
    package static let phoneScale = 3

    /// 앱 하나에 한 벌(화면이 읽는다). 시험은 따로 만든다(`init(cacheDirectory:readsCache:usesNetwork:)`).
    package static let shared = GamesTankArt()

    package let cacheDirectory: URL
    package let readsCache: Bool
    package let usesNetwork: Bool
    package let session: URLSession

    private let lock = NSLock()
    private var decoded: [Kind: CGImage] = [:]
    private var missing: Set<Kind> = []
    private var refreshStarted = false
    private var refreshTask: Task<Void, Never>?
    /// 그림이 바뀐 횟수(관찰 값 — 판 화면이 다시 그린다).
    package let revision = GamesTankArtRevision()

    /// - Parameters:
    ///   - readsCache: 디스크 캐시를 읽는가(앱 = 참 · 시험 기본 = 거짓 — 시험은 따로 저장소를 만들 때 참으로 준다).
    ///   - usesNetwork: 첫 조회 때 조건부 요청을 여는가(앱 = 참 · 시험 = 거짓).
    /// 주입 폴더(시험 · 렌더 — `CHECK_TANK_ART_DIR`). 있으면 캐시 · 받기 대신 여기서 `<이름>@3x.png` → `<이름>.png` 순으로 읽는다.
    package let injectedDirectory: URL?

    /// 시험 · 렌더 주입 환경 변수(맥과 같은 이름).
    package static let testDirectoryVariable = "CHECK_TANK_ART_DIR"

    /// 환경 변수가 가리키는 폴더(없으면 nil).
    package static func injectedDirectoryFromEnvironment(_ environment: [String: String] = ProcessInfo.processInfo.environment) -> URL? {
        guard let path = environment[testDirectoryVariable], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    /// 주입 폴더의 그림 한 장(`<이름>@3x.png` 먼저, 없으면 `<이름>.png`).
    package static func injectedData(_ kind: Kind, in directory: URL) -> Data? {
        (try? Data(contentsOf: directory.appendingPathComponent(kind.fileName)))
            ?? (try? Data(contentsOf: directory.appendingPathComponent("\(kind.rawValue).png")))
    }

    package init(injectedDirectory: URL? = GamesTankArt.injectedDirectoryFromEnvironment(),
                 cacheDirectory: URL = GamesTankArt.defaultCacheDirectory,
                 readsCache: Bool = !CheckPanelVisibility.isRunningTests,
                 usesNetwork: Bool = !CheckPanelVisibility.isRunningTests,
                 session: URLSession = .shared) {
        self.injectedDirectory = injectedDirectory
        self.cacheDirectory = cacheDirectory
        self.readsCache = readsCache
        self.usesNetwork = usesNetwork
        self.session = session
    }

    // MARK: 위치(순수)

    package static func remoteURL(_ kind: Kind, projectURL: URL) -> URL {
        projectURL.appendingPathComponent("storage/v1/object/public/game-art/\(kind.remotePath)")
    }

    package static var defaultCacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("check.game-art/tank", isDirectory: true)
    }

    package func cacheFile(_ kind: Kind) -> URL { cacheDirectory.appendingPathComponent(kind.fileName) }
    func metaFile(_ kind: Kind) -> URL { cacheDirectory.appendingPathComponent("\(kind.rawValue).json") }

    // MARK: 판정(순수)

    /// 받은 그림을 써도 되나 — 한 변 16px 이상 · 4096px 이하 · 세로/가로가 `aspectRange` 안.
    package static func isAcceptable(pixelWidth w: Int, pixelHeight h: Int, kind: Kind) -> Bool {
        guard w >= 16, h >= 16, w <= 4096, h <= 4096 else { return false }
        return kind.aspectRange.contains(Double(h) / Double(w))
    }

    /// PNG 바이트를 써도 되나(크기 상한 8MB).
    package static func isAcceptable(data: Data, kind: Kind) -> Bool {
        guard data.count <= 8 * 1024 * 1024, let size = pixelSize(of: data) else { return false }
        return isAcceptable(pixelWidth: size.width, pixelHeight: size.height, kind: kind)
    }

    package static func outcome(status: Int, data: Data, kind: Kind) -> Outcome {
        switch status {
        case 200: return isAcceptable(data: data, kind: kind) ? .replace : .keep
        case 404: return .revert
        case 400: return isStorageNotFound(data) ? .revert : .keep
        default: return .keep
        }
    }

    /// Storage 가 '없는 개체'라고 답했나(400 + not_found — 맥 `IsulArt.isStorageNotFound` 와 같은 판정. 그 함수는 맥 타깃에만 있어 옮겨 둔다).
    package static func isStorageNotFound(_ data: Data) -> Bool {
        let body = String(decoding: data, as: UTF8.self)
        return body.contains("\"error\":\"not_found\"") || body.contains("\"statusCode\":\"404\"")
    }

    private static func pixelSize(of data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (w, h)
    }

    package static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    // MARK: 읽기

    /// 이 그림(캐시에 있고 쓸 만하면). 없으면 nil — 그리는 쪽이 벡터로 그린다. 관찰 값(`revision`)을 읽는다.
    package func image(_ kind: Kind) -> CGImage? {
        _ = revision.count
        lock.lock()
        defer { lock.unlock() }
        if let hit = decoded[kind] { return hit }
        if missing.contains(kind) { return nil }
        let source: Data? = injectedDirectory.map { Self.injectedData(kind, in: $0) }
            ?? (readsCache ? try? Data(contentsOf: cacheFile(kind)) : nil)
        guard let data = source, Self.isAcceptable(data: data, kind: kind), let image = Self.decode(data) else {
            missing.insert(kind)
            return nil
        }
        decoded[kind] = image
        return image
    }

    /// 지금 쓸 수 있는 그림 한 벌(판 화면이 프레임마다 다시 묻지 않게 한 번에 읽는다). 없는 그림은 빠진다 — 그리는 쪽이 벡터로.
    package func sprites() -> GamesTankSprites {
        _ = revision.count
        var images: [Kind: GamesTankSprite] = [:]
        for kind in Kind.allCases {
            if let cg = image(kind) { images[kind] = GamesTankSprite(cgImage: cg) }
        }
        return GamesTankSprites(images: images)
    }

    // MARK: 받기

    package func conditionalRequest(_ kind: Kind, projectURL: URL) -> URLRequest {
        var request = URLRequest(url: Self.remoteURL(kind, projectURL: projectURL), cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: 15)
        let meta = readMeta(kind)
        let hasCache = (try? Data(contentsOf: cacheFile(kind))).map { Self.isAcceptable(data: $0, kind: kind) } ?? false
        if hasCache, let etag = meta["etag"] { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        if hasCache, let modified = meta["last_modified"] { request.setValue(modified, forHTTPHeaderField: "If-Modified-Since") }
        return request
    }

    /// 응답 하나를 받아들인다(네트워크와 떨어져 있어 시험이 바로 부른다). 반환 = 판정.
    @discardableResult
    package func absorb(kind: Kind, status: Int, data: Data, etag: String? = nil, lastModified: String? = nil) -> Outcome {
        let outcome = Self.outcome(status: status, data: data, kind: kind)
        let fm = FileManager.default
        switch outcome {
        case .keep:
            return outcome
        case .revert:
            let hadCache = fm.fileExists(atPath: cacheFile(kind).path)
            try? fm.removeItem(at: cacheFile(kind))
            try? fm.removeItem(at: metaFile(kind))
            guard hadCache else { return outcome }
        case .replace:
            try? fm.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
            do {
                try data.write(to: cacheFile(kind), options: .atomic)
            } catch {
                return .keep
            }
            var meta: [String: String] = [:]
            meta["etag"] = etag
            meta["last_modified"] = lastModified
            if let encoded = try? JSONEncoder().encode(meta) { try? encoded.write(to: metaFile(kind), options: .atomic) }
        }
        lock.lock()
        decoded[kind] = nil
        missing.remove(kind)
        lock.unlock()
        announceChange()
        return outcome
    }

    /// 관찰 값 올리기는 메인 스레드에서(받기는 떼어 낸 작업에서 끝난다 — 맥 12-07 검토와 같은 까닭).
    private func announceChange() {
        if Thread.isMainThread {
            revision.bump()
        } else {
            let revision = revision
            DispatchQueue.main.async { revision.bump() }
        }
    }

    /// 화면이 처음 뜰 때 한 번 — 그림을 차례로 조건부 요청한다. 데모 · 시험(`usesNetwork` 거짓)에서는 아무것도 안 한다.
    package func refreshIfNeeded(projectURL: URL, isDemo: Bool) {
        guard usesNetwork, !isDemo, injectedDirectory == nil else { return }
        lock.lock()
        let first = !refreshStarted
        refreshStarted = true
        lock.unlock()
        guard first else { return }
        let task = Task.detached(priority: .utility) { [self] in
            for kind in Kind.allCases { await self.refresh(kind, projectURL: projectURL) }
        }
        lock.withLock { refreshTask = task }
    }

    /// 지금 도는 받기(시험이 끝을 기다린다). 받기를 안 열었으면 nil.
    package var pendingRefresh: Task<Void, Never>? { lock.withLock { refreshTask } }

    private func refresh(_ kind: Kind, projectURL: URL) async {
        guard let (data, response) = try? await session.data(for: conditionalRequest(kind, projectURL: projectURL)),
              let http = response as? HTTPURLResponse else { return }
        absorb(kind: kind, status: http.statusCode, data: data,
               etag: http.value(forHTTPHeaderField: "ETag"), lastModified: http.value(forHTTPHeaderField: "Last-Modified"))
    }

    private func readMeta(_ kind: Kind) -> [String: String] {
        guard let data = try? Data(contentsOf: metaFile(kind)),
              let meta = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return meta
    }
}

/// 박치기 축구 그림이 바뀐 횟수 — 관찰 값(받은 그림이 바로 다음 그리기부터 서게).
@Observable
package final class GamesTankArtRevision: @unchecked Sendable {
    @ObservationIgnored private let lock = NSLock()
    @ObservationIgnored private var storedCount = 0

    package var count: Int {
        access(keyPath: \.count)
        return lock.withLock { storedCount }
    }

    package func bump() {
        withMutation(keyPath: \.count) { lock.withLock { storedCount += 1 } }
    }
}


/// 그림 한 장(그리기용 SwiftUI 그림 + 픽셀 크기 — 칸에 놓을 때 비율만 쓴다).
package struct GamesTankSprite {
    package let image: Image
    package let size: CGSize

    package init(cgImage: CGImage) {
        image = Image(decorative: cgImage, scale: 1)
        size = CGSize(width: cgImage.width, height: cgImage.height)
    }
}

/// 지금 쓸 수 있는 그림 한 벌(없는 개체는 빠짐 → 벡터).
package struct GamesTankSprites {
    package var images: [GamesTankArt.Kind: GamesTankSprite] = [:]

    package static let vector = GamesTankSprites()

    package subscript(_ kind: GamesTankArt.Kind) -> GamesTankSprite? { images[kind] }

    /// 받은 그림이 몇 장인가(진단 · 시험).
    package var loadedCount: Int { images.count }
}
