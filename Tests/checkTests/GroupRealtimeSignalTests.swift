import Foundation
import Testing
@testable import check
@testable import CheckCore

// 그룹 개편 공용 층 — 실시간 새 이벤트 셋(계약 판 1 §5-1: `team_chat` · `team` · `app_config`, 개인 채널 `poke:<uid>` 그대로).
// 없으면: 새 신호가 '모르는 이름' 기본값(drain)으로 떨어져 신호마다 메시지 조회(맥은 take_pokes)가 한 번씩 더 나가고,
// 대화방 · 그룹 · 켜는 날 방송은 한 번도 다시 읽히지 않는다. 아이폰 러너는 갈래가 없으면 컴파일이 깨진다(빈 갈래 셋).

private func rgRepoFile(_ path: String) throws -> String {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
}

/// 주석을 걷고 공백을 한 칸으로(소스 계약 하우스 규칙 — 설명문의 낱말에 흔들리지 않게).
private func rgStripped(_ source: String) -> String {
    let lines = source.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
        guard let range = line.range(of: "//") else { return line }
        return line[line.startIndex..<range.lowerBound]
    }
    return lines.joined(separator: " ").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}

private func rgCount(_ needle: String, in text: String) -> Int { text.components(separatedBy: needle).count - 1 }

@Suite struct GroupRealtimeSignalTests {
    @Test("링: 새 이름 셋은 제 갈래로 · drain 으로 안 떨어진다 · 모르는 이름은 여전히 drain")
    func linkRoutesTheThreeNewEvents() {
        #expect(RealtimeLinkConstants.teamChatBroadcastEvent == "team_chat")
        #expect(RealtimeLinkConstants.teamBroadcastEvent == "team")
        #expect(RealtimeLinkConstants.appConfigBroadcastEvent == "app_config")
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var link = RealtimeLink(transportAvailable: true)
        _ = link.apply(.signedIn(accessToken: "tok"), now: t0, jitter: { $0 })
        _ = link.apply(.transport(.joined), now: t0, jitter: { $0 })
        #expect(link.apply(.transport(.broadcast(event: "team_chat")), now: t0 + 1, jitter: { $0 }) == [.teamChatSignal])
        #expect(link.apply(.transport(.broadcast(event: "team")), now: t0 + 2, jitter: { $0 }) == [.teamSignal])
        #expect(link.apply(.transport(.broadcast(event: "app_config")), now: t0 + 3, jitter: { $0 }) == [.appConfigSignal])
        // 비교 기준선: 비슷한 이름 · 대문자 · 지금 이름은 그대로다.
        #expect(link.apply(.transport(.broadcast(event: "teams")), now: t0 + 4, jitter: { $0 }) == [.drain])
        #expect(link.apply(.transport(.broadcast(event: "TEAM_CHAT")), now: t0 + 5, jitter: { $0 }) == [.drain])
        #expect(link.apply(.transport(.broadcast(event: "megaphone")), now: t0 + 6, jitter: { $0 }) == [.megaphoneSignal])
        #expect(link.apply(.transport(.broadcast(event: "ring")), now: t0 + 7, jitter: { $0 }) == [.drain])
    }

    @Test("링: 구독 전에 온 새 이름은 아무것도 안 시킨다(지금 이름과 같은 규칙)")
    func unsubscribedLinkIgnoresTheNewEvents() {
        var link = RealtimeLink(transportAvailable: true)
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        _ = link.apply(.signedIn(accessToken: "tok"), now: t0, jitter: { $0 })
        #expect(link.apply(.transport(.broadcast(event: "team_chat")), now: t0 + 1, jitter: { $0 }).isEmpty)
    }

