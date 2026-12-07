import AppKit
import CheckCore
import Foundation
import ImageIO
import Observation
import os

// MARK: - 아잉 탱크 그림 저장소 (12-07 — '굽지 않기', 박치기 축구 `BumpSoccerArt` 와 같은 길)
//
// 말랑 점토 스프라이트(설계서 v0.2 §2 · §3 이름 표)는 대표가 다시 고를 그림이다(메모리 assets-users-iterate-must-not-be-baked-in).
// 그래서 **앱 번들에 넣지 않는다**:
//   1) 디스크 캐시(`Caches/check.game-art/tank/<이름>@2x.png`) — 운영 Storage 공개 버킷 `game-art` 의 `tank/<이름>@2x.png` 에서 받은 것.
//   2) 없으면 **벡터 폴백**(그리는 쪽 `TankDrawing` 이 그림 대신 v0.2 §2 색 · 모양으로 그린다 — 번들 그림 0장).
// 조건부 요청(ETag · Last-Modified) — 200 = 바꿈(검사 통과 때만) · 304 = 그대로 · 없는 개체(404 · 400+not_found) = 캐시 지우고 벡터로 ·
// 그 밖(5xx · 끊김 · 못 쓰는 그림) = 그대로. 언제 받나: 탱크 판을 처음 그릴 때 프로세스당 한 번(창을 안 여는 실행은 네트워크 0).
// 시험 중엔 디스크 캐시도 네트워크도 타지 않는다(`CheckPanelVisibility.isRunningTests`) — 시험 · 렌더는 `testOverride` 로
// **로컬 폴더를 주입**한다(`CHECK_TANK_ART_DIR` — 파일 이름 `<이름>@2x.png` 또는 `<이름>.png`). 운영 Storage 에 올리는 일은
// 이 앱의 일이 아니다(올릴 목록은 `.claude/minigames-1206/tank/ART-UPLOAD.md`).
final class TankArt: @unchecked Sendable {
    private static let logger = Logger(subsystem: "kingcheck", category: "tank.art")

    /// 그림 이름(설계서 v0.2 §3 표 그대로 — 그림 갈래가 이 이름으로 낸다). 원시값 = Storage · 캐시 이름의 머리.
    enum Kind: String, CaseIterable, Sendable {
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

        /// 맥 판에서 그려지는 긴 변(칸 단위 — 맥 칸 34pt). 올릴 그림 크기(@2x · @3x)의 근거다(ART-UPLOAD.md 표).
        var drawCells: Double {
            switch self {
            case .hullMe, .hullEnemy: return 1.0
            case .hullBoss, .turretBoss: return 1.33
            case .turretMe, .turretEnemy, .turretTriple: return 1.0
            case .riderMe, .riderEnemy, .riderEnemySleep, .riderEnemyAngry, .riderEnemyHappy, .riderMeHurt: return 0.56
            case .riderBoss: return 0.8
            case .shield: return 0.7
            case .propSticky, .propBlocks: return 0.4
            case .blockSolid, .barSolidEnd, .barSolidMid, .blockBreak, .blockBreakCrack, .stickyFloor: return 1.0
            case .shardA, .shardB: return 0.3
            case .shellMe, .shellEnemy: return 0.34
            case .mine0, .mine1, .mine2: return 0.66
            case .fxHit: return 1.0
            case .fxBoom: return 2.9
            case .floor: return 13
            }
        }

        /// 세로/가로 허용 범위. 칸 그림(블록 · 바닥 · 끈끈이)과 동그란 것(포탄 · 지뢰 · 효과)은 정사각형 언저리, 나머지는 넉넉히 —
        /// 그림 갈래가 아직 자르지 않아 정확한 비를 모른다(잘못 올린 그림 — 시트 통째 등 — 만 거른다).
        var aspectRange: ClosedRange<Double> {
            switch self {
            case .blockSolid, .barSolidMid, .blockBreak, .blockBreakCrack, .stickyFloor,
                 .shellMe, .shellEnemy, .mine0, .mine1, .mine2, .fxHit, .fxBoom:
                return 0.8...1.25
            case .floor: return 0.7...1.0
            default: return 0.4...2.5
            }
        }

