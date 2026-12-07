import AppKit
import CheckCore
import CheckRenderTestSupport
import Foundation
import SwiftUI
import Testing
@testable import check

// MARK: - v0.3.47 P2 → 맥 0.4.5 — '위젯에 보일 맥' 고르개가 **맥을 가를 수 있는가**
//
// ## 지켜 온 결함 (v0.3.47 P2)
// 초안의 고르개는 칩을 한 줄에 밀어 넣고 tail 말줄임을 걸어, **4대부터** 같은 이름 두 맥이 둘 다 `Mac min…` 으로 떴다.
// 고르개는 그 둘을 가르는 것이 존재 이유인 화면이다.
//
// ## 맥 0.4.5 (왼쪽 목차 창 · 인계 HANDOFF-A §2 '위젯에 보일 맥(팝업)')
// 목록이 팝업 단추 하나가 됐다(AI 칸이 432pt 안에 들어야 해서 기기 수만큼 자라는 목록을 둘 수 없다). 팝업은
// `ImageRenderer` 가 그리지 못하므로(노란 상자) 이 파일은 그림이 아니라 **단추 · 메뉴 줄에 들어가는 글자**를 잰다:
//  ① 4·5·6대에서 모든 줄의 글자가 서로 다르다(쌍둥이 포함) — 단추 글자와 메뉴 줄 글자 둘 다.
//  ② 이름이 길어 잘릴 때 **이름만 잘리고 꼬리는 남는다**(꼬리가 잘리면 ①이 깨진다).
//  ③ 단추 글자는 상한 길이 이름에서도 칸 폭을 밀어내지 않는다(실측 폭).
//  ④ 기준선: 꼬리를 버리고 이름만 같은 상한으로 자르면 쌍둥이가 **같아진다** — 같은 입력이면 영원히 초록인 그물을 피한다.

/// 고정 기준 시각(다른 리밋 스위트와 같은 세계).
private let dpNow = Date(timeIntervalSince1970: 1_791_300_000)

/// 상한 길이(64 스칼라)로 **글자 그대로 같은** 이름. 서버 CHECK 가 받아 주는 가장 긴 이름이고,
/// 한글 64자는 어떤 자리에서도 한 줄에 들지 않는다 — 그 구간이 초안이 깨지던 자리다.
private let dpMaxName = String(repeating: "가", count: AILimitDeviceLabelContract.maxScalars)

private func dpDevice(_ id: String, _ label: String?, agoSeconds: Double) -> AILimitDevice {
    AILimitDevice(deviceID: id, label: label, lastObservedAt: dpNow.addingTimeInterval(-agoSeconds))
}

/// 쌍둥이 둘 + 나머지는 서로 다른 이름.
private func dpRoster(count: Int) -> [AILimitDevice] {
    var devices = [
        dpDevice("twin-aaaa-a1b2", dpMaxName, agoSeconds: 120),
        dpDevice("twin-bbbb-c3d4", dpMaxName, agoSeconds: 180),
        dpDevice("anchor-0001", "사무실 iMac", agoSeconds: 60)
    ]
    while devices.count < count {
        let index = devices.count
        devices.append(dpDevice("extra-\(index)-9f8\(index)", "맥 스튜디오 \(index)", agoSeconds: 300 + Double(index)))
    }
    return Array(devices.prefix(max(3, count)))
}

/// 글자 폭 실측(`(s as NSString).size(withAttributes:)` — 글자수로 재면 한글·라틴이 배 이상 다르다). 단추 글꼴 12.5.
private func dpWidth(_ text: String) -> CGFloat {
    let font = NSFont.systemFont(ofSize: 12.5)
    return (text as NSString).size(withAttributes: [.font: font]).width
}

