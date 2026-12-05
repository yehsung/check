import CoreGraphics
import Foundation

// MARK: - 그룹 사진 자르기 셈 (CheckCore 커밋 B · 그룹 사진 계약 §4 · §8-2-1 · 아이폰 인계 B3-3)
//
// 순수 값 — 세 기기(맥 · 아이폰 · 안드로이드)가 같은 규칙으로 묶어야 한다. 단위는 pt(창 한 변 S)와 작업 그림 픽셀.
//  1. scale ∈ [fitScale(전체 보이기), maxScale(꽉 채우기의 5배)].
//  2. 축마다 d = 변 × scale. d > S 면 |offset| ≤ (d − S)/2(창 안에 빈 곳이 생기는 끌기는 막는다). d ≤ S 면 그 축 offset = 0(가운데 + 흰 여백).
//  3. `zoom(to:)` 확대 기준점 = **창 가운데**(핀치 손가락 가운데가 아니다). offset × (k′/k) 뒤 2 로 다시 묶는다.
//  4. `toggleFillFit` 두 번 누르기: 꽉 채우기와 1% 안이면 → 전체 보이기, 아니면 → 꽉 채우기(가운데).
//  5. `cropRect` 한 변 = S/k · 가운데 = (w/2 − offset.w/k, h/2 − offset.h/k). 그림 밖으로 나갈 수 있다(흰 여백).
//  6. `resized(window:)` 창 크기가 바뀌어도 `cropRect` 가 그대로다(scale · offset 을 같은 비로 옮긴 뒤 다시 묶는다).
// UIKit · AppKit 을 쓰지 않는다(공용).

package struct GroupPhotoCrop: Equatable, Sendable {
    /// 방향을 바로잡은 작업 그림 픽셀(w, h).
    package let imageSize: CGSize
    /// 창 한 변 S(pt).
    package let window: CGFloat
    /// k = pt / px.
    package private(set) var scale: CGFloat
    /// 그림 가운데 − 창 가운데(pt, 오른쪽 · 아래가 +).
    package private(set) var offset: CGSize

    /// 두 번 누르기가 '꽉 채우기에 있다'로 보는 폭(1%).
    package static let fillTolerance: CGFloat = 0.01
    /// 가장 크게 = 꽉 채우기의 몇 배.
    package static let maxZoom: CGFloat = 5

    /// 처음 = 꽉 채우기 · 가운데.
    package init(imageSize: CGSize, window: CGFloat) {
        let width = imageSize.width.isFinite ? max(1, imageSize.width) : 1
        let height = imageSize.height.isFinite ? max(1, imageSize.height) : 1
        self.imageSize = CGSize(width: width, height: height)
        self.window = window.isFinite ? max(1, window) : 1
        scale = self.window / min(width, height)
        offset = .zero
    }

    package var fillScale: CGFloat { window / min(imageSize.width, imageSize.height) }
    /// 가장 작게 = 전체 보이기.
    package var fitScale: CGFloat { window / max(imageSize.width, imageSize.height) }
    package var maxScale: CGFloat { Self.maxZoom * fillScale }

    /// scale · offset 을 묶어서 넣는다(규칙 1 · 2). `offset` 을 안 주면 지금 offset 을 새 scale 로 다시 묶는다.
    package mutating func set(scale newScale: CGFloat, offset newOffset: CGSize? = nil) {
        let k = clampedScale(newScale)
        scale = k
        offset = bounded(newOffset ?? offset, scale: k)
    }

    /// 끌기 — 지금 offset 에 더한 뒤 묶는다.
    package mutating func drag(by delta: CGSize) {
        set(scale: scale, offset: CGSize(width: offset.width + delta.width, height: offset.height + delta.height))
    }

    /// 창 가운데 기준 확대(규칙 3).
    package mutating func zoom(to newScale: CGFloat) {
        let k = clampedScale(newScale)
        let ratio = scale > 0 ? k / scale : 1
        set(scale: k, offset: CGSize(width: offset.width * ratio, height: offset.height * ratio))
    }

    /// 두 번 누르기(규칙 4). 정사각 그림은 fill = fit 이라 변화가 없다.
    package mutating func toggleFillFit() {
        let fill = fillScale
        if abs(scale - fill) <= fill * Self.fillTolerance {
            set(scale: fitScale, offset: .zero)
        } else {
            set(scale: fill, offset: .zero)
        }
    }

    /// 화면 돌림 · 창 크기 바뀜(규칙 6). 같은 곳을 보던 사람의 자른 자리가 안 바뀐다.
    package func resized(window newWindow: CGFloat) -> GroupPhotoCrop {
        var next = GroupPhotoCrop(imageSize: imageSize, window: newWindow)
        let ratio = next.window / window
        next.set(scale: scale * ratio, offset: CGSize(width: offset.width * ratio, height: offset.height * ratio))
        return next
    }

    /// 작업 그림 픽셀(위 · 왼쪽 원점). 그림 밖으로 나갈 수 있다(전체 보이기의 흰 띠).
    package var cropRect: CGRect {
        let side = window / scale
        let centerX = imageSize.width / 2 - offset.width / scale
        let centerY = imageSize.height / 2 - offset.height / scale
        return CGRect(x: centerX - side / 2, y: centerY - side / 2, width: side, height: side)
    }

    // MARK: 내부

    private func clampedScale(_ value: CGFloat) -> CGFloat {
        guard value.isFinite else { return fillScale }
        return min(maxScale, max(fitScale, value))
    }

    private func bounded(_ value: CGSize, scale k: CGFloat) -> CGSize {
        CGSize(width: Self.bound(value.width, side: imageSize.width * k, window: window),
               height: Self.bound(value.height, side: imageSize.height * k, window: window))
    }

    private static func bound(_ value: CGFloat, side: CGFloat, window: CGFloat) -> CGFloat {
        guard side > window, value.isFinite else { return 0 }
        let limit = (side - window) / 2
        return min(limit, max(-limit, value))
    }
}
