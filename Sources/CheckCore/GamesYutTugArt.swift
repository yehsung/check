import CoreGraphics
import Foundation
import ImageIO
import Observation
import SwiftUI

// MARK: - 아잉 윷놀이 · 줄다리기 새 화면 그림 저장소(디자인 확정 #d_GyLV4nDDYMBE · 12-11 — 탱크 그림 `GamesTankArt` 와 같은 꼴 · '굽지 않기')
//
// 원목 말판 · 말 · 윷가락 · 줄다리기 아잉이 · 밧줄 · 리본 · 마루는 대표가 다시 고를 그림이다(메모리 assets-users-iterate-must-not-be-baked-in) —
// **앱 번들에 넣지 않는다**:
//   1) 디스크 캐시(`Caches/check.game-art/yut-tug/<게임>_<이름>.webp`) — 운영 Storage 공개 버킷 `game-art` 의 `<게임>/<이름>.webp` 에서 받은 것.
//   2) 없으면 **벡터 폴백**(그리는 쪽이 도형으로 — 번들 그림 0장).
// 조건부 요청(ETag · Last-Modified) — 200 = 바꿈(검사 통과 때만) · 304 = 그대로 · 없는 개체(404 · 400+not_found) = 캐시 지우고 벡터로 ·
// 그 밖 = 그대로. 언제 받나: 윷 · 줄다리기 화면이 처음 뜰 때 프로세스당 한 번. **데모 · 시험에서는 받지 않는다.**
// 시험 · 렌더는 `CHECK_YUTTUG_ART_DIR=<폴더>`(파일 `<게임>_<이름>.webp` 또는 `.png`)로 **로컬 파일을 주입**한다.
// 원본: `~/.claude/projects/-Users-yesung-check/yut/design-1211/art/cut/{A,A2,A4}/` · 올리기(운영 쓰기)는 출시 결재 때.
// UIKit 을 쓰지 않는다(CGImage · ImageIO 뿐) — macOS `swift test` 가 판정 · 흡수 · 주입 읽기를 그대로 잰다.