    @Test("페이로드 — 계약 §5-1 모양 · id 키 없음 · 모르는 change 도 디코드")
    func payloads() throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let chat = try decoder.decode(TeamChatSignal.self, from: Data(#"{"v":1,"team_id":"t1","message_id":9007199254740991,"at":"2026-12-01T00:00:00Z"}"#.utf8))
        #expect(chat.teamId == "t1" && chat.messageId == 9_007_199_254_740_991 && chat.v == 1)
        let team = try decoder.decode(TeamChangeSignal.self, from: Data(#"{"v":1,"team_id":"t1","change":"merged_somehow","user_id":"u"}"#.utf8))
        #expect(team.change?.rawValue == "merged_somehow" && team.userId == "u")
        let noUser = try decoder.decode(TeamChangeSignal.self, from: Data(#"{"v":1,"team_id":"t1","change":"disbanded"}"#.utf8))
        #expect(noUser.change == .disbanded && noUser.userId == nil)
        let config = try decoder.decode(AppConfigSignal.self, from: Data(#"{"v":1,"mode":"group","gate":"block"}"#.utf8))
        #expect(config.mode == .group && config.gate == .block)
        // 서버 realtime.send 가 id 를 덧붙여도(메모리 realtime-send-adds-id) 디코드는 산다 — 모델에 id 칸이 없다.
        let withID = try decoder.decode(AppConfigSignal.self, from: Data(#"{"v":1,"mode":"legacy","gate":"off","id":"x"}"#.utf8))
        #expect(withID == AppConfigSignal(v: 1, mode: .legacy, gate: .off))
    }

    @Test("소스: 링 줄 · 효과 · 맥 스토어 · 폰 러너가 새 갈래를 한 벌씩 · 게임 줄 문장은 그대로")
    func sourceContracts() throws {
        let link = rgStripped(try rgRepoFile("Sources/CheckCore/RealtimeLink.swift"))
        // 새 줄 셋은 확성기 줄 바로 뒤 · 알까기 줄 앞(게임 줄과 drain 기본값의 한 문장 — V0327 · V0360 · V0369 — 은 건드리지 않는다).
        #expect(link.contains("if event == RealtimeLinkConstants.megaphoneBroadcastEvent { return [.megaphoneSignal] } "
                              + "if event == RealtimeLinkConstants.teamChatBroadcastEvent { return [.teamChatSignal] } "
                              + "if event == RealtimeLinkConstants.teamBroadcastEvent { return [.teamSignal] } "
                              + "if event == RealtimeLinkConstants.appConfigBroadcastEvent { return [.appConfigSignal] } "
                              + "if event == RealtimeLinkConstants.alkkagiBroadcastEvent { return [.alkkagiSignal] }"))
        #expect(link.contains("case megaphoneSignal case teamChatSignal case teamSignal case appConfigSignal"))
        #expect(link.contains("if event == RealtimeLinkConstants.chessBroadcastEvent { return [.chessSignal] } return [.drain]"),
                "게임 줄과 drain 기본값의 한 문장이 깨졌다")

        let runner = rgStripped(try rgRepoFile("Sources/CheckMobileKit/Realtime/MobileRealtimeRunner.swift"))
        let mac = rgStripped(try rgRepoFile("Sources/check/WorkTimerStoreRealtime.swift"))
        // 폰 러너는 1.0.20(b6dc1980)부터 셋을 다 채웠다 — 그룹 연결(`groupsSync`)로 보낸다. drain 이 아니다(메시지 조회 · take_pokes 로 새지 않는다).
        #expect(rgCount("case .teamChatSignal: groupsSync?.handle(.teamChat) "
                        + "case .teamSignal: groupsSync?.handle(.team) "
                        + "case .appConfigSignal: groupsSync?.handle(.appConfig) }", in: runner) == 1,
                "폰 러너의 새 신호 세 갈래가 없다")
        // 맥 스토어는 셋을 다 채웠다(restructure/mac-int 통합): 대화방 → 대화방 스토어, 그룹 바뀜 → 메타(group 모드는 그룹 목록
        // 확정) 뒤 내 주간 목표 다시 읽기(A48 12-08 — 그룹 목표가 바뀌었을 수 있다), 운영 설정 → 막기 판정 · 부트 다시 묻기.
        #expect(rgCount("case .teamChatSignal: handleTeamChatSignal() "
                        + "case .teamSignal: Task { @MainActor [weak self] in await self?.refreshTeamMeta() self?.loadPersonalWeeklyGoal() } "
                        + "case .appConfigSignal: handleAppConfigSignal() }", in: mac) == 1,
                "맥 스토어의 새 신호 세 갈래가 없다")
        for (name, code) in [("폰 러너", runner), ("맥 스토어", mac)] {
            for effect in ["teamChatSignal", "teamSignal", "appConfigSignal"] {
                #expect(rgCount(".\(effect)", in: code) == 1, "\(name)에 .\(effect) 가 두 번 이상이다(다른 갈래로도 샌다)")
            }
        }
        // 폰 러너의 이웃 계약(길건너 · 마작)은 그대로다.
        #expect(runner.contains("requestMegaphoneRefresh() case .crossyDuelSignal: crossyDuel?.handleSignal() case .pushAccessToken"))
    }
}
