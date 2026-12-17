import CheckCore
import CoreGraphics
import Foundation
import ImageIO
import Observation

// MARK: - 아잉 박치기 축구 — 폰 그림 저장소(맥 `Sources/check/BumpSoccerArt.swift` 를 옮긴 것 · '굽지 않기')
//
// 하늘 셋 · 공 · 점수판 · 골대 · 효과 넷은 대표가 다시 고를 그림이다(메모리 assets-users-iterate-must-not-be-baked-in) — **앱 번들에 넣지 않는다**:
//   1) 디스크 캐시(`Caches/check.game-art/bump_soccer/<이름>@3x.png`) — 운영 Storage 공개 버킷에서 받은 것.
//   2) 없으면 **벡터 폴백**(그리는 쪽 `GamesSoccerPainter` 가 도형으로 그린다 — 번들 그림 0장).
// 받는 곳: `game-art/bump_soccer/<이름>@3x.png`(폰 — 맥은 같은 자리의 `@2x`). 표 · 필요 px 는 ART-UPLOAD.md.
// 조건부 요청(ETag · Last-Modified) — 200 = 바꿈(검사 통과 때만) · 304 = 그대로 · 없는 개체(404 · 400+not_found) = 캐시 지우고 벡터로 ·
// 그 밖(5xx · 끊김 · 못 쓰는 그림) = 그대로. 언제 받나: 박치기 축구 화면이 처음 뜰 때 프로세스당 한 번.
// **데모 · 시험에서는 받지 않는다**(렌더 · 데모가 운영을 부르면 안 된다). 시험은 캐시 폴더를 임시 폴더로 끼워 **로컬 파일을 주입**한다.
//
// ── 플랫폼 ────────────────────────────────────────────────────────────────────────────────
// UIKit 을 쓰지 않는다(CGImage · ImageIO 뿐) — macOS `swift test` 가 판정 · 흡수 · 캐시 읽기를 그대로 잰다.

