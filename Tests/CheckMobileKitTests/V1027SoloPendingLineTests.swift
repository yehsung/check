import Foundation
import Testing
@testable import CheckMobileKit

/// 〔1.0.27 · 20번 · 대표 #d_vnQh4V5j2mGO "지금 하기"〕 든 그룹 없이 가입 승인을 기다리는 사람의 지금 탭 '혼자서도 돼요' 카드 맨 위에
/// '○○ 그룹 승인 기다리는 중' 한 줄. 새 카드 없음 · 글만(누름 없음) · 값은 '내 그룹' 시트가 쓰는 `outgoingRequests` 그대로.
@MainActor
@Suite("1.0.27 — '혼자서도 돼요' 승인 대기 한 줄(20번)")
struct V1027SoloPendingLineTests {
    private func request(_ name: String, id: String = "r1", minutesAgo: Double = 0) -> GroupOutgoingRequestState {
        GroupOutgoingRequestState(id: id, groupID: "g-\(id)", name: name, createdAt: Date(timeIntervalSince1970: 1_800_000_000 - minutesAgo * 60))
    }

    @Test("그룹 있음 → 없음 · 요청 없음 → 없음 · 요청 하나 → '○○ 그룹 승인 기다리는 중' · 여럿 → '○○ 그룹 외 N곳'(○○ = 가장 최근) — 안드로이드와 같은 글")
    func rule() {
        #expect(GroupsRules.soloPendingLine(hasGroups: true, requests: [request("소마")]) == nil, "그룹이 있으면 줄이 없다")
        #expect(GroupsRules.soloPendingLine(hasGroups: false, requests: []) == nil, "요청이 없으면 줄이 없다")
        #expect(GroupsRules.soloPendingLine(hasGroups: false, requests: [request("호두 연구소")]) == "호두 연구소 그룹 승인 기다리는 중")
        // 여럿이면 가장 최근 요청 + 나머지 수 — 목록 차례와 상관없이 시각으로 고른다.
        let two = [request("소마", id: "r1", minutesAgo: 30), request("주말 스터디", id: "r2")]
        #expect(GroupsRules.soloPendingLine(hasGroups: false, requests: two) == "주말 스터디 그룹 외 1곳 승인 기다리는 중")
        let three = two + [request("디자인", id: "r3", minutesAgo: 90)]
        #expect(GroupsRules.soloPendingLine(hasGroups: false, requests: three) == "주말 스터디 그룹 외 2곳 승인 기다리는 중")
        // 이름이 비거나 공백뿐이면 이름 없이(여럿이면 전부의 수).
        #expect(GroupsRules.soloPendingLine(hasGroups: false, requests: [request("")]) == "그룹 승인 기다리는 중")
        #expect(GroupsRules.soloPendingLine(hasGroups: false, requests: [request("  ")]) == "그룹 승인 기다리는 중")
        #expect(GroupsRules.soloPendingLine(hasGroups: false, requests: [request(" ", id: "r9"), request("소마", id: "r1", minutesAgo: 5)])
                == "그룹 2곳 승인 기다리는 중")
    }

    @Test("화면 — 지금 탭이 같은 값(outgoingRequests)을 카드에 넘기고 · 카드는 맨 위에 글 한 줄만 그린다(누름 없음 · 새 카드 없음)")
    func viewContracts() throws {
        func code(_ path: String) throws -> String {
            try IntegrationContractTests.code("Sources/CheckMobileKit/" + path).filter { !$0.isWhitespace }
        }
        #expect(try code("Now/NowTab.swift")
            .contains("GroupSoloCard(pendingLine:GroupsRules.soloPendingLine(hasGroups:groups.hasGroups,requests:groups.outgoingRequests)"))
        let card = try GamesChessSpectateTests.block(of: "structGroupSoloCard:View", in: try code("Groups/GroupNowViews.swift"))
        // 맨 위: 줄이 제목보다 먼저 온다.
        let line = try #require(card.range(of: "ifletpendingLine{Text(pendingLine)"))
        let title = try #require(card.range(of: "Text(GroupsText.soloTitle)"))
        #expect(line.lowerBound < title.lowerBound, "승인 대기 줄이 카드 맨 위가 아니다")
        #expect(!card.contains("Button(action:onPending") && !card.contains("onTapGesture"), "줄을 누를 수 있다")
        // 같은 판정이 내 그룹 시트와 같은 값을 읽는다(새 조회 없음).
        #expect(try code("Groups/GroupSheetViews.swift").contains("groups.outgoingRequests"))
    }
}
