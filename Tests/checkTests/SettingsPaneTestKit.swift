import AppKit
import CheckCore
import SwiftUI
@testable import check

/// 설정 창 칸 높이 계약을 재는 공용 도구(맥 0.4.5 · 왼쪽 목차 창).
///
/// 예전 한 기둥 창은 '본문 전체 높이 ≤ 창 높이(1035)'로 쟀다. 이제 창은 680×480 고정이고, 계약은
/// **칸마다 가장 높은 상태가 `SettingsLook.paneHeightBudget`(432pt) 안에 든다**이다(인계 `HANDOFF-A.md` §5).
/// 칸은 스크롤 없이 그려지므로 `ImageRenderer` 로 칸 하나를 실제 폭(`SettingsLook.paneContentWidth` 424)에서 그려 높이를 잰다.
/// (TextField · Menu 는 노란 상자로 그려지지만 자리 크기는 맞다 — 높이 재기에는 영향이 없다.)
@MainActor
enum SettingsPaneTestKit {
    static var width: CGFloat { SettingsLook.paneContentWidth }
    static var budget: CGFloat { SettingsLook.paneHeightBudget }

    /// 칸 하나(또는 그 칸의 하위 화면)를 실제 폭으로 그린 그림. 배율 2.
    static func bitmap(
        _ store: WorkTimerStore, _ pane: SettingsPane,
        characterDefaults: UserDefaults? = nil
    ) throws -> NSBitmapImageRep {
        let view = CheckSettingsPaneView(
            store: store, pane: pane, launchAtLoginSeed: false,
            characterDefaults: characterDefaults ?? store.defaults
        )
        .frame(width: width)
        .background(SettingsLook.background)
        return try render(view)
    }

    /// 칸 높이(pt).
    static func height(
        _ store: WorkTimerStore, _ pane: SettingsPane,
        characterDefaults: UserDefaults? = nil
    ) throws -> CGFloat {
        CGFloat(try bitmap(store, pane, characterDefaults: characterDefaults).pixelsHigh) / 2
    }

    /// 창 전체(목차 + 칸)를 그린 그림 — 680×480 고정.
    static func window(_ store: WorkTimerStore, characterDefaults: UserDefaults? = nil) throws -> NSBitmapImageRep {
        try render(CheckSettingsView(
            store: store, launchAtLoginSeed: false, characterDefaults: characterDefaults ?? store.defaults
        ))
    }

    static func render(_ view: some View) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view.fixedSize(horizontal: false, vertical: true))
        renderer.scale = 2
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff)
        else { throw SettingsPaneTestKitError.renderFailed }
        return bitmap
    }
}

enum SettingsPaneTestKitError: Error {
    case renderFailed
}
