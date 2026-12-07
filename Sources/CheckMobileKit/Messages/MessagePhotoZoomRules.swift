import CheckMobileShared
import CoreGraphics
import Foundation
import Observation

// 〔1.0.24 · B03 · 추천 11 #d_KHHsREmO0EVL〕 받은 사진 크게 보기 — 두 손가락 확대 · 끌어 옮기기 · 두 번 누르기.
// 안드로이드 판 13(`.claude/feature-survey-1206/android/android-v13-B03-F14-done.md`)과 같은 수: 1~5배 · 두 번 누르면 2.5배 ↔ 원래 크기 ·
// 보이스오버 [확대] ×1.5 · [원래 크기로] · 상태 '원래 크기' / 'N배 확대'(소수 한 자리, 정수면 정수).
// 화면 부품은 아이폰 전용이라 맥 시험이 못 그린다 — 수는 여기(맥에서도 컴파일)에서 잰다. 좌표는 **틀 가운데가 원점**이다.

/// 지금 배율과 옮긴 거리(그림 가운데가 틀 가운데에서 떨어진 만큼).
package struct MessagePhotoZoom: Equatable, Sendable {
    package var scale: CGFloat
    package var offset: CGSize

    package init(scale: CGFloat = 1, offset: CGSize = .zero) {
        self.scale = scale
        self.offset = offset
    }

    package static let identity = MessagePhotoZoom()
    package var isZoomed: Bool { scale > 1.001 }
}

package enum MessagePhotoZoomRules {
    package static let minScale: CGFloat = 1
    package static let maxScale: CGFloat = 5
    package static let doubleTapScale: CGFloat = 2.5
    package static let stepScale: CGFloat = 1.5

    package static func clampScale(_ scale: CGFloat) -> CGFloat {
        guard scale.isFinite else { return minScale }
        return min(maxScale, max(minScale, scale))
    }

    /// 틀에 맞춘(가로세로 비 유지) 그림 크기 — 1배일 때의 크기.
    package static func fittedSize(image: CGSize, in container: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0, container.width > 0, container.height > 0 else { return .zero }
        let ratio = min(container.width / image.width, container.height / image.height)
        return CGSize(width: image.width * ratio, height: image.height * ratio)
    }

    /// 그림이 틀 밖으로 밀려나지 않게 가둔다(틀보다 작은 변은 가운데).
    package static func clampOffset(_ offset: CGSize, scale: CGFloat, fitted: CGSize, container: CGSize) -> CGSize {
        let maxX = max(0, (fitted.width * scale - container.width) / 2)
        let maxY = max(0, (fitted.height * scale - container.height) / 2)
        return CGSize(width: min(maxX, max(-maxX, offset.width)), height: min(maxY, max(-maxY, offset.height)))
    }

    /// `anchor`(틀 가운데 원점) 아래의 그림 점이 그 자리에 머물도록 배율을 바꾼다 — 손가락 사이를 키운다.
    package static func zoom(_ state: MessagePhotoZoom, to newScale: CGFloat, anchor: CGPoint,
                             fitted: CGSize, container: CGSize) -> MessagePhotoZoom {
        let scale = clampScale(newScale)
        let ratio = state.scale > 0 ? scale / state.scale : 1
        let x = anchor.x - (anchor.x - state.offset.width) * ratio
        let y = anchor.y - (anchor.y - state.offset.height) * ratio
        let offset = clampOffset(CGSize(width: x, height: y), scale: scale, fitted: fitted, container: container)
        return MessagePhotoZoom(scale: scale, offset: scale <= minScale ? .zero : offset)
    }

    /// 키운 채 끌기 — 시작 때의 자리 + 손이 간 거리, 가둠.
    package static func pan(from start: CGSize, by translation: CGSize, scale: CGFloat, fitted: CGSize, container: CGSize) -> CGSize {
        clampOffset(CGSize(width: start.width + translation.width, height: start.height + translation.height),
                    scale: scale, fitted: fitted, container: container)
    }

    /// 두 번 누르기 — 원래 크기면 누른 곳을 2.5배로, 키워 있으면 원래 크기로.
    package static func doubleTap(_ state: MessagePhotoZoom, at point: CGPoint, fitted: CGSize, container: CGSize) -> MessagePhotoZoom {
        state.isZoomed ? .identity : zoom(state, to: doubleTapScale, anchor: point, fitted: fitted, container: container)
    }

    /// 보이스오버 [확대] — 가운데를 1.5배씩(5배까지).
    package static func stepIn(_ state: MessagePhotoZoom, fitted: CGSize, container: CGSize) -> MessagePhotoZoom {
        zoom(state, to: state.scale * stepScale, anchor: .zero, fitted: fitted, container: container)
    }

    /// '2.5' · '2' · '5' — 소수 한 자리, 정수면 정수.
    package static func scaleText(_ scale: CGFloat) -> String {
        let tenths = (Double(clampScale(scale)) * 10).rounded()
        return tenths.truncatingRemainder(dividingBy: 10) == 0 ? String(Int(tenths / 10)) : String(format: "%.1f", tenths / 10)
    }

    package static func accessibilityValue(_ state: MessagePhotoZoom) -> String {
        state.isZoomed ? MessagePhotoViewerText.zoomState(state.scale) : MessagePhotoViewerText.zoomNormal
    }
}