private func dpTitles(_ roster: [AILimitDevice], nameLimit: Int) throws -> [String] {
    let parts = AILimitDeviceRoster.displayNameParts(roster)
    return try roster.map { device in
        AILimitMainDeviceSettingsRow.menuTitle(try #require(parts[device.deviceID]), nameLimit: nameLimit)
    }
}

@Suite("v0.3.47 → 0.4.5 — 위젯에 보일 맥 고르개(기기 4대 이상)")
@MainActor
struct V0347AILimitDevicePickerTests {
    @Test("4·5·6대: 단추 글자와 메뉴 줄 글자가 모두 서로 다르다(쌍둥이 포함)", arguments: [4, 5, 6])
    func everyTitleStaysDistinctAsMacsPileUp(count: Int) throws {
        let roster = dpRoster(count: count)
        #expect(roster.count == count, "전제: 명부가 \(count)대다")
        for limit in [AILimitMainDeviceSettingsRow.labelNameLimit, AILimitMainDeviceSettingsRow.menuNameLimit] {
            let titles = try dpTitles(roster, nameLimit: limit)
            #expect(Set(titles).count == count, "\(count)대 · 상한 \(limit): 같은 글자의 줄이 있다 — \(titles)")
        }
    }

    @Test("긴 이름은 이름만 잘리고 꼬리는 남는다 · 짧은 이름은 그대로다")
    func longNamesKeepTheirTail() throws {
        let roster = dpRoster(count: 4)
        let parts = AILimitDeviceRoster.displayNameParts(roster)
        let twin = try #require(parts["twin-aaaa-a1b2"])
        let tail = try #require(twin.tail, "전제: 쌍둥이는 꼬리를 받는다")
        for limit in [AILimitMainDeviceSettingsRow.labelNameLimit, AILimitMainDeviceSettingsRow.menuNameLimit] {
            let title = AILimitMainDeviceSettingsRow.menuTitle(twin, nameLimit: limit)
            #expect(title.hasSuffix(AILimitDeviceNameParts.tailText(tail)), "꼬리가 잘렸다: \(title)")
            #expect(title.contains("…"), "64자 이름이 잘리지 않았다: \(title)")
            #expect(title.count <= limit + 1 + AILimitDeviceNameParts.tailText(tail).count, "상한 \(limit) 을 넘었다: \(title)")
        }
        let anchor = try #require(parts["anchor-0001"])
        #expect(AILimitMainDeviceSettingsRow.menuTitle(anchor, nameLimit: AILimitMainDeviceSettingsRow.labelNameLimit) == "사무실 iMac")
    }

    @Test("단추 글자는 상한 길이 이름에서도 칸 폭을 밀어내지 않는다")
    func labelStaysNarrow() throws {
        let titles = try dpTitles(dpRoster(count: 6), nameLimit: AILimitMainDeviceSettingsRow.labelNameLimit)
        let widest = titles.map(dpWidth).max() ?? 0
        // 줄 폭 424 − 좌우 14×2 = 396 에서 '위젯에 보일 맥' + (?) 표 몫(약 120pt)과 팝업 화살표(약 20pt)를 빼면 남는 자리.
        #expect(widest <= 240, "가장 넓은 단추 글자가 \(widest)pt — 칸 줄을 밀어낸다(\(titles))")
    }

    @Test("기준선: 꼬리를 버리고 이름만 자르면 쌍둥이가 같아진다")
    func droppingTheTailMakesTwinsIdentical() throws {
        let parts = AILimitDeviceRoster.displayNameParts(dpRoster(count: 4))
        let a = try #require(parts["twin-aaaa-a1b2"]), b = try #require(parts["twin-bbbb-c3d4"])
        #expect(a.tail != b.tail, "전제: 두 입력은 꼬리가 다르다(같은 입력이면 이 기준선은 영원히 초록이다)")
        let limit = AILimitMainDeviceSettingsRow.labelNameLimit
        let withoutTail = { (p: AILimitDeviceNameParts) in
            AILimitMainDeviceSettingsRow.menuTitle(AILimitDeviceNameParts(base: p.base, tail: nil), nameLimit: limit)
        }
        #expect(withoutTail(a) == withoutTail(b), "꼬리 없이도 갈린다 — 이 파일의 전제를 다시 써라")
        #expect(AILimitMainDeviceSettingsRow.menuTitle(a, nameLimit: limit)
                != AILimitMainDeviceSettingsRow.menuTitle(b, nameLimit: limit))
    }
}
