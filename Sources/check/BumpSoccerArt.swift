import AppKit
import CheckCore
import Foundation
import ImageIO
import Observation
import os

// MARK: - 아잉 박치기 축구 그림 저장소 (12-06 — '굽지 않기')
//
// 하늘 셋 · 공 · 점수판 · 골대 · 효과 넷은 대표가 다시 고를 그림이다(메모리 assets-users-iterate-must-not-be-baked-in).
// 그래서 **앱 번들에 넣지 않는다** — 이슬 아잉이 그림(`IsulArt`)과 같은 길이다:
//   1) 디스크 캐시(`Caches/check.game-art/bump_soccer/<이름>@2x.png`) — 운영 Storage 공개 버킷에서 받은 것.
//   2) 없으면 **벡터 폴백**(그리는 쪽 `BumpSoccerPainter` 가 그림 대신 도형으로 그린다 — 번들 그림 0장).
// 받는 곳: `game-art/bump_soccer/<이름>@2x.png`(맥 · 레티나). 아이폰은 같은 자리의 `@3x` 를 받는다(ART-UPLOAD.md).
// 조건부 요청(ETag · Last-Modified) — 200 = 바꿈(검사 통과 때만) · 304 = 그대로 · 없는 개체(404 · 400+not_found) = 캐시 지우고 벡터로 ·
// 그 밖(5xx · 끊김 · 못 쓰는 그림) = 그대로. 언제 받나: 박치기 축구 그림을 처음 그릴 때 프로세스당 한 번(창을 안 여는 실행은 네트워크 0).
// 시험 중엔 디스크 캐시도 네트워크도 타지 않는다(`CheckPanelVisibility.isRunningTests`) — 시험은 `testOverride` 로 임시 폴더를 끼워
// **로컬 파일을 주입**한다. 운영 Storage 에 올리는 일은 이 앱의 일이 아니다(올릴 목록은 ART-UPLOAD.md).
final class BumpSoccerArt: @unchecked Sendable {
    private static let logger = Logger(subsystem: "kingcheck", category: "bump-soccer.art")

    /// 그림 종류. 원시값 = 시안 그림 이름(`art3/final/sprites/<이름>.png`) = Storage · 캐시 이름의 머리.
    enum Kind: String, CaseIterable, Sendable {
        case skyMorning = "bg_prac_easy"
        case skyDusk = "bg_prac_normal"
        case skyNight = "bg_prac_hard"
        case ball
        case board
        case goal = "goal2"
        case kick = "fx_kick2"
        case pong = "fx_pong"
        case dizzy = "fx_dizzy"
        case goalBurst = "fx_goal2"

        init(_ backdrop: BumpSoccerBackdrop) {
            switch backdrop {
            case .morning: self = .skyMorning
            case .dusk: self = .skyDusk
            case .night: self = .skyNight
            }
        }

        /// 시안 그림의 세로/가로(meta.json). 받은 그림이 이 비에서 12% 넘게 벗어나면 잘못 올린 그림으로 보고 버린다.
        var aspect: Double {
            switch self {
            case .skyMorning, .skyDusk, .skyNight: return 755.0 / 730.0
            case .ball, .goalBurst: return 1
            case .board: return 117.0 / 420.0
            case .goal: return 240.0 / 102.0
            case .kick: return 119.0 / 128.0
            case .pong: return 88.0 / 128.0
            case .dizzy: return 82.0 / 128.0
            }
        }

        /// 판 위에 그리는 크기(논리 pt — 판 292×302). 올릴 그림 크기(@2x · @3x)의 근거다.
        var drawWidth: Double {
            switch self {
            case .skyMorning, .skyDusk, .skyNight: return 292
            case .ball: return 17
            case .board: return 124
            case .goal: return 79.3 / (240.0 / 102.0)
            case .kick: return 24
            case .pong: return 28
            case .dizzy: return 30
            case .goalBurst: return 132
            }
        }

        /// Storage · 캐시 파일 이름(`<이름>@<배>x.png`). 맥은 2.
        func fileName(scale: Int = BumpSoccerArt.macScale) -> String { "\(rawValue)@\(scale)x.png" }
        /// 공개 버킷 `game-art` 안 경로.
        func remotePath(scale: Int = BumpSoccerArt.macScale) -> String { "bump_soccer/\(fileName(scale: scale))" }
    }

    /// 조건부 요청 결과 → 할 일(IsulArt 와 같은 어휘).
    enum Outcome: Equatable, Sendable {
        case replace
        case keep
        case revert
    }

    /// 맥이 받는 배(레티나).
    static let macScale = 2

    static let shared = BumpSoccerArt()

    /// 시험 전용 갈아 끼우기(작업 지역값 — 그 시험 작업 안에서만 보인다).
    @TaskLocal static var testOverride: BumpSoccerArt?

    static var current: BumpSoccerArt { testOverride ?? shared }

    let cacheDirectory: URL
    let readsCache: Bool
    let usesNetwork: Bool
    let projectURL: URL
    /// 받는 세션(앱 = `.shared` · 시험 = 스텁 프로토콜 세션 — 느린 받기 · 끊김 · 304 · 404 를 진짜 받기 길로 잰다).
    let session: URLSession