package final class GamesSoccerArt: @unchecked Sendable {
    /// 그림 종류. 원시값 = 시안 그림 이름(`art3/final/sprites/<이름>.png`) = Storage · 캐시 이름의 머리(맥과 같은 이름).
    package enum Kind: String, CaseIterable, Sendable {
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

        package init(_ backdrop: BumpSoccerBackdrop) {
            switch backdrop {
            case .morning: self = .skyMorning
            case .dusk: self = .skyDusk
            case .night: self = .skyNight
            }
        }

        /// 시안 그림의 세로/가로(meta.json — 맥과 같은 값). 받은 그림이 이 비에서 12% 넘게 벗어나면 잘못 올린 그림으로 보고 버린다.
        package var aspect: Double {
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

        /// 판 위에 그리는 가장 큰 폭(논리 pt — 판 292×302). 올릴 그림 크기(@3x)의 근거다.
        /// 폭죽 고리는 골 연출(132)보다 결과 카드 왕관(216 — 위 띠만 보인다)이 크다.
        package var drawWidth: Double {
            switch self {
            case .skyMorning, .skyDusk, .skyNight: return 292
            case .ball: return 17
            case .board: return 124
            case .goal: return 79.3 / (240.0 / 102.0)
            case .kick: return 24
            case .pong: return 28
            case .dizzy: return 30
            case .goalBurst: return 216
            }
        }

        /// 폰에서 판 그림이 받는 가장 큰 배율 — 가장 넓은 폰(430pt)의 판 폭 398pt(= 430 − 32) ÷ 논리 292.
        package static let largestPhoneScale = 398.0 / 292.0

        /// 폰 @3x 로 또렷하려면 필요한 px(가로 · 세로 — 올림).
        package var neededPixels3x: (width: Int, height: Int) {
            let w = drawWidth * Self.largestPhoneScale * 3
            return (Int(w.rounded(.up)), Int((w * aspect).rounded(.up)))
        }

        /// Storage · 캐시 파일 이름(`<이름>@3x.png`).
        package var fileName: String { "\(rawValue)@\(GamesSoccerArt.phoneScale)x.png" }
        /// 공개 버킷 `game-art` 안 경로.
        package var remotePath: String { "bump_soccer/\(fileName)" }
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
    package static let shared = GamesSoccerArt()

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
    package let revision = GamesSoccerArtRevision()

    /// - Parameters:
    ///   - readsCache: 디스크 캐시를 읽는가(앱 = 참 · 시험 기본 = 거짓 — 시험은 따로 저장소를 만들 때 참으로 준다).
    ///   - usesNetwork: 첫 조회 때 조건부 요청을 여는가(앱 = 참 · 시험 = 거짓).
    package init(cacheDirectory: URL = GamesSoccerArt.defaultCacheDirectory,
                 readsCache: Bool = !CheckPanelVisibility.isRunningTests,
                 usesNetwork: Bool = !CheckPanelVisibility.isRunningTests,
                 session: URLSession = .shared) {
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
        return base.appendingPathComponent("check.game-art/bump_soccer", isDirectory: true)
    }

    package func cacheFile(_ kind: Kind) -> URL { cacheDirectory.appendingPathComponent(kind.fileName) }
    func metaFile(_ kind: Kind) -> URL { cacheDirectory.appendingPathComponent("\(kind.rawValue).json") }

    // MARK: 판정(순수)

    /// 받은 그림을 써도 되나 — 한 변 16px 이상 · 4096px 이하 · 세로/가로가 시안 비에서 12% 안.
    package static func isAcceptable(pixelWidth w: Int, pixelHeight h: Int, kind: Kind) -> Bool {
        guard w >= 16, h >= 16, w <= 4096, h <= 4096 else { return false }
        let ratio = Double(h) / Double(w)
        return abs(ratio / kind.aspect - 1) <= 0.12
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
        guard readsCache, let data = try? Data(contentsOf: cacheFile(kind)), Self.isAcceptable(data: data, kind: kind),
              let image = Self.decode(data) else {
            missing.insert(kind)
            return nil
        }
        decoded[kind] = image
        return image
    }

    /// 지금 쓸 수 있는 그림 한 벌(판 화면이 프레임마다 다시 묻지 않게 한 번에 읽는다).
    package func sprites(for backdrop: BumpSoccerBackdrop) -> GamesSoccerSprites {
        _ = revision.count
        return GamesSoccerSprites(sky: image(Kind(backdrop)), ball: image(.ball), board: image(.board), goal: image(.goal),
                                  kick: image(.kick), pong: image(.pong), dizzy: image(.dizzy), goalBurst: image(.goalBurst))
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
        guard usesNetwork, !isDemo else { return }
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
package final class GamesSoccerArtRevision: @unchecked Sendable {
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

// MARK: - 판 위 아잉 두 장 · 결과 이모티콘(맥 `BumpSoccerFaces` · `BumpSoccerTint` 를 CGImage 로)

/// 상대 아잉 = 같은 옆모습을 **살구 사다리**로 다시 칠한 한 장(시안 생성기 값 — 맥과 같은 표).
package enum GamesSoccerTint {
    static let ladderR: [Double] = [0.17, 0.56, 0.87, 1, 1]
    static let ladderG: [Double] = [0.09, 0.34, 0.60, 0.80, 0.95]
    static let ladderB: [Double] = [0.05, 0.17, 0.32, 0.47, 0.80]

    /// 밝기(0…1) → 살구 색(0…1).
    package static func apricot(luma: Double) -> (r: Double, g: Double, b: Double) {
        let x = min(max(luma, 0), 1) * 4
        let i = min(Int(x), 3)
        let t = x - Double(i)
        func lerp(_ table: [Double]) -> Double { table[i] + (table[i + 1] - table[i]) * t }
        return (lerp(ladderR), lerp(ladderG), lerp(ladderB))
    }

    /// 그림 한 장을 살구로 다시 칠한다(알파는 그대로). 못 읽으면 nil.
    package static func apricot(_ cg: CGImage) -> CGImage? {
        let w = cg.width, h = cg.height
        guard w > 0, h > 0, w <= 4096, h <= 4096 else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        return pixels.withUnsafeMutableBytes { raw -> CGImage? in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            let p = raw.bindMemory(to: UInt8.self)
            for k in stride(from: 0, to: w * h * 4, by: 4) {
                let a = Double(p[k + 3])
                guard a > 0 else { continue }
                let r = Double(p[k]) / a, g = Double(p[k + 1]) / a, b = Double(p[k + 2]) / a
                let c = apricot(luma: 0.299 * r + 0.587 * g + 0.114 * b)
                p[k] = UInt8(min(255, (c.r * a).rounded()))
                p[k + 1] = UInt8(min(255, (c.g * a).rounded()))
                p[k + 2] = UInt8(min(255, (c.b * a).rounded()))
            }
            return ctx.makeImage()
        }
    }
}

/// 판 위 두 장과 결과 이모티콘을 한 번 만들어 들고 있는 곳(앱 하나 = 한 벌 · 프레임마다 다시 칠하지 않는다).
/// 판 위 아잉은 미니게임 공통 옆모습(`aing-side` — 번들 PNG · 아잉 고정 · 오른쪽을 봄)이다. 없으면 그리는 쪽 벡터 아잉.
@MainActor
package enum GamesSoccerFaces {
    private static var made: GamesSoccerPlayers?

    package static func players() -> GamesSoccerPlayers {
        if let made { return made }
        let side = MobileArtNames.url(MobileArtNames.flappyAing).flatMap { try? Data(contentsOf: $0) }.flatMap(GamesSoccerArt.decode)
        var stickers: [BumpSoccerOutcome: CGImage] = [:]
        for (outcome, sticker) in [(BumpSoccerOutcome.win, AingSticker.joy), (.loss, .sad), (.draw, .surprised)] {
            if let url = AingStickerArt.url(sticker), let data = try? Data(contentsOf: url), let image = GamesSoccerArt.decode(data) {
                stickers[outcome] = image
            }
        }
        let players = GamesSoccerPlayers(me: side, opponent: side.flatMap(GamesSoccerTint.apricot), stickers: stickers)
        made = players
        return players
    }
}