        /// Storage · 캐시 파일 이름(`<이름>@<배>x.png`). 맥은 2.
        func fileName(scale: Int = TankArt.macScale) -> String { "\(rawValue)@\(scale)x.png" }
        /// 공개 버킷 `game-art` 안 경로.
        func remotePath(scale: Int = TankArt.macScale) -> String { "tank/\(fileName(scale: scale))" }
    }

    enum Outcome: Equatable, Sendable {
        case replace
        case keep
        case revert
    }

    static let macScale = 2
    /// 시험 · 렌더가 그림 폴더를 주입하는 환경 변수.
    static let testDirectoryVariable = "CHECK_TANK_ART_DIR"

    static let shared = TankArt()

    /// 시험 전용 갈아 끼우기(작업 지역값 — 그 시험 작업 안에서만 보인다).
    @TaskLocal static var testOverride: TankArt?

    static var current: TankArt { testOverride ?? shared }

    let cacheDirectory: URL
    let readsCache: Bool
    let usesNetwork: Bool
    let projectURL: URL
    let session: URLSession
    /// 주입 폴더(시험 · 렌더). 있으면 캐시 대신 여기서 `<이름>@2x.png` → `<이름>.png` 순으로 읽는다.
    let injectedDirectory: URL?

    private let lock = NSLock()
    private var decoded: [Kind: NSImage] = [:]
    private var missing: Set<Kind> = []
    private var refreshStarted = false
    private var refreshTask: Task<Void, Never>?
    let revision = TankArtRevision()

    init(cacheDirectory: URL = TankArt.defaultCacheDirectory,
         readsCache: Bool = !CheckPanelVisibility.isRunningTests,
         usesNetwork: Bool = !CheckPanelVisibility.isRunningTests,
         projectURL: URL = SupabaseConfig.projectURL,
         session: URLSession = .shared,
         injectedDirectory: URL? = nil) {
        self.cacheDirectory = cacheDirectory
        self.readsCache = readsCache
        self.usesNetwork = usesNetwork
        self.projectURL = projectURL
        self.session = session
        self.injectedDirectory = injectedDirectory
    }

    /// 시험 · 렌더용 — 폴더 하나를 그림 자리로 쓴다(네트워크 · 디스크 캐시 없음).
    static func injected(_ directory: URL) -> TankArt {
        TankArt(cacheDirectory: directory, readsCache: false, usesNetwork: false, injectedDirectory: directory)
    }

    /// 환경 변수 `CHECK_TANK_ART_DIR` 이 가리키는 폴더(없으면 nil).
    static func injectedFromEnvironment(_ environment: [String: String] = ProcessInfo.processInfo.environment) -> TankArt? {
        guard let path = environment[testDirectoryVariable], !path.isEmpty else { return nil }
        return injected(URL(fileURLWithPath: path, isDirectory: true))
    }

    // MARK: 위치(순수)

    func remoteURL(_ kind: Kind) -> URL {
        projectURL.appendingPathComponent("storage/v1/object/public/game-art/\(kind.remotePath())")
    }

