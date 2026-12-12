import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.6.1 — 아잉 탱크 · 언덕 드라이브 · 박치기 축구 입구만 내린 작은 판)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.6 → 여기).
// 12-12 대표: 탱크 · 언덕 · 축구를 고칠 때까지 못 하게 막기(서버 길 16:57 닫힘 · 17:07 게임 스위치 끔) →
// #d_IFdaAF0AVnlh "맥 작은 판을 바로 내서 세 게임을 숨기기". 0.4.6(149) 바로 위 — 다음 맥 판은 151 부터.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.(v04061VersionAndChangelog|v04041YutTugLeaveTheSidebar)\('
@Test("버전 0.4.6.1 / 150 · CHANGELOG 0.4.6.1 이 맨 위(한 줄 · 배너 폭 안 · 내부 어휘 없음)")
func v04061VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.6.1</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>150</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.6.1\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    #expect(items == ["- 언덕 드라이브 · 박치기 축구 · 탱크는 다듬어서 다시 열게요"], "항목 \(items)")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v04061] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "스위치", "산타", "선물", "순록"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘 · 숨긴 행사('\(banned)')가 있다")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다).
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.6.1\n"), "0.4.6.1 이 맨 위 섹션이 아니다")
}

// 0.4.6.1 의 '세 게임 숨김'(코드에 박은 집합) 시험은 게임 스위치로 바뀌며 `V0407GameSwitchMacTests` · `V0407GameSwitchScreenTests` 로 옮겼다
// (서버가 끈 게임이 빠지고, 켜면 다시 보인다).
