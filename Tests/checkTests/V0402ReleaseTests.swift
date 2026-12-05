import AppKit
import Foundation
import Testing
@testable import check
@testable import CheckCore

// MARK: - 릴리스 게이트 (v0.4.2 — 그룹 대화방 보낸 사람 사진 · 아잉이 이모티콘 · 콕/메시지 맨 위 대화방 · 그룹 이름 목록 · 모두 읽음)
//
// **관행**: 버전 고정과 "맨 위 섹션" 단언은 *그 릴리스의 시험 파일*이 든다(… → 0.4.0 → 여기).
// 대표 결정: 때 #d_2xuDMa4hFhac "바로 내기 (맥·안드로이드 오늘, 아이폰은 1.0.21 승인 뒤 바로)"(맥은 0.4.1 이 나간 뒤 0.4.2) ·
//   이모티콘 #d_BsLT4asPOLPq · 그룹 이름 목록 #d_IfKcSmb5GTMo. 0.4.1(그룹 대화방 닫으면 꺼짐 고침 #d_gnRNxF6Pog8J)을 그 위에 합쳐 낸다.
// 산타 숨김 게이트(V0387ReleaseTests.v0387SantaShipsHidden)는 12-21 지급 전까지 그대로 산다 — 업데이트 안내에 산타를 적지 않는다.
//
// 골라 돌리는 필터:
//   --filter 'checkTests\.(v0402VersionAndChangelog|v0400VersionAndChangelog|v0387SantaShipsHidden)\('
@Test("버전 0.4.2 / 144 · CHANGELOG 0.4.2 가 맨 위(서너 줄 · 배너 폭 안 · 내부 어휘 없음 · 산타는 안 적음)")
func v0402VersionAndChangelog() throws {
    let root = CheckCoreSourceLayout.repoRoot
    let build = try String(contentsOf: root.appendingPathComponent("scripts/build-local.sh"), encoding: .utf8)
    let squashed = build.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: " ", with: "")
    #expect(squashed.contains("<key>CFBundleShortVersionString</key><string>0.4.2</string>"))
    #expect(squashed.contains("<key>CFBundleVersion</key><string>144</string>"))
    let changelog = try String(contentsOf: root.appendingPathComponent("CHANGELOG.md"), encoding: .utf8)
    let section = try #require(changelog.components(separatedBy: "\n## ").first { $0.hasPrefix("0.4.2\n") })
    let items = section.components(separatedBy: "\n").filter { $0.hasPrefix("- ") }
    // 배너는 앞의 4줄까지 띄운다(CHANGELOG 머리말).
    #expect((3...4).contains(items.count), "항목 \(items) — 대화방 사진 · 이모티콘 / 콕 메시지 대화방 · 모두 읽음 / 그룹 이름")
    let font = NSFont.preferredFont(forTextStyle: .caption2)
    for item in items {
        let width = ceil((String(item.dropFirst(2)) as NSString).size(withAttributes: [.font: font]).width)
        print("[v0402] 체인지로그 '\(item)' — \(width)pt")
        #expect(width <= 300, "배너 폭에서 잘릴 줄: \(item) (\(width)pt)")
    }
    for banned in ["서버", "CheckCore", "테스트", "protocol", "RPC", "build", "legacy", "패널", "team_chat"] {
        #expect(!section.contains(banned), "사용자 문구에 내부 어휘('\(banned)')가 있다")
    }
    #expect(items.contains { $0.contains("대화방") && $0.contains("사진") && $0.contains("이모티콘") }, "대화방 사진 · 이모티콘 줄이 없다")
    #expect(items.contains { $0.contains("콕 / 메시지") && $0.contains("모두 읽음") }, "콕 / 메시지 대화방 · 모두 읽음 줄이 없다")
    #expect(items.contains { $0.contains("그룹 이름") }, "그룹 이름으로 바꾸기 줄이 없다")
    for secret in ["산타", "선물"] {
        #expect(!section.contains(secret), "깜짝 선물(산타)을 업데이트 안내에 적었다('\(secret)')")
    }
    // 맨 위 섹션이어야 한다(릴리스 스크립트가 맨 위 버전을 쓴다) — 0.4.1 섹션이 합쳐져도 그보다 위.
    let top = try #require(changelog.range(of: "\n## ")).upperBound
    #expect(changelog[top...].hasPrefix("0.4.2\n"), "0.4.2 가 맨 위 섹션이 아니다")
}
