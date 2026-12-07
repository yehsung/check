import CoreGraphics
import Foundation
import ImageIO

// MARK: - 그룹 사진 만들기 (CheckCore 커밋 B · 그룹 사진 계약 §2-1 · 아이폰 인계 B3-4)
//
// 384×384 JPEG · 480KB 이하 · 메타데이터 없음 · 투명과 여백은 흰 바탕. 몸통은 `ImageDownscale`(아바타 · 메시지 사진과 같은 처방).
//  · `workingImage(from:)`: ImageIO 썸네일(최장변 2048 · EXIF 방향 적용 · 원본 해상도 비트맵을 거치지 않음).
//  · `render(_:crop:)`: 흰 바탕 384 문맥에 `crop`(작업 그림 픽셀 · 위 · 왼쪽 원점 — `GroupPhotoCrop.cropRect`)을 그린다.
//    CG 는 아래 · 왼쪽 원점이라 y 를 뒤집는다. 품질 0.85 → 0.80 → 0.75 → 0.70 차례로 `maxBytes` 이하인 첫 결과. 넷 다 넘으면 nil.

package enum GroupPhotoRenderer {
    package static let workingMaxPixel = 2048
    /// 결과 한 변(px) — 계약이 고정했다(작은 원본은 키워진다).
    package static let outputPixel = 384
    /// 만들기 상한(480KB). 버킷 한도(`SupabaseWorkService.teamPhotoUploadMaxBytes` 512KB)보다 작다.
    package static let maxBytes = 491_520
    package static let qualities: [CGFloat] = [0.85, 0.80, 0.75, 0.70]

    /// 고른 파일의 바이트 → 작업 그림(방향 바로잡음 · 최장변 2048). 그림이 아니면 nil.
    package static func workingImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return ImageDownscale.thumbnail(from: source, maxPixelSize: workingMaxPixel)
    }

    /// 작업 그림 + 자른 자리 → 올릴 JPEG. 만들 수 없거나 품질 넷 다 `maxBytes` 를 넘으면 nil.
    package static func render(_ image: CGImage, crop: CGRect, maxBytes: Int = maxBytes) -> Data? {
        guard let canvas = canvas(image, crop: crop) else { return nil }
        for quality in qualities {
            if let data = ImageDownscale.jpegData(canvas, quality: quality), data.count <= maxBytes { return data }
        }
        return nil
    }

    /// 384 흰 바탕에 자른 자리를 그린 그림(JPEG 전). 시험이 픽셀을 본다.
    package static func canvas(_ image: CGImage, crop: CGRect) -> CGImage? {
        guard crop.width > 0, crop.width.isFinite, crop.minX.isFinite, crop.minY.isFinite else { return nil }
        let side = outputPixel
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        let full = CGFloat(side)
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: full, height: full))
        context.interpolationQuality = .high
        let ratio = full / crop.width
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        context.draw(image, in: CGRect(x: -crop.minX * ratio, y: full - (height - crop.minY) * ratio,
                                       width: width * ratio, height: height * ratio))
        return context.makeImage()
    }
}
