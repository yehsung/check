import AppKit
import CheckCore
import Foundation
import ImageIO
import os

// MARK: - 눈사람 아잉이 초상 저장소 (A13 — 원격 그림 캐릭터 · 번들에 그림이 없다)
//
// 정본 `.claude/feature-survey-1206/android/android-v14-a13-done.md` §4 · 맥 본보기 `PeperoArt`(조건부 요청 · 캐시 · 초상 캐시 비우기 · 관찰 값).
// 빼빼로와 다른 점 셋:
//   1) 번들 폴백이 **없다** — 받기 전 · 404 · 실패면 **아잉 기본 초상**(같은 표정)이다(빈 그림 · 물음표 · 이니셜 금지).
//   2) **404 에도 캐시를 지우지 않는다**(공용 `RemoteCharacterArtRules` — 받아 둔 눈사람이 아잉으로 돌아가지 않게).
//   3) 받기는 **눈사람을 처음 그리려 할 때** 프로세스에 한 번(`portraitURL(_:)` 첫 조회가 연다). 지금은 서버가 눈사람 칸을 싣지 않아 아무도
//      그리지 않으므로 요청 0 이다 — 그래서 '아는 캐릭터' 훑기(`AppUserAvatarArt.knownIDs`) · 그릴 수 있는 목록(`drawableCharacterIDs`)은
//      이 저장소를 묻지 않는다(묻는 순간 앱을 켤 때마다 404 를 부른다).
// 캐시 자리 `Caches/check.game-art/snowman/{neutral,negative}.png` + `<이름>.json`(ETag · Last-Modified · 거절한 ETag).
// 시험 중엔 디스크 캐시도 네트워크도 타지 않는다(`CheckPanelVisibility.isRunningTests` — 늘 아잉 초상).
// 운영 Storage 에 그림을 올리는 일은 행사를 정할 때다(운영 쓰기 — 대표 결재). 올리기 전까지 받기는 404 이고 아잉 초상이 선다.
final class SnowmanArt: @unchecked Sendable {
    private static let logger = Logger(subsystem: "kingcheck", category: "character")

    /// 그림 종류 = 표정(공용 `RemoteArtCharacters.pictureNames` 와 같은 이름).
    enum Kind: String, CaseIterable, Sendable {
        case neutral, negative

        var fileName: String { "\(rawValue).png" }

        init(mood: CheckMascotAssets.Mood) {
            self = mood == .neutral ? .neutral : .negative
        }
    }

    typealias Outcome = RemoteCharacterArtRules.Outcome

    /// 그림이 바뀌었다(새 초상을 받음) — 메인에서 보낸다.
    static let didChange = Notification.Name("check.snowmanArt.didChange")

    static let shared = SnowmanArt()

    /// 시험 전용 갈아 끼우기(작업 지역값 — 그 시험 작업 안에서만 보인다).
    @TaskLocal static var testOverride: SnowmanArt?

    /// 초상 조회가 타는 저장소 — 앱은 언제나 `shared`, 시험은 `testOverride` 로 따로 저장소(임시 캐시 폴더)를 끼운다.
    static var current: SnowmanArt { testOverride ?? shared }

    let cacheDirectory: URL
    let readsCache: Bool
    let usesNetwork: Bool
    private let fallbackURL: @Sendable (Kind) -> URL?

    private let lock = NSLock()
    private var resolved: [Kind: URL] = [:]
    private var refreshStarted = false
    /// 처음 그리려 한 적이 있나(받기를 여는 조회가 왔나 — 네트워크를 안 타는 시험에서도 센다). 시험이 '훑기는 받기를 열지 않는다'를 잰다.
    var drawRequested: Bool { lock.withLock { storedDrawRequested } }
    private var storedDrawRequested = false

    init(cacheDirectory: URL = SnowmanArt.defaultCacheDirectory,
         readsCache: Bool = !CheckPanelVisibility.isRunningTests,
         usesNetwork: Bool = !CheckPanelVisibility.isRunningTests,
         fallbackURL: @escaping @Sendable (Kind) -> URL? = SnowmanArt.aingPortraitURL) {
        self.cacheDirectory = cacheDirectory
        self.readsCache = readsCache
        self.usesNetwork = usesNetwork
        self.fallbackURL = fallbackURL
    }

    // MARK: 위치(순수)