    private let lock = NSLock()
    private var decoded: [Kind: NSImage] = [:]
    private var missing: Set<Kind> = []
    private var refreshStarted = false
    private var refreshTask: Task<Void, Never>?
    /// 그림이 바뀐 횟수(관찰 값 — 판 화면이 다시 그린다).
    let revision = BumpSoccerArtRevision()

    /// - Parameters:
    ///   - readsCache: 디스크 캐시를 읽는가(앱 = 참 · 시험 기본 = 거짓 — 시험은 따로 저장소를 만들 때 참으로 준다).
    ///   - usesNetwork: 첫 조회 때 조건부 요청을 여는가(앱 = 참 · 시험 = 거짓).
    init(cacheDirectory: URL = BumpSoccerArt.defaultCacheDirectory,
         readsCache: Bool = !CheckPanelVisibility.isRunningTests,
         usesNetwork: Bool = !CheckPanelVisibility.isRunningTests,
         projectURL: URL = SupabaseConfig.projectURL,
         session: URLSession = .shared) {
        self.cacheDirectory = cacheDirectory
        self.readsCache = readsCache
        self.usesNetwork = usesNetwork
        self.projectURL = projectURL
        self.session = session
    }

    // MARK: 위치(순수)

    func remoteURL(_ kind: Kind) -> URL {
        projectURL.appendingPathComponent("storage/v1/object/public/game-art/\(kind.remotePath())")
    }

    static var defaultCacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("check.game-art/bump_soccer", isDirectory: true)
    }

    func cacheFile(_ kind: Kind) -> URL { cacheDirectory.appendingPathComponent(kind.fileName()) }
    func metaFile(_ kind: Kind) -> URL { cacheDirectory.appendingPathComponent("\(kind.rawValue).json") }

    // MARK: 판정(순수)

    /// 받은 그림을 써도 되나 — 한 변 16px 이상 · 4096px 이하 · 세로/가로가 시안 비에서 12% 안.
    static func isAcceptable(pixelWidth w: Int, pixelHeight h: Int, kind: Kind) -> Bool {
        guard w >= 16, h >= 16, w <= 4096, h <= 4096 else { return false }
        let ratio = Double(h) / Double(w)
        return abs(ratio / kind.aspect - 1) <= 0.12
    }

    /// PNG 바이트를 써도 되나(크기 상한 8MB).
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

    /// 이 그림(캐시에 있고 쓸 만하면). 없으면 nil — 그리는 쪽이 벡터로 그린다. 처음 부르면 받기를 연다.
    /// 관찰 값(`revision`)을 읽는다 — 그림을 그린 화면(머리글 · 옆 카드 공 아이콘 포함)은 받은 그림이 서면 다시 그린다(12-07 검토:
    /// 공 아이콘은 `sprites(for:)` 를 안 거쳐 첫 받기 뒤에도 프로세스 내내 벡터 공으로 남았다).
    func image(_ kind: Kind) -> NSImage? {
        _ = revision.count
        defer { refreshIfNeeded() }
        lock.lock()
        defer { lock.unlock() }
        if let hit = decoded[kind] { return hit }
        if missing.contains(kind) { return nil }
        guard readsCache, let data = try? Data(contentsOf: cacheFile(kind)), Self.isAcceptable(data: data, kind: kind),
              let image = NSImage(data: data) else {
            missing.insert(kind)
            return nil
        }
        decoded[kind] = image
        return image
    }

    /// 지금 쓸 수 있는 그림 한 벌(판 화면이 프레임마다 다시 묻지 않게 한 번에 읽는다).
    func sprites(for backdrop: BumpSoccerBackdrop) -> BumpSoccerSprites {
        _ = revision.count
        return BumpSoccerSprites(sky: image(Kind(backdrop)), ball: image(.ball), board: image(.board), goal: image(.goal),
                                 kick: image(.kick), pong: image(.pong), dizzy: image(.dizzy), goalBurst: image(.goalBurst))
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
                Self.logger.error("bump soccer art: 캐시를 못 썼다 \(kind.rawValue, privacy: .public)")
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

    /// 관찰 값 올리기는 **메인 스레드에서**(12-07 검토 — 받기는 떼어 낸 작업에서 끝나므로, 그 자리에서 올리면 SwiftUI 관찰자가 메인 밖에서
    /// 깨어난다. 이슬 그림 `IsulArt` 도 메인에서 올린다). 이미 메인이면(시험이 `absorb` 를 바로 부름) 그 자리에서.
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

    /// 지금 도는 받기(시험이 끝을 기다린다). 받기를 안 열었으면 nil.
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

/// 박치기 축구 그림이 바뀐 횟수 — 관찰 값(받은 그림이 바로 다음 그리기부터 서게).
@Observable
final class BumpSoccerArtRevision: @unchecked Sendable {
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
struct BumpSoccerSprites {
    var sky: NSImage?
    var ball: NSImage?
    var board: NSImage?
    var goal: NSImage?
    var kick: NSImage?
    var pong: NSImage?
    var dizzy: NSImage?
    var goalBurst: NSImage?

    static let vector = BumpSoccerSprites()

    /// 받은 그림이 몇 장인가(진단 · 시험).
    var loadedCount: Int {
        [sky, ball, board, goal, kick, pong, dizzy, goalBurst].filter { $0 != nil }.count
    }
}
