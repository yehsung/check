import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.4 — 아잉 윷놀이 · 아잉 줄다리기 1:1 · 루비 내역 · 얼굴 규칙 · 그룹장·부그룹장 그룹 사진 바꾸기)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.3 → 여기).
// 판 나누기 결재 #d_yqxZzEGZ7LPn · 윷/줄다리기 맥 먼저 #d_Zx2k7V2aHxps · 얼굴 규칙 #d_ZyQZSTg31DEm. 내는 때 · 범위는 따로 결재 카드로 묻는다.
// 그룹 사진 바꾸기 줄은 서버 스위치(features.team_photo)를 내는 날 켤 때만 남긴다 — 켜지 않으면 그 줄을 빼고 이 시험의 개수(3...4)는 그대로 맞는다.
// 산타 숨김 게이트(V0387ReleaseTests.v0387SantaShipsHidden)는 12-21 지급 전까지 그대로 산다 — 업데이트 안내에 산타를 적지 않는다.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.(v0404VersionAndChangelog|v0403VersionAndChangelog|v0402VersionAndChangelog|v0387SantaShipsHidden)\('
@Test("버전 0.4.4 / 146 · CHANGELOG 0.4.4 가 맨 위(서너 줄 · 배너 폭 안 · 내부 어휘 없음 · 산타는 안 적음)")
func v0404VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.4</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>146</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.4\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    // 배너는 앞의 4줄까지 띄운다(CHANGELOG 머리말).
    #expect((3...4).contains(items.count), "항목 \(items) — 윷 · 줄다리기 / 루비 내역 / 얼굴 / (그룹 사진 바꾸기)")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0404] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "team_photo", "ledger", "스위치"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘('\(banned)')가 있다")
    }
    #expect(items.contains { $0.contains("윷놀이") && $0.contains("줄다리기") }, "윷놀이 · 줄다리기 줄이 없다")
    #expect(items.contains { $0.contains("루비 내역") }, "루비 내역 줄이 없다")
    #expect(items.contains { $0.contains("사진") && $0.contains("캐릭터") }, "얼굴 규칙 줄이 없다")
    for secret in ["산타", "선물", "순록"] {
        #expect(!section.contains(secret), "깜짝 선물 · 행사 캐릭터를 업데이트 안내에 적었다('\(secret)')")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다).
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.4\n"), "0.4.4 가 맨 위 섹션이 아니다")
}