    static func remoteURL(_ kind: Kind) -> URL {
        RemoteArtCharacters.remoteURL(RemoteArtCharacters.snowman, pictureName: kind.rawValue, projectURL: SupabaseConfig.projectURL)
    }

    static var defaultCacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent(RemoteArtCharacters.cacheFolderPath(RemoteArtCharacters.snowman), isDirectory: true)
    }

    /// 아잉 기본 초상(같은 표정) — 받기 전 · 404 · 실패 때의 그림.
    @Sendable static func aingPortraitURL(_ kind: Kind) -> URL? {
        CheckMascotAssets.url(for: kind == .neutral ? .neutral : .negative)
    }

    func cacheFile(_ kind: Kind) -> URL {
        cacheDirectory.appendingPathComponent(kind.fileName)
    }

    func metaFile(_ kind: Kind) -> URL {
        cacheDirectory.appendingPathComponent("\(kind.rawValue).json")
    }

    // MARK: 판정(순수)

    /// 그림 바이트의 화소 크기(못 읽으면 nil).
    static func pixelSize(_ data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (w, h)
    }

    /// 캐시에 둔 그림을 써도 되나 — 받을 때와 같은 규칙(1바이트~4MiB · 읽히는 그림 · 정사각 · 192px 이상).
    static func isUsable(_ data: Data) -> Bool {
        RemoteCharacterArtRules.outcome(status: 200, byteCount: data.count, pixels: pixelSize(data)) == .replace
    }

    // MARK: 읽기(어느 스레드든)

    /// 초상 파일 — 쓸 만한 디스크 캐시가 있으면 그것, 아니면 **아잉 기본 초상**. 처음 부르면 받기를 연다(`refreshIfNeeded`).
    /// 메뉴바 · 헤더 · 카드 · 남의 아바타 · 상점 칸이 `CharacterCatalog.portraitURL` 로 탄다.
    func portraitURL(_ mood: CheckMascotAssets.Mood) -> URL? {
        let kind = Kind(mood: mood)
        defer { refreshIfNeeded() }
        lock.lock()
        defer { lock.unlock() }
        storedDrawRequested = true
        if let hit = resolved[kind] { return hit }
        if readsCache {
            let file = cacheFile(kind)
            if let data = try? Data(contentsOf: file), Self.isUsable(data) {
                resolved[kind] = file
                return file
            }
        }
        // 아잉 폴백은 기억하지 않는다 — 받은 캐시가 생기면 다음 조회가 그것을 고른다(받기가 `resolved` 를 비우기도 한다).
        return fallbackURL(kind)
    }

    // MARK: 받기

    /// 조건부 요청(**쓸 만한** 캐시가 있을 때만 If-None-Match · If-Modified-Since — 없거나 못 쓰는 캐시에 달면 304 를 받아 아잉에 갇힌다).
    /// 거절한 그림의 ETag 도 단다(빼빼로와 같은 수리 — 못 쓰는 그림을 매 실행 다시 받지 않게).
    func conditionalRequest(_ kind: Kind) -> URLRequest {
        var request = URLRequest(url: Self.remoteURL(kind), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        let meta = readMeta(kind)
        let hasCache = (try? Data(contentsOf: cacheFile(kind))).map(Self.isUsable) ?? false
        let tags = [hasCache ? meta["etag"] : nil, meta["rejected_etag"]].compactMap { $0 }
        if !tags.isEmpty { request.setValue(tags.joined(separator: ", "), forHTTPHeaderField: "If-None-Match") }
        if hasCache, let modified = meta["last_modified"] { request.setValue(modified, forHTTPHeaderField: "If-Modified-Since") }
        return request
    }

    /// 응답 하나를 받아들인다 — 판정(`RemoteCharacterArtRules.outcome`)대로 캐시를 바꾸거나 그대로 둔다(404 · 5xx · 304 · 못 쓰는 그림 = 그대로).
    /// 네트워크와 떨어져 있어 시험이 바로 부른다. 반환 = 판정.
    @discardableResult
    func absorb(kind: Kind, status: Int, data: Data, etag: String? = nil, lastModified: String? = nil) -> Outcome {
        let outcome = RemoteCharacterArtRules.outcome(status: status, byteCount: data.count, pixels: Self.pixelSize(data))
        switch outcome {
        case .keep:
            if status == 200 {
                Self.logger.error("snowman art: 받은 \(kind.rawValue, privacy: .public) 그림을 거절했다(\(data.count, privacy: .public)바이트 — 정사각 192px 이상 · 4MiB 이하가 아니다) — 그대로 둔다")
                if let etag {
                    var meta = readMeta(kind)
                    meta["rejected_etag"] = etag
                    writeMeta(meta, kind)
                }
            }
            return outcome
        case .replace:
            do {
                try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
                try data.write(to: cacheFile(kind), options: .atomic)
            } catch {
                Self.logger.error("snowman art: 캐시에 못 썼다 \(kind.rawValue, privacy: .public) — 그대로 둔다")
                return .keep
            }
            var meta: [String: String] = [:]
            if let etag { meta["etag"] = etag }
            if let lastModified { meta["last_modified"] = lastModified }
            writeMeta(meta, kind)
        }
        lock.lock()
        resolved[kind] = nil
        lock.unlock()
        Self.logger.notice("snowman art: \(kind.rawValue, privacy: .public) replaced")
        let isShared = self === SnowmanArt.current
        Task { @MainActor in
            if isShared { SnowmanArt.forgetDrawnPortraits() }
            NotificationCenter.default.post(name: Self.didChange, object: nil, userInfo: ["kind": kind.rawValue])
        }
        return outcome
    }

    /// 초상을 쥔 앱 캐시에서 눈사람 몫을 버리고(메뉴바 · 헤더 · 아바타 · 카드 · 받는 창 · 뽑기 창) 관찰 값(`SnowmanArtRevision`)을 올린다.
    @MainActor
    static func forgetDrawnPortraits() {
        let id = SnowmanAingFinish.characterID
        CheckMascotAssets.forgetCachedImages(characterID: id)
        AppUserAvatarArt.forget(characterID: id)
        CharacterCardArt.forget(characterID: id)
        CheckCakeGiftWindowView.forgetPortrait(characterID: id)
        CheckGachaWindowView.forgetPortrait(characterID: id)
        SnowmanArtRevision.shared.bump()
    }

    /// 프로세스당 한 번 — 두 그림을 차례로 조건부 요청한다. 시험 중엔(`usesNetwork` 거짓) 아무것도 안 한다.
    func refreshIfNeeded() {
        guard usesNetwork else { return }
        lock.lock()
        let first = !refreshStarted
        refreshStarted = true
        lock.unlock()
        guard first else { return }
        Task.detached(priority: .utility) { [self] in
            for kind in Kind.allCases { await self.refresh(kind) }
        }
    }

    private func refresh(_ kind: Kind) async {
        guard let (data, response) = try? await URLSession.shared.data(for: conditionalRequest(kind)),
              let http = response as? HTTPURLResponse else { return }
        absorb(kind: kind, status: http.statusCode, data: data,
               etag: http.value(forHTTPHeaderField: "ETag"), lastModified: http.value(forHTTPHeaderField: "Last-Modified"))
    }

    private func readMeta(_ kind: Kind) -> [String: String] {
        guard let data = try? Data(contentsOf: metaFile(kind)),
              let meta = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return meta
    }

    private func writeMeta(_ meta: [String: String], _ kind: Kind) {
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        if let encoded = try? JSONEncoder().encode(meta) { try? encoded.write(to: metaFile(kind), options: .atomic) }
    }
}

/// 눈사람 그림이 바뀐 횟수 — **관찰 값**(빼빼로 `PeperoArtRevision` 과 같은 틀). 초상을 쥔 캐시가 눈사람을 줄 때 이 값을 읽어 두므로, 그 초상을
/// 그린 SwiftUI 화면은 저장소가 새 초상을 받아 값을 올리면 곧바로 다시 그린다(아잉 초상 → 눈사람 초상). 어느 스레드에서 읽어도 된다.
@Observable
final class SnowmanArtRevision: @unchecked Sendable {
    static let shared = SnowmanArtRevision()

    @ObservationIgnored private let lock = NSLock()
    @ObservationIgnored private var storedCount = 0

    var count: Int {
        access(keyPath: \.count)
        return lock.withLock { storedCount }
    }

    /// 눈사람 초상을 그리는 자리가 부른다 — 눈사람이 아니면 아무것도 안 읽는다(다른 캐릭터 화면은 이 값에 묶이지 않는다).
    static func observe(characterID: String) {
        if SnowmanAingFinish.isSnowmanID(characterID) { _ = shared.count }
    }

    func bump() {
        withMutation(keyPath: \.count) { lock.withLock { storedCount += 1 } }
    }
}
