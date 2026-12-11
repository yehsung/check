import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.5 — 설정 창 새 모양 · 그룹 대화방 묶음 · 대화 글자 크기 · 대화 목록 시각 · 새 앱 아이콘)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.4 → 0.4.4.1 → 여기).
// 대표 #d_ymUr4UISfPbm "대화 목록 시각 고침까지 넣어 오늘 내기". 0.4.4.1(147) 바로 위 — build 148.
// 체인지로그 앞 네 줄은 그 결재 카드에 '새 버전 알림에 뜰 글(초안 4줄)'로 대표가 본 그대로다(배너는 앞 4줄까지 — 그대로 남는다).
// 다섯째 줄은 그룹 사진 필수(결재 #d_m5z8s2VhxRtW '맥은 지금 만드는 0.4.5에 넣기' — 총괄 '체인지로그에 한 줄 더').
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.(v0405VersionAndChangelog|v04041VersionAndChangelog|v04041YutTugLeaveTheSidebar|v0404VersionAndChangelog|v0387SantaShipsHidden)\('
@Test("버전 0.4.5 / 148 · CHANGELOG 0.4.5 가 맨 위(대표가 본 네 줄 + 그룹 사진 한 줄 · 배너 폭 안 · 내부 어휘 없음 · 숨긴 행사 안 적음)")
func v0405VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.5</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>148</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.5\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    #expect(items == ["- 설정 창을 새로 꾸몄어요", "- 그룹 대화에서 @이름으로 부를 수 있어요",
                      "- 대화 글자 크기를 ⌘+ ⌘−로 바꿔요", "- 앱 아이콘이 새로워졌어요",
                      "- 그룹을 만들 때 그룹 사진을 함께 올려요"],
            "결재 카드에서 대표가 본 네 줄(배너 앞 4줄) + 그룹 사진 한 줄과 다르다: \(items)")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0405] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "스위치", "산타", "선물", "순록", "윷놀이", "줄다리기"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘 · 숨긴 행사 · 내린 게임('\(banned)')이 있다")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다).
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.5\n"), "0.4.5 가 맨 위 섹션이 아니다")
}
