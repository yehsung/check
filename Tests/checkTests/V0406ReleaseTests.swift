import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.6 — 새 게임 셋 · 1:1 대기창 한 모양 · 그룹 게임 잠그기 v2(서버 스위치 꺼짐))
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.4.1 → 0.4.5 → 여기).
// 대표 #d_DUW2tcVyAyd1 "이 화면으로, 시험이 통과하면 오늘 바로 내기" · #d_Kvr746oV5L5x "세 게임 서버를 오늘 올리고, 그 뒤 맥 0.4.6 내기".
// 0.4.5(148) 바로 위 — build 149(서버 새 게임 1:1 문 `hill_duel_min_build` · `bump_soccer_min_build` 를 이 값으로 연다).
// 체인지로그는 지금 사용자에게 보이는 것만: 서버 스위치가 꺼진 이모지 반응 · 게임 잠그기 · 주간 목표는 적지 않는다.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.(v0406VersionAndChangelog|v0405VersionAndChangelog|v04041VersionAndChangelog|v04041YutTugLeaveTheSidebar|v0404VersionAndChangelog|v0387SantaShipsHidden)\('
@Test("버전 0.4.6 / 149 · CHANGELOG 0.4.6 이 맨 위(두 줄 · 배너 폭 안 · 내부 어휘 없음 · 꺼진 기능 · 내린 게임 안 적음)")
func v0406VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.6</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>149</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.6\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    #expect(items == ["- 새 게임 · 언덕 드라이브 · 박치기 축구 · 탱크", "- 게임 대기창을 한 모양으로 맞췄어요"],
            "보고(#msg_NfWmKPxSYxin)에 대표께 보인 두 줄과 다르다: \(items)")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0406] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "스위치", "산타", "선물", "순록",
                   "윷놀이", "줄다리기", "반응", "잠그", "막기", "주간 목표", "눈사람"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘 · 꺼진 기능 · 내린 게임('\(banned)')이 있다")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다).
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.6\n"), "0.4.6 이 맨 위 섹션이 아니다")
}
