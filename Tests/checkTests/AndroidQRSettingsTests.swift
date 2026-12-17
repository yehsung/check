import AppKit
import Testing
@testable import check
@testable import CheckCore

// 맥 0.4.9 — 설정 '폰 앱 · 약관' 칸에 안드로이드 QR(12-18 기능 조사 21 · 대표 #d_bjulQAWRXGu3 "지금 하기").
// 아이폰 QR 옆에 Play QR 이 같은 꼴로 나란히 선다 · 칸 자리 · 짜임 그대로 · 주소는 CheckAppLinks 한 곳.
@MainActor
@Suite("맥 0.4.9 — 설정 안드로이드 QR(기능 조사 21)")
struct AndroidQRSettingsTests {
    @Test("Play 주소 — 안드로이드 앱 패키지(com.yehsung.aingcheck) · 쿼리는 id 하나 · 주소는 CheckAppLinks 에만")
    func playStoreURL() throws {
        let url = CheckAppLinks.androidPlayStore
        #expect(url.absoluteString == "https://play.google.com/store/apps/details?id=com.yehsung.aingcheck")
        let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(items == [URLQueryItem(name: "id", value: CheckAppLinks.androidPackageName)])
        // 화면 코드에 주소를 글자로 다시 적지 않는다(아이폰 주소와 같은 규칙 — V0340AppNoticeTests).
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" } ?? []
        let mentions = try files.filter { try String(contentsOf: $0, encoding: .utf8).contains("play.google.com") }.map(\.lastPathComponent)
        #expect(mentions == ["CheckAppLinks.swift"], "Play 주소가 \(mentions) 에 있다")
    }

    @Test("칸 이름 '폰 앱 · 약관' · 두 QR 글 · 그림: 두 QR 나란히, 칸 높이 계약 안, 어두운 · 밝은 구성 같음")
    func paneRender() throws {
        #expect(SettingsPane.iphone.title == "폰 앱 · 약관")
        #expect(SettingsPaneCopy.androidDetail == "Play 스토어 '아잉체크'")
        #expect(SettingsPaneCopy.iphoneDetail.contains(CheckIOSAppText.storeSearchName)
                && SettingsPaneCopy.iphoneDetail.contains(CheckAppLinks.iosMinimumVersionText))
        let store = WorkTimerStore(environment: ["CHECK_SUPABASE_ANON_KEY": "anon"],
                                   defaults: CheckTestScratch.defaults("android-qr-pane"))
        let bitmap = try SettingsPaneTestKit.bitmap(store, .iphone)
        let height = CGFloat(bitmap.pixelsHigh) / 2
        #expect(height <= SettingsPaneTestKit.budget, "폰 앱 · 약관 칸 \(height)pt 가 칸 계약을 넘는다")
        if let dir = ProcessInfo.processInfo.environment["UX3_SHOTS_DIR"] {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try #require(bitmap.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: dir).appendingPathComponent("settings-phone-apps.png"))
        }
        // 두 모드: 설정 창은 늘 어두운 한 벌이라(SettingsLook 고정 색) 구성이 같다 — 행만 두 외양으로 그려 크기를 맞댄다.
        var sizes: [CGSize] = []
        for dark in [true, false] {
            let rep = try #require(PopoverGiftScreensTests.bitmap(IOSAppInstallSettingsRow().frame(width: SettingsPaneTestKit.width)
                                                                    .background(SettingsLook.background), dark: dark))
            sizes.append(rep.size)
        }
        #expect(sizes[0] == sizes[1])
    }
}