    static var defaultCacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("check.game-art/tank", isDirectory: true)
    }

    func cacheFile(_ kind: Kind) -> URL { cacheDirectory.appendingPathComponent(kind.fileName()) }
    func metaFile(_ kind: Kind) -> URL { cacheDirectory.appendingPathComponent("\(kind.rawValue).json") }

    // MARK: 판정(순수)

    static func isAcceptable(pixelWidth w: Int, pixelHeight h: Int, kind: Kind) -> Bool {
        guard w >= 16, h >= 16, w <= 4096, h <= 4096 else { return false }
        return kind.aspectRange.contains(Double(h) / Double(w))
    }

    static func isAcceptable(data: Data, kind: Kind) -> Bool {
        guard data.count <= 8 * 1024 * 1024, let size = pixelSize(of: data) else { return false }
        return isAcceptable(pixelWidth: size.width, pixelHeight: size.height, kind: kind)
    }

    static func outcome(status: Int, data: Data, kind: Kind) -> Outcome {
        switch status {
        case 200: return isAcceptable(data: data, kind: kind) ? .replace : .keep
        case 404: return .revert
        case 400: return IsulArt.isStorageNotFound(data) ? .revert : .keep
        default: return .keep
        }
    }

    private static func pixelSize(of data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (w, h)
    }

    // MARK: 읽기

    /// 이 그림(있고 쓸 만하면). 없으면 nil — 그리는 쪽이 벡터로 그린다. 처음 부르면 받기를 연다.
    func image(_ kind: Kind) -> NSImage? {
        _ = revision.count
        defer { refreshIfNeeded() }
        lock.lock()
        defer { lock.unlock() }
        if let hit = decoded[kind] { return hit }
        if missing.contains(kind) { return nil }
        guard let data = readData(kind), Self.isAcceptable(data: data, kind: kind), let image = NSImage(data: data) else {
            missing.insert(kind)
            return nil
        }
        decoded[kind] = image
        return image
    }

    private func readData(_ kind: Kind) -> Data? {
        if let dir = injectedDirectory {
            return (try? Data(contentsOf: dir.appendingPathComponent(kind.fileName())))
                ?? (try? Data(contentsOf: dir.appendingPathComponent("\(kind.rawValue).png")))
        }
        guard readsCache else { return nil }
        return try? Data(contentsOf: cacheFile(kind))
    }

    /// 지금 쓸 수 있는 그림 한 벌(판 화면이 프레임마다 다시 묻지 않게 한 번에 읽는다).
    func sprites() -> TankSprites {
        _ = revision.count
        var table: [Kind: NSImage] = [:]
        for kind in Kind.allCases { if let image = image(kind) { table[kind] = image } }
        return TankSprites(images: table)
    }

    // MARK: 받기

    func conditionalRequest(_ kind: Kind) -> URLRequest {
        var request = URLRequest(url: remoteURL(kind), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        let meta = readMeta(kind)
        let hasCache = (try? Data(contentsOf: cacheFile(kind))).map { Self.isAcceptable(data: $0, kind: kind) } ?? false
        if hasCache, let etag = meta["etag"] { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        if hasCache, let modified = meta["last_modified"] { request.setValue(modified, forHTTPHeaderField: "If-Modified-Since") }
        return request
    }

    /// 응답 하나를 받아들인다(네트워크와 떨어져 있어 시험이 바로 부른다). 반환 = 판정.
    @discardableResult
    func absorb(kind: Kind, status: Int, data: Data, etag: String? = nil, lastModified: String? = nil) -> Outcome {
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
                Self.logger.error("tank art: 캐시를 못 썼다 \(kind.rawValue, privacy: .public)")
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

    private func announceChange() {
        if Thread.isMainThread {
            revision.bump()
        } else {
            let revision = revision
            DispatchQueue.main.async { revision.bump() }
        }
    }

    /// 프로세스당 한 번 — 그림을 차례로 조건부 요청한다. 시험 중엔(`usesNetwork` 거짓) 아무것도 안 한다.
    func refreshIfNeeded() {
        guard usesNetwork else { return }
        lock.lock()
        let first = !refreshStarted
        refreshStarted = true
        lock.unlock()
        guard first else { return }
        let task = Task.detached(priority: .utility) { [self] in
            for kind in Kind.allCases { await self.refresh(kind) }
        }
        lock.withLock { refreshTask = task }
    }

    var pendingRefresh: Task<Void, Never>? { lock.withLock { refreshTask } }

    private func refresh(_ kind: Kind) async {
        guard let (data, response) = try? await session.data(for: conditionalRequest(kind)),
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

/// 탱크 그림이 바뀐 횟수 — 관찰 값(받은 그림이 바로 다음 그리기부터 서게).
@Observable
final class TankArtRevision: @unchecked Sendable {
    @ObservationIgnored private let lock = NSLock()
    @ObservationIgnored private var storedCount = 0

    var count: Int {
        access(keyPath: \.count)
        return lock.withLock { storedCount }
    }

    func bump() {
        withMutation(keyPath: \.count) { lock.withLock { storedCount += 1 } }
    }
}

/// 판 한 장을 그릴 그림 한 벌. 없는 칸은 벡터로 그린다.
struct TankSprites {
    var images: [TankArt.Kind: NSImage] = [:]

    static let vector = TankSprites()

    subscript(_ kind: TankArt.Kind) -> NSImage? { images[kind] }

    /// 받은 그림이 몇 장인가(진단 · 시험).
    var loadedCount: Int { images.count }
}
