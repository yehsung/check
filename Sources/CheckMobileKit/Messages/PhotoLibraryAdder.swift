import CoreGraphics
import Foundation
import ImageIO
#if os(iOS)
import Photos
#endif
import UniformTypeIdentifiers

/// 〔1.0.24 · B03〕 사진 앱에 **넣기만** 한다(`.addOnly` — 보관함을 읽지 않는다 · Info.plist `NSPhotoLibraryAddUsageDescription`).
/// 처음 한 번 시스템이 묻는다. 거절 · 제한이면 `.denied`(설정 앱 안내 한 줄).
@MainActor
enum PhotoLibraryAdder {
    static func authorize() async -> MessagePhotoSaveFlow.Permission {
        #if os(iOS)
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        return status == .authorized || status == .limited ? .allowed : .denied
        #else
        return .denied
        #endif
    }

    static func add(_ data: Data) async -> Bool {
        #if os(iOS)
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
            return true
        } catch {
            return false
        }
        #else
        return false
        #endif
    }
}

/// 화면 그림 → JPEG(원본을 못 받았을 때만).
enum MessagePhotoJPEG {
    static func data(_ image: CGImage) -> Data? {
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? out as Data : nil
    }
}
