import CoreGraphics
import Foundation
import ImageIO
#if os(iOS)
import SwiftUI
import UIKit
#endif

/// 사람 프로필 사진 캐시(1.0.22 · 그룹 대화방 보내는 사람 사진 — 총괄 지시 "80명 방에서 스크롤이 느려지지 않게").
///
/// 왜 `AsyncImage` 가 아닌가: `AsyncImage` 는 푼 그림을 들고 있지 않아, 같은 사람이 줄마다 다시 나오는 대화방에서
/// 줄이 화면에 들어올 때마다 다시 받고(또는 URL 캐시에서 다시 읽고) 다시 푼다. 그동안은 대체 그림이 깜박인다.
/// 여기서는 **작게 줄여 푼 그림**(`maxPixelSize`)을 주소 열쇠로 들고, 같은 주소를 동시에 두 번 받지 않는다.
/// - 못 받은 주소는 `retryAfterSeconds` 동안 다시 묻지 않는다(깨진 주소를 스크롤마다 두드리지 않게). 그동안은 기본 그림이다.
/// - 그림 풀기는 메인 밖에서 한다(`decode` — 이미지 IO 썸네일).
@MainActor
final class MobileAvatarPhotoCache {
    // 그림은 CGImage 로 든다 — 캐시 판정(받기 · 묶기 · 실패 뒤 쉬기)을 맥 시험(swift test)에서도 재기 위해서다. 뷰만 iOS 다.
    static let shared = MobileAvatarPhotoCache()
    /// 그룹 사진(계약 group-photo-1206 §3) — 가장 큰 자리 72pt × 3배 = 216px 한 장을 36~72pt 자리가 같이 쓴다.
    /// 칸 수 120 은 추측 값(216² × 4B ≈ 182KB × 120 ≈ 22MB 상한 — 메모리가 모자라면 NSCache 가 비운다).
    static let groupPhotos = MobileAvatarPhotoCache(countLimit: 120, pixelSize: 216)

    /// 줄여 푸는 한 변(px) — 대화방 아바타 36pt × 3배 + 여유. 큰 글자에서도 흐려지지 않는다.
    nonisolated static let maxPixelSize = 160
    /// 못 받은 주소를 다시 묻기까지(초).
    nonisolated static let retryAfterSeconds: TimeInterval = 60

    private let images = NSCache<NSURL, CGImageBox>()
    private var inFlight: [URL: Task<CGImage?, Never>] = [:]
    private var failedAt: [URL: Date] = [:]
    private let session: URLSession
    private let clock: () -> Date
    /// 줄여 푸는 한 변(px). 사람 사진은 `maxPixelSize`(160), 그룹 사진은 216.
    let pixelSize: Int
    /// 시험이 센다: 실제로 내보낸 요청 수.
    private(set) var fetchCount = 0

    init(session: URLSession = .shared, countLimit: Int = 400, pixelSize: Int = MobileAvatarPhotoCache.maxPixelSize,
         clock: @escaping () -> Date = { Date() }) {
        self.session = session
        self.clock = clock
        self.pixelSize = pixelSize
        images.countLimit = countLimit
    }

    /// 이미 풀어 둔 그림(없으면 nil — 네트워크 없음). 뷰가 첫 프레임에 바로 쓴다.
    func cached(_ url: URL) -> CGImage? {
        images.object(forKey: url as NSURL)?.image
    }

    /// 받아서 줄여 푼 그림. 같은 주소가 받는 중이면 그 답을 같이 기다린다. 실패면 nil(뷰는 기본 그림).
    func load(_ url: URL) async -> CGImage? {
        if let hit = cached(url) { return hit }
        if let at = failedAt[url], clock().timeIntervalSince(at) < Self.retryAfterSeconds { return nil }
        if let running = inFlight[url] { return await running.value }
        fetchCount += 1
        let session = self.session
        let pixelSize = self.pixelSize
        let task = Task<CGImage?, Never> {
            guard let (data, response) = try? await session.data(from: url) else { return nil }
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return nil }
            return await Task.detached(priority: .utility) { Self.decode(data, maxPixelSize: pixelSize) }.value
        }
        inFlight[url] = task
        let image = await task.value
        inFlight[url] = nil
        if let image {
            images.setObject(CGImageBox(image), forKey: url as NSURL)
            failedAt[url] = nil
        } else {
            failedAt[url] = clock()
        }
        return image
    }

    /// 줄여 풀기(메인 밖). 못 풀면 nil.
    nonisolated static func decode(_ data: Data) -> CGImage? {
        decode(data, maxPixelSize: maxPixelSize)
    }

    /// 줄여 풀기 — 긴 변을 `maxPixelSize` 로(메인 밖). 못 풀면 nil.
    nonisolated static func decode(_ data: Data, maxPixelSize: Int) -> CGImage? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, options) else { return nil }
        let thumb = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumb)
    }
}

/// NSCache 는 객체만 든다.
final class CGImageBox {
    let image: CGImage
    init(_ image: CGImage) { self.image = image }
}

#if os(iOS)

/// 캐시를 거쳐 그리는 프로필 사진 — 받기 전 · 못 받으면 `fallback`(그 사람의 기본 그림).
struct MobileCachedAvatarPhoto<Fallback: View>: View {
    let url: URL
    @ViewBuilder let fallback: () -> Fallback
    /// 받은 그림(주소와 함께 — 같은 줄이 다른 사람으로 다시 쓰일 때 앞 사람 그림이 남지 않게).
    @State private var loaded: (url: URL, image: CGImage)?

    var body: some View {
        Group {
            if let image = (loaded?.url == url ? loaded?.image : nil) ?? MobileAvatarPhotoCache.shared.cached(url) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                fallback()
            }
        }
        .task(id: url) {
            guard MobileAvatarPhotoCache.shared.cached(url) == nil else { return }
            if let image = await MobileAvatarPhotoCache.shared.load(url) { loaded = (url, image) }
        }
    }
}
#endif
