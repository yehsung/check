import Foundation
import Testing
@testable import CheckCore

// 산타 보스전(12-21 · 대표 #d_DsRR0MIxBrlY) 공용 코어 — 서버 응답 읽기 · 입구 판정 · 다리 글 · 기간 글 · 능력 번호 15.
// 서버 약속: xmas-aing/santa-boss-1221/README-1221.md '앱 약속' · 다리: .claude/xmas-game-1221/santa-web/BRIDGE.md.
//
// 없으면 어떤 결함이 초록으로 지나가는가:
//  · 서버가 꺼 둔(off) · 업데이트 필요 · 기간 밖 행사에 입구가 선다 → `entryRule`.
//  · 시작 표가 없거나 모르는 실패 낱말을 웹이 못 그린다 → `startStatusFolds`.
//  · 첫 잡기 답이 유실된 재시도(bad_token + owned)를 웹에 그대로 못 넘긴다 → `parsesClearAfterLostReply`.
//  · '1월 5일 00:00' 끝을 '1월 5일까지'로 말한다(하루 더 남은 줄 안다) → `untilLabel`.
//  · 보스전 화면이 없는 빌드가 15 를 말해 산타 칸이 '잡으면 받아요'로 선다 → `protocolFifteen`.

@Suite("산타 보스전 — 서버 읽기 · 입구 · 다리 · 번호 15")
struct SantaBossEventTests {
    private func response(_ json: String) -> SantaBossResponse? { SantaBossWire.parse(Data(json.utf8)) }

