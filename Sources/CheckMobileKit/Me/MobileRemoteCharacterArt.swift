import CheckCore
import CheckMobileShared
import Foundation
import ImageIO

// 〔1.0.25 A13〕 원격 그림 캐릭터(눈사람 아잉이) 초상 받기 — 안드로이드 판 14 `RemoteCharacterArt` · `AndroidRemoteCharacterArtSource` 와 같은 규칙
// (`.claude/feature-survey-1206/android/android-v14-a13-done.md` §4). 대표 #d_W6BrVkHMZmPr "앱에 그림만 넣어 두고, 얻는 길은 행사를 정할 때 열기".
//  - 그림은 앱에 굽지 않는다(대표가 다듬을 그림). 디스크 캐시(`Caches/check.game-art/<폴더>/<표정>.png` + `.json` 메타) → 없으면 아잉 초상
//    (`AingCharacterArt.portraitImage` 가 가른다 — 빈 그림 · 물음표 · 이니셜 금지).
//  - 받기는 **그 캐릭터를 처음 그리려 할 때 실행에 한 번**(두 장). 지금은 서버가 눈사람 칸을 싣지 않아 아무도 그리지 않으므로 요청 0 —
//    앱을 켤 때마다 404 를 부르지 않는다.
//  - 조건부 요청(If-None-Match · If-Modified-Since) · 판정은 코어 `RemoteCharacterArtRules`(200 · 정사각 192px 이상만 바꿈, 404 에도 캐시를 지우지 않음).
//  - 새 그림을 받으면 `RemotePortraitSource.bump` → 판 번호가 오르고, 화면(`CharacterPortrait`)이 `revision` 을 읽어 다시 그린다.
//  - 앱 시작에 한 번 건다(`MobileAppModel.installRemoteCharacterArt` — 앱 델리게이트). 시험 · 데모 · 위젯은 걸지 않는다(망 0 → 늘 아잉).

/// 받기 한 번의 응답(시험이 가짜로 바꾼다). nil = 망 실패.
package typealias RemoteCharacterArtFetch = @Sendable (URLRequest) async -> (Data, HTTPURLResponse)?

@MainActor
@Observable
package final class MobileRemoteCharacterArt {
    package static let shared = MobileRemoteCharacterArt()

    /// 받은 그림이 바뀔 때마다 오른다(화면이 읽어 다시 그린다).
    package private(set) var revision = 0

    @ObservationIgnored private let source: RemotePortraitSource
    @ObservationIgnored private var projectURL: URL?
    @ObservationIgnored private var cacheRoot: URL?
    @ObservationIgnored private var fetch: RemoteCharacterArtFetch = MobileRemoteCharacterArt.liveFetch
    @ObservationIgnored private var started: Set<String> = []
    /// 시험이 기다리는 받기 작업(id 별).
    @ObservationIgnored package private(set) var tasks: [String: Task<Void, Never>] = [:]

    package init(source: RemotePortraitSource = .shared) {
        self.source = source
    }

    /// 앱 시작에 한 번. 캐시 자리 · 받는 곳을 걸고, '처음 그리려 함'이 오면 받기를 띄운다.
    package func install(projectURL: URL, cacheRoot: URL = MobileRemoteCharacterArt.defaultCacheRoot,
                         fetch: @escaping RemoteCharacterArtFetch = MobileRemoteCharacterArt.liveFetch) {
        self.projectURL = projectURL
        self.cacheRoot = cacheRoot
        self.fetch = fetch
        source.install(
            fileURL: { id, expression in Self.cacheFile(root: cacheRoot, id: id, pictureName: expression.rawValue) },
            demand: { [weak self] id in
                Task { @MainActor in self?.demand(id) }
            }
        )
    }

    /// 그 캐릭터를 처음 그리려 할 때 — 실행에 한 번만 받는다(원격 그림 캐릭터가 아니면 무시).
    package func demand(_ id: String) {
        guard let entry = RemoteArtCharacters.entry(id), let projectURL, let cacheRoot, !started.contains(id) else { return }
        started.insert(id)
        let fetch = fetch
        tasks[id] = Task { @MainActor [weak self] in
            var changed = false
            for name in RemoteArtCharacters.pictureNames {
                if await Self.refresh(entry, pictureName: name, projectURL: projectURL, cacheRoot: cacheRoot, fetch: fetch) { changed = true }
            }
            guard changed, let self else { return }
            self.source.bump(id)
            self.revision += 1
        }
    }

    // MARK: 받기 한 장

    /// 조건부 요청 → 판정 → 바꾸면 그림 · 메타를 쓴다. 바꿨으면 true.
    package nonisolated static func refresh(_ entry: RemoteArtCharacters.Entry, pictureName: String, projectURL: URL, cacheRoot: URL,
                                            fetch: RemoteCharacterArtFetch) async -> Bool {
        let file = cacheFile(root: cacheRoot, entry: entry, pictureName: pictureName)
        let metaFile = file.deletingPathExtension().appendingPathExtension("json")
        var request = URLRequest(url: RemoteArtCharacters.remoteURL(entry, pictureName: pictureName, projectURL: projectURL),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        let hasCache = FileManager.default.fileExists(atPath: file.path)
        let meta = readMeta(metaFile)
        if hasCache, let etag = meta["etag"] { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        if hasCache, let modified = meta["last_modified"] { request.setValue(modified, forHTTPHeaderField: "If-Modified-Since") }
        guard let (data, response) = await fetch(request) else { return false }
        let pixels = response.statusCode == 200 ? pixelSize(data) : nil
        guard RemoteCharacterArtRules.outcome(status: response.statusCode, byteCount: data.count, pixels: pixels) == .replace else { return false }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
        } catch {
            return false
        }
        var next: [String: String] = [:]
        next["etag"] = response.value(forHTTPHeaderField: "ETag")
        next["last_modified"] = response.value(forHTTPHeaderField: "Last-Modified")
        if let encoded = try? JSONEncoder().encode(next) { try? encoded.write(to: metaFile, options: .atomic) }
        return true
    }

    // MARK: 자리

    package nonisolated static var defaultCacheRoot: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
    }

    /// `<root>/check.game-art/<폴더>/<표정>.png`.
    package nonisolated static func cacheFile(root: URL, entry: RemoteArtCharacters.Entry, pictureName: String) -> URL {
        root.appendingPathComponent(RemoteArtCharacters.cacheFolderPath(entry), isDirectory: true)
            .appendingPathComponent("\(pictureName).png")
    }

    nonisolated static func cacheFile(root: URL, id: String, pictureName: String) -> URL? {
        RemoteArtCharacters.entry(id).map { cacheFile(root: root, entry: $0, pictureName: pictureName) }
    }

    nonisolated static func pixelSize(_ data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return (image.width, image.height)
    }

    nonisolated static func readMeta(_ url: URL) -> [String: String] {
        guard let data = try? Data(contentsOf: url),
              let meta = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return meta
    }

    package nonisolated static let liveFetch: RemoteCharacterArtFetch = { request in
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return nil }
        return (data, http)
    }
}

public extension MobileAppModel {
    /// 앱 델리게이트가 didFinishLaunching 에서 한 번 — 원격 그림 캐릭터(눈사람) 받기를 건다. 데모는 걸지 않는다(렌더 · 데모가 운영을 부르면 안 된다).
    func installRemoteCharacterArt() {
        guard !context.isDemo else { return }
        MobileRemoteCharacterArt.shared.install(projectURL: context.service.projectURL)
    }
}
