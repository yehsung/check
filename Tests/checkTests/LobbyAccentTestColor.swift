import AppKit
import SwiftUI
@testable import check
@testable import CheckCore

/// 지금 맥 강조색(sRGB 0~255). 결재 #d_JTV8OcqTqBOn "맥은 지금 파랑 그대로" — 대기창 그림 시험의 '강조색 픽셀' 잣대는 숫자를 박지 않고
/// 이 값에서 읽는다(라벤더 가지에서 박아 둔 (201,184,255)가 파랑으로 돌아오며 빨강이 된 일 — 12-12).
let lobbyAccentRGB: (Int, Int, Int) = {
    let c = NSColor(CheckTheme.accent).usingColorSpace(.sRGB) ?? NSColor(srgbRed: 0.33, green: 0.67, blue: 1, alpha: 1)
    return (Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
}()