package final class GamesYutTugArt: @unchecked Sendable {
    /// 그림 종류. `game` · `name` = Storage 경로 `<game>/<name>.webp`.
    package enum Kind: String, CaseIterable, Sendable {
        case yutBoard = "yut/board"
        case yutPieceMe = "yut/piece_me"
        case yutPieceBot = "yut/piece_bot"
        /// 윷가락 돌기 시트 — 400×112 칸 16 개를 세로로(0 = 등 위 · 8 = 배 위). stickBack = 빽도 가락(배 한가운데 '빽').
        case yutStick = "yut/stick_n"
        case yutStickBack = "yut/stick_x"
        case tugMe = "tug/tug_me"
        case tugBot = "tug/tug_bot"
        /// 밧줄 한 마디(가로로 이어 붙인다).
        case tugRope = "tug/rope"
        case tugRibbon = "tug/ribbon"
        case tugFloor = "tug/floor"
        case tugCheer = "tug/cheer"
        /// 〔새 로비 12-11 #d_SsvLtxgNl7Wz〕 로비 그림 띠 — 폰 게임 칸 그림과 같은 자리(`game-art/hub/<게임>.webp` · 정사각).
        /// 폰은 칸 그림 저장소(`GamesHubRemoteArt` · 앱 안 그림)가 따로 있다 — 맥 창은 이 두 장만 여기서 받는다.
        case hubYut = "hub/yut"
        case hubTug = "hub/tug"

        /// 세로/가로 허용 범위 — 잘못 올린 그림(시트 통째 · 엉뚱한 비율)만 거른다.
        package var aspectRange: ClosedRange<Double> {
            switch self {
            case .yutBoard, .yutPieceMe, .yutPieceBot, .tugMe, .tugBot, .tugRibbon, .tugCheer, .hubYut, .hubTug: return 0.7...1.4
            case .yutStick, .yutStickBack: return 3.5...5.0
            case .tugFloor: return 0.2...0.6
            case .tugRope: return 0.2...0.8
            }
        }

        /// 윷가락 시트의 칸 수.
        package static let stickFrames = 16

        package var game: String { String(rawValue.split(separator: "/")[0]) }
        package var name: String { String(rawValue.split(separator: "/")[1]) }
        /// 캐시 · 주입 파일 머리(`yut_board`).
        package var cacheStem: String { "\(game)_\(name)" }
        /// 캐시 · 주입 파일 이름.
        package var fileName: String { "\(cacheStem).webp" }
        /// 공개 버킷 `game-art` 안 경로.
        package var remotePath: String { "\(rawValue).webp" }
    }

    /// 조건부 요청 결과 → 할 일(맥 · 이슬 그림과 같은 어휘).
    package enum Outcome: Equatable, Sendable {
        case replace
        case keep
        case revert
    }

    /// 앱 하나에 한 벌(화면이 읽는다). 시험은 따로 만든다(`init(cacheDirectory:readsCache:usesNetwork:)`).
    package static let shared = GamesYutTugArt()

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
    package let revision = GamesYutTugArtRevision()

    /// - Parameters:
    ///   - readsCache: 디스크 캐시를 읽는가(앱 = 참 · 시험 기본 = 거짓 — 시험은 따로 저장소를 만들 때 참으로 준다).
    ///   - usesNetwork: 첫 조회 때 조건부 요청을 여는가(앱 = 참 · 시험 = 거짓).
    /// 주입 폴더(시험 · 렌더 — `CHECK_YUTTUG_ART_DIR`). 있으면 캐시 · 받기 대신 여기서 `<게임>_<이름>.webp` → `.png` 순으로 읽는다.
    package let injectedDirectory: URL?

    /// 시험 · 렌더 주입 환경 변수(맥과 같은 이름).
    package static let testDirectoryVariable = "CHECK_YUTTUG_ART_DIR"

    /// 환경 변수가 가리키는 폴더(없으면 nil).
    package static func injectedDirectoryFromEnvironment(_ environment: [String: String] = ProcessInfo.processInfo.environment) -> URL? {
        guard let path = environment[testDirectoryVariable], !path.isEmpty else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    /// 주입 폴더의 그림 한 장(`<이름>.webp` 먼저, 없으면 `<이름>.png`).
    package static func injectedData(_ kind: Kind, in directory: URL) -> Data? {
        (try? Data(contentsOf: directory.appendingPathComponent(kind.fileName)))
            ?? (try? Data(contentsOf: directory.appendingPathComponent("\(kind.cacheStem).png")))
    }

    package init(injectedDirectory: URL? = GamesYutTugArt.injectedDirectoryFromEnvironment(),
                 cacheDirectory: URL = GamesYutTugArt.defaultCacheDirectory,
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
        return base.appendingPathComponent("check.game-art/yut-tug", isDirectory: true)
    }

    package func cacheFile(_ kind: Kind) -> URL { cacheDirectory.appendingPathComponent(kind.fileName) }
    func metaFile(_ kind: Kind) -> URL { cacheDirectory.appendingPathComponent("\(kind.cacheStem).json") }

    // MARK: 판정(순수)

    /// 받은 그림을 써도 되나 — 한 변 16px 이상 · 4096px 이하 · 세로/가로가 `aspectRange` 안.
    package static func isAcceptable(pixelWidth w: Int, pixelHeight h: Int, kind: Kind) -> Bool {
        guard w >= 16, h >= 16, w <= 4096, h <= 4096 else { return false }
        return kind.aspectRange.contains(Double(h) / Double(w))
    }

    /// 그림 바이트(webp · png)를 써도 되나(크기 상한 8MB).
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
    package func sprites() -> GamesYutTugSprites {
        _ = revision.count
        var images: [Kind: GamesYutTugSprite] = [:]
        for kind in Kind.allCases {
            if let cg = image(kind) { images[kind] = GamesYutTugSprite(cgImage: cg) }
        }
        return GamesYutTugSprites(images: images)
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

/// 윷 · 줄다리기 그림이 바뀐 횟수 — 관찰 값(받은 그림이 바로 다음 그리기부터 서게).
@Observable
package final class GamesYutTugArtRevision: @unchecked Sendable {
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

/// 그림 한 장(그리기용 SwiftUI 그림 + CGImage · 픽셀 크기).
package struct GamesYutTugSprite {
    package let image: Image
    package let cgImage: CGImage
    package let size: CGSize

    /// 세로 시트면 미리 잘라 둔 칸(윷가락 돌기 — 그릴 때마다 자르지 않는다).
    package let sheetFrames: [Image]

    package init(cgImage: CGImage) {
        self.cgImage = cgImage
        image = Image(decorative: cgImage, scale: 1)
        size = CGSize(width: cgImage.width, height: cgImage.height)
        let n = GamesYutTugArt.Kind.stickFrames
        if cgImage.height >= cgImage.width * 3, cgImage.height / n > 0 {
            let h = cgImage.height / n
            sheetFrames = (0..<n).compactMap { i in
                cgImage.cropping(to: CGRect(x: 0, y: i * h, width: cgImage.width, height: h)).map { Image(decorative: $0, scale: 1) }
            }
        } else {
            sheetFrames = []
        }
    }

    /// 세로 시트의 한 칸(윷가락 돌기 — `frame` 0 … frames−1, 넘치면 돌려 맞춘다).
    package func frame(_ frame: Int, of frames: Int) -> Image? {
        if sheetFrames.count == frames { return sheetFrames[((frame % frames) + frames) % frames] }
        let h = cgImage.height / max(1, frames)
        let index = ((frame % frames) + frames) % frames
        guard h > 0, let cut = cgImage.cropping(to: CGRect(x: 0, y: index * h, width: cgImage.width, height: h)) else { return nil }
        return Image(decorative: cut, scale: 1)
    }
}

/// 지금 쓸 수 있는 그림 한 벌(없는 개체는 빠짐 → 벡터).
package struct GamesYutTugSprites {
    package var images: [GamesYutTugArt.Kind: GamesYutTugSprite] = [:]

    package static let vector = GamesYutTugSprites()

    package subscript(_ kind: GamesYutTugArt.Kind) -> GamesYutTugSprite? { images[kind] }

    /// 받은 그림이 몇 장인가(진단 · 시험).
    package var loadedCount: Int { images.count }
}