/// 아이폰 크게 보기 글(맥 `MessagePhotoText.viewerSave` 는 저장 창을 여는 '저장…' 이라 따로 둔다).
package enum MessagePhotoViewerText {
    package static let save = "저장"
    package static let savingLabel = "사진을 저장하는 중"
    package static let saved = "사진을 저장했어요"
    package static let saveFailed = "사진을 저장하지 못했어요"
    /// 사진 앱 추가를 허용하지 않았다 — 설정 앱에 실제로 뜨는 이름을 가리킨다.
    package static var denied: String { "사진 저장이 꺼져 있어요 · 설정 앱 › \(CheckMobileIdentifiers.appDisplayName) › 사진에서 켤 수 있어요" }
    package static let zoomIn = "확대"
    package static let zoomReset = "원래 크기로"
    package static let zoomNormal = "원래 크기"
    package static func zoomState(_ scale: CGFloat) -> String { "\(MessagePhotoZoomRules.scaleText(scale))배 확대" }
    package static let noticeSeconds: TimeInterval = 2.5
}

/// [저장] 흐름 — 허락 → 원본 받기 → 사진 앱에 넣기 → 한 줄(2.5초). 저장하는 동안 다시 누르면 무시.
/// 사진 앱 · 받기는 바꿔 끼운다(아이폰은 `PhotoLibraryAdder` · 시험은 가짜).
@MainActor
@Observable
package final class MessagePhotoSaveFlow {
    package enum Permission: Equatable, Sendable { case allowed, denied }

    package struct Notice: Equatable, Sendable {
        package var text: String
        package var isError: Bool
        package var serial: Int
    }

    package private(set) var isSaving = false
    package private(set) var notice: Notice?

    @ObservationIgnored private let authorize: @MainActor () async -> Permission
    @ObservationIgnored private let add: @MainActor (Data) async -> Bool
    @ObservationIgnored package var sleep: @Sendable (TimeInterval) async -> Void = { seconds in
        try? await Task.sleep(for: .seconds(seconds))
    }
    @ObservationIgnored private var serial = 0

    package init(authorize: @escaping @MainActor () async -> Permission, add: @escaping @MainActor (Data) async -> Bool) {
        self.authorize = authorize
        self.add = add
    }

    /// `original` — 받은 사진 바이트(못 받으면 nil). 허락을 받은 뒤에만 부른다.
    package func save(original: @MainActor () async -> Data?) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        guard await authorize() == .allowed else {
            show(MessagePhotoViewerText.denied, isError: true)
            return
        }
        guard let data = await original(), !data.isEmpty else {
            show(MessagePhotoViewerText.saveFailed, isError: true)
            return
        }
        let ok = await add(data)
        show(ok ? MessagePhotoViewerText.saved : MessagePhotoViewerText.saveFailed, isError: !ok)
    }

    private func show(_ text: String, isError: Bool) {
        serial += 1
        let mine = serial
        notice = Notice(text: text, isError: isError, serial: mine)
        let sleep = sleep
        Task { @MainActor [weak self] in
            await sleep(MessagePhotoViewerText.noticeSeconds)
            guard let self, self.notice?.serial == mine else { return }
            self.notice = nil
        }
    }
}