    @Test("상태 읽기 — 서버 꼴 그대로 · 시각 두 꼴 · 칸이 없으면 안전한 쪽")
    func parsesState() throws {
        let r = try #require(response(#"""
        {"status":"ok","key":"xmas2026_santa","state":"open","off":false,"character_id":"aing_santa",
         "starts_at":"2026-12-22T18:00:00+09:00","ends_at":"2027-01-05T00:00:00+09:00","owned":false,"tries":3,
         "needs_update":false,"min_protocol":15,"server_now":"2026-12-23T10:11:12.345+09:00"}
        """#))
        #expect(r.status == "ok" && r.state.phase == .open && !r.state.off && r.state.tries == 3 && !r.state.owned)
        #expect(r.state.characterID == "aing_santa" && r.state.startsAt != nil && r.state.endsAt != nil && r.state.serverNow != nil)
        let empty = try #require(response("{}"))
        #expect(empty.state.phase == .none && !empty.state.isOpen && empty.token == nil && empty.state.characterID == SantaBoss.characterID)
        #expect(response("[1,2]") == nil && response("not json") == nil)
    }

    @Test("입구 — open ∧ off 아님 ∧ 업데이트 필요 아님 ∧ 스위치 santa_boss 없음일 때만")
    func entryRule() {
        let open = SantaBossState(phase: .open)
        #expect(open.isEntryOpen(switchOff: []))
        #expect(!open.isEntryOpen(switchOff: [.santaBoss]))
        #expect(open.isEntryOpen(switchOff: [.hill, .tank]))
        for phase in [SantaBossState.Phase.none, .soon, .ended] { #expect(!SantaBossState(phase: phase).isEntryOpen(switchOff: [])) }
        #expect(!SantaBossState(phase: .open, off: true).isEntryOpen(switchOff: []))
        #expect(!SantaBossState(phase: .open, needsUpdate: true).isEntryOpen(switchOff: []))
    }

    @Test("시작 — ok 는 표 · 실패 낱말은 웹이 아는 넷 + net 으로 접는다")
    func startStatusFolds() throws {
        let ok = try #require(response(#"{"status":"ok","state":"open","token":"t-1","expires_at":"2026-12-23T10:41:12+09:00","tries":4,"owned":true}"#))
        #expect(ok.token == "t-1" && ok.state.tries == 4 && ok.state.owned)
        for s in ["not_open", "closed", "game_off", "needs_update"] { #expect(SantaBossWire.startFailureStatus(s) == s) }
        for s in ["", "hidden", "weird", "ok"] { #expect(SantaBossWire.startFailureStatus(s) == "net") }
    }

    @Test("잡기 — 서버 낱말 그대로 · 모르는 낱말은 net · 유실 뒤 재시도(bad_token)도 owned 를 넘긴다")
    func parsesClearAfterLostReply() throws {
        for s in ["ok", "already", "bad_token", "too_fast", "expired", "closed", "hidden", "not_open", "needs_update"] {
            #expect(SantaBossWire.clearStatus(s) == s)
        }
        #expect(SantaBossWire.clearStatus("") == "net" && SantaBossWire.clearStatus("boom") == "net")
        let lost = try #require(response(#"{"status":"bad_token","state":"open","owned":true,"claimed_now":[]}"#))
        #expect(lost.status == "bad_token" && lost.state.owned)
        let got = try #require(response(#"{"status":"ok","state":"open","owned":true,"claimed_now":[{"key":"xmas2026_santa","character_id":"aing_santa"}]}"#))
        #expect(got.claimedCharacterIDs == ["aing_santa"])
    }

    @Test("기간 글 — KST 'M월 D일까지' · 00:00 정각 끝은 앞날")
    func untilLabel() {
        #expect(SantaBossWire.untilLabel(endsAt: SantaBossWire.date("2027-01-05T00:00:00+09:00")) == "1월 4일까지")
        #expect(SantaBossWire.untilLabel(endsAt: SantaBossWire.date("2027-01-05T18:00:00+09:00")) == "1월 5일까지")
        #expect(SantaBossWire.untilLabel(endsAt: SantaBossWire.date("2027-01-04T15:00:00Z")) == "1월 4일까지")  // = 1월 5일 00:00 KST
        #expect(SantaBossWire.untilLabel(endsAt: nil) == "")
    }

    @Test("다리 — 웹 글 읽기(모르는 글 무시 · 통계는 넷만 · 음수 0) · 앱 글 꼴")
    func bridge() throws {
        #expect(SantaBossBridge.parse(#"{"t":"ready"}"#) == .ready)
        #expect(SantaBossBridge.parse(#"{"t":"close"}"#) == .close)
        #expect(SantaBossBridge.parse(#"{"t":"start","req":7}"#) == .start(req: 7))
        #expect(SantaBossBridge.parse(#"{"t":"clear","stats":{"hits":61,"shots":80,"hearts":3,"client_ms":41230,"evil":9,"neg":-1}}"#)
                == .clear(stats: ["hits": 61, "shots": 80, "hearts": 3, "client_ms": 41230]))
        #expect(SantaBossBridge.parse(#"{"t":"clear","stats":{"hits":-5}}"#) == .clear(stats: ["hits": 0]))
        #expect(SantaBossBridge.parse(#"{"t":"hack"}"#) == nil && SantaBossBridge.parse("{bad") == nil)
        let boot = SantaBossBridge.boot(platform: "mac", touch: false, owned: true, tries: 2, until: "1월 4일까지")
        let o = try #require(try JSONSerialization.jsonObject(with: Data(boot.utf8)) as? [String: Any])
        #expect(o["t"] as? String == "boot" && o["platform"] as? String == "mac" && o["owned"] as? Bool == true && o["tries"] as? Int == 2)
        let fail = SantaBossBridge.started(req: 3, ok: false, status: "game_off", tries: nil, owned: nil)
        #expect(fail.contains(#""status":"game_off""#) && fail.contains(#""ok":false"#) && fail.contains(#""req":3"#))
        #expect(SantaBossBridge.cleared(status: "ok", owned: true) == #"{"owned":true,"status":"ok","t":"cleared"}"#)
        #expect(SantaBossBridge.script(SantaBossBridge.pause) == #"window.SantaBoss&&window.SantaBoss.onHost({"t":"pause"});"#)
    }

    @Test("본문 — p_key · p_protocol(· p_token · p_stats) 스네이크 키 · 행사 키")
    func requestBodies() throws {
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        encoder.outputFormatting = .sortedKeys
        let start = String(decoding: try encoder.encode(SantaBossRequest(protocolNumber: 15)), as: UTF8.self)
        #expect(start == #"{"p_key":"xmas2026_santa","p_protocol":15}"#)
        let clear = String(decoding: try encoder.encode(SantaBossClearRequest(token: "t", protocolNumber: 15, stats: ["client_ms": 1, "hits": 2])), as: UTF8.self)
        #expect(clear == #"{"p_key":"xmas2026_santa","p_protocol":15,"p_stats":{"client_ms":1,"hits":2},"p_token":"t"}"#)
    }

    @Test("능력 번호 15 — 14 에 닿고 보스전 화면이 있을 때만(건너뛰기 없음)")
    func protocolFifteen() {
        #expect(ShopWire.santaBossProtocol == ShopWire.snowmanShowcaseProtocol + 1)
        let all = Set(CharacterCatalog.builtIns.map(\.id) + RemoteArtCharacters.ids + [ShopWire.robotCharacterID])
        let base = ShopWire.protocolVersion(drawableCharacterIDs: all)
        if base == ShopWire.snowmanShowcaseProtocol {
            #expect(ShopWire.protocolVersion(drawableCharacterIDs: all, santaBossScreen: true) == 15)
        }
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: all, santaBossScreen: false) == base)
        #expect(ShopWire.protocolVersion(drawableCharacterIDs: ["robot"], santaBossScreen: true) < 15)
    }
}
