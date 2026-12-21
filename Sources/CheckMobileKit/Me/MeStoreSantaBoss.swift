import CheckCore
import Foundation

// MARK: - 산타 보스전 — 폰 배선(12-21 · 대표 #d_xIXSZZGqxebN 3D 영화 화풍 → #d_DsRR0MIxBrlY "이 그림으로 정하고 세 기기 만들기로 넘어가기")
//
// 맥 `WorkTimerStoreSantaBoss.swift` 와 같은 규약(약속 전문 `.claude/xmas-game-1221/santa-web/BRIDGE.md`):
//  ① 입구 — 미션 화면 맨 위 '크리스마스 이벤트' 묶음의 산타 줄 하나(`MeEventMissionsSection`). 서버 `event_boss_state` 가
//     open ∧ off 아님 ∧ 업데이트 필요 아님이고 게임 스위치에 `santa_boss` 가 없을 때만 선다(`SantaBossState.isEntryOpen`).
//  ② 상태 읽기는 도전 미션 조회 박자(`loadAchievements`)에 같이 나간다 — 새 타이머 없음.
//  ③ [도전] → 전체 화면 가로 판(`SantaBossScreen` — 웹뷰에 번들 `santa-boss.html`). 서버 호출 · 표(token)는 앱이 쥔다(웹은 모른다).
//  ④ 잡기 망 오류는 **같은 표로** 두 번 더(1초 · 3초). 처음 가지면 상점을 다시 읽어 산타 칸 · 고르기를 '보유'로 세운다.
// 판정은 서버가 한다 — 남은 날도 서버 시각(ends_at)으로 쓴다.

/// 미션 화면 산타 줄에 그릴 것(입구가 열렸을 때만 있다).
package struct SantaBossRowModel: Equatable, Sendable {
    package let owned: Bool
    package let until: String
}

/// 시작 결과(판 화면이 웹에 `started` 로 옮긴다).
package struct SantaBossStartResult: Equatable, Sendable {
    package let ok: Bool
    package let status: String
    package let token: String?
    package let tries: Int?
    package let owned: Bool?

    static func failed(_ status: String) -> SantaBossStartResult {
        SantaBossStartResult(ok: false, status: status, token: nil, tries: nil, owned: nil)
    }
}

extension MeStore {
    /// 산타 줄(입구가 닫혔으면 nil — 로그인 전 · 상태 모름 · 기간 밖 · 꺼짐 · 업데이트 필요 · 게임 스위치 꺼짐).
    package var santaBossRow: SantaBossRowModel? {
        guard context.session.isSignedIn, let state = santaBossState,
              state.isEntryOpen(switchOff: context.gameSwitches.off) else { return nil }
        return SantaBossRowModel(owned: state.owned, until: SantaBossWire.untilLabel(endsAt: state.endsAt))
    }

    /// 판 화면이 웹에 보낼 첫 글(`boot`).
    package var santaBossBootMessage: String {
        let state = santaBossState
        return SantaBossBridge.boot(platform: "ios", touch: true, owned: state?.owned ?? false, tries: state?.tries ?? 0,
                                    until: SantaBossWire.untilLabel(endsAt: state?.endsAt))
    }

    /// 행사 상태를 한 번 읽는다. 떠 있으면 요청 0건. 이 빌드가 번호 15 를 말하지 못하면(산타를 못 그림) 묻지 않는다.
    package func loadSantaBossState() async {
        guard context.session.isSignedIn, !santaBossFetchInFlight else { return }
        let protocolNumber = shopProtocolVersion
        guard protocolNumber >= ShopWire.santaBossProtocol else { return }
        santaBossFetchInFlight = true
        let generation = context.generation
        let service = context.service
        defer { if generation == context.generation { santaBossFetchInFlight = false } }
        do {
            let response = try await context.withMobileSessionRetry { session in
                try await service.santaBossState(accessToken: session.accessToken, protocolNumber: protocolNumber)
            }
            guard generation == context.generation else { return }
            applySantaBoss(response.state)
            #if DEBUG
            // 데모 캡처(`-AingCheckDemoSantaBoss open|won`): 상태를 읽은 뒤 판 화면을 한 번 세운다.
            if let mode = SantaBossDemo.mode, mode == "open" || mode == "won", !SantaBossDemo.opened {
                SantaBossDemo.opened = true
                openSantaBoss()
            }
            #endif
        } catch {
            guard generation == context.generation else { return }
            if AuthErrorRules.classify(error) == .cancelled { return }
            // 함수가 없는 서버(바탕을 넣기 전) — 줄을 접는다. 망 오류는 마지막 값을 그대로 둔다(다음 박자가 다시 읽는다).
            if ServerCapability.isMissingFunction(error) { applySantaBoss(nil) }
        }
    }

    /// 상태 반영(바뀔 때만 대입 — 관찰 무효화를 만들지 않게).
    func applySantaBoss(_ state: SantaBossState?) {
        if santaBossState != state { santaBossState = state }
    }

    /// [도전] — 입구가 열려 있을 때만 판 화면을 세운다.
    package func openSantaBoss() {
        guard santaBossRow != nil else { return }
        context.links.games?.presentSantaBoss()
    }

    /// 판 화면이 내려갔다 — 줄의 '잡았어요' · 도전 수를 서버로 맞춘다.
    package func santaBossScreenDidClose() {
        launch { [weak self] in await self?.loadSantaBossState() }
    }

    /// 시작(`event_boss_start`). 실패 낱말은 웹이 아는 넷 + net 으로 접는다(`SantaBossWire.startFailureStatus`).
    package func santaBossStart() async -> SantaBossStartResult {
        guard context.session.isSignedIn else { return .failed("net") }
        let protocolNumber = shopProtocolVersion
        let generation = context.generation
        let service = context.service
        do {
            let response = try await context.withMobileSessionRetry { session in
                try await service.santaBossStart(accessToken: session.accessToken, protocolNumber: protocolNumber)
            }
            guard generation == context.generation else { return .failed("net") }
            applySantaBoss(response.state)
            if response.status == "ok", let token = response.token {
                return SantaBossStartResult(ok: true, status: "ok", token: token, tries: response.state.tries, owned: response.state.owned)
            }
            let status = SantaBossWire.startFailureStatus(response.status)
            // 서버가 꺼 두었다 — 스위치를 다시 읽어 줄을 내린다(다른 게임과 같은 방아쇠).
            if status == "game_off" {
                let switches = context.gameSwitches
                launch { await switches.refresh(force: true) }
            }
            return .failed(status)
        } catch {
            return .failed("net")
        }
    }

    /// 잡기(`event_boss_clear`). 망 오류면 **같은 표로** 두 번까지 다시 보낸다(1초 · 3초 — `SantaBoss.clearRetryDelays`).
    /// 첫 답이 유실된 뒤의 재시도는 `bad_token` 이지만 상태의 owned 가 참이다 — 웹이 owned 로 '잡았어요'를 가린다(BRIDGE §4-2).
    package func santaBossClear(token: String, stats: [String: Int]) async -> (status: String, owned: Bool) {
        let protocolNumber = shopProtocolVersion
        let generation = context.generation
        let service = context.service
        var attempt = 0
        while true {
            do {
                let response = try await context.withMobileSessionRetry { session in
                    try await service.santaBossClear(accessToken: session.accessToken, token: token,
                                                     protocolNumber: protocolNumber, stats: stats)
                }
                guard generation == context.generation else { return ("net", false) }
                let ownedBefore = santaBossState?.owned ?? false
                applySantaBoss(response.state)
                // 산타를 처음 가졌다 — 상점 · 고르기 칸을 '보유'로 세운다(보유는 서버가 말한다).
                if response.state.owned, !ownedBefore { launch { [weak self] in await self?.loadShop() } }
                return (SantaBossWire.clearStatus(response.status), response.state.owned)
            } catch {
                if AuthErrorRules.classify(error) == .cancelled { return ("net", false) }
                guard attempt < SantaBoss.clearRetryDelays.count, generation == context.generation else { return ("net", false) }
                await santaBossRetrySleep(SantaBoss.clearRetryDelays[attempt])
                attempt += 1
            }
        }
    }
}

#if DEBUG
/// 데모 캡처 길(DEBUG 전용) — `-AingCheckDemoSantaBoss open`(상태를 읽은 뒤 판 화면을 세움) · `won`(그 위에서 웹이 판을 저절로 이김).
package enum SantaBossDemo {
    package static var mode: String? { UserDefaults.standard.string(forKey: "AingCheckDemoSantaBoss") }
    /// `-AingCheckDemoSantaBlank YES` — 게임 파일 대신 빈 쪽을 띄운다(웹이 ready 를 안 보냄 → 앱 쪽 예비 ✕ 시험 · 입력 연결 검토 IOS-3).
    package static var blank: Bool { UserDefaults.standard.string(forKey: "AingCheckDemoSantaBlank") == "YES" }
    @MainActor static var opened = false
    /// 실제 터치 시험용 웹 갈고리(UI 시험 `SantaBossPlayUITests`):
    ///  · `-AingCheckDemoSantaProbe YES` — 화면 왼쪽 위에 거의 투명한 한 줄('probe phase=… hp=… hearts=… bx=… plx=… shots=… hits=… paused=… tries=…
    ///    cv=왼,위,너비,높이 xb=… vw=너비,높이')을 0.15초마다 쓴다. 터치는 통과한다(pointer-events none). 시험이 이 줄로 판 상태와 좌표를 읽는다.
    ///    B 판부터 'scr=화면 종류 again=… exit=… start=… sk=x,y,r clr=서버 인정' 도 쓴다(누를 단추 자리 · 게임 좌표 800×450).
    ///    12-22 부터 'pe=누름,옮김,뗌,취소 pl=최근 사건(d·m·u·c + 손가락 번호 · 누름/뗌은 @시각:게임 x,y · >그 사건 뒤 아잉이 목표 x)'
    ///    — 웹이 받은 손가락 사건과 그 결과(입력 연결 검토 B-X2). 게임 처리기 뒤에 붙어(거품) 처리 뒤 목표를 적는다.
    ///  · `-AingCheckDemoSantaGod YES` — 산타 공격에 맞아도 하트가 안 준다(이기는 판 시험용 쉬운 값 — 산타 기운 · 패턴 · 방패는 그대로).
    ///    `FIRST` 면 첫 판만 그렇고 둘째 판부터는 진짜 값(이긴 뒤 [다시 도전] → 지는 판을 한 흐름으로).
    ///  · `-AingCheckDemoSantaQuickHp 3` — 판이 시작될 때마다 산타 기운을 그 값으로(입력 길 짧은 시험용 — 몇 번 맞히면 잡는다).
    package static var userScripts: [String] {
        var scripts: [String] = []
        let defaults = UserDefaults.standard
        if defaults.string(forKey: "AingCheckDemoSantaProbe") == "YES" { scripts.append(probeScript) }
        switch defaults.string(forKey: "AingCheckDemoSantaGod") {
        case "YES": scripts.append("setInterval(function(){if(window.__xg)window.__xg.god(true);},300);")
        case "FIRST": scripts.append(roundScript("g.god(n<=1);"))
        default: break
        }
        let quick = defaults.integer(forKey: "AingCheckDemoSantaQuickHp")
        if quick > 0 { scripts.append(roundScript("if(fresh)g.setHp(\(quick));")) }
        return scripts
    }

    /// 판(phase play)에 새로 들어설 때마다 센다 — `n`(몇째 판) · `fresh`(막 들어섬). 진 뒤 글은 0.9초 넘게 서 있어 0.1초 간격이 놓치지 않는다.
    static func roundScript(_ body: String) -> String {
        "(function(){var n=0,lp='';setInterval(function(){var g=window.__xg;if(!g)return;var ph=g.st().phase,fresh=ph==='play'&&lp!=='play';"
            + "if(fresh)n++;lp=ph;\(body)},100);})();"
    }

    static let probeScript = """
    (function(){var d=document.createElement('div');d.id='probe';\
    d.setAttribute('style','position:fixed;left:2px;top:2px;font-size:8px;line-height:9px;color:rgba(255,255,255,0.03);pointer-events:none;z-index:99;white-space:nowrap');\
    document.body.appendChild(d);var ev={d:0,m:0,u:0,c:0},pl=[];['pointerdown','pointermove','pointerup','pointercancel'].forEach(function(t){\
    document.addEventListener(t,function(e){var k=t.charAt(7),n=k+(e.pointerId%1000);ev[k]++;var c=document.getElementById('c'),r=c?c.getBoundingClientRect():null;\
    if(k!=='m'){n+='@'+Math.round(e.timeStamp%100000)+':'+(r?Math.round((e.clientX-r.left)/r.width*800):0)+','+(r?Math.round((e.clientY-r.top)/r.height*450):0);}\
    var g=window.__xg;n+='>'+(g&&g.ptr()!==null?Math.round(g.ptr()):'-');if(k!=='m'||pl[pl.length-1]!==n)pl.push(n);if(pl.length>200)pl.shift();});});\
    function R(e){if(!e)return '0,0,0,0';var r=e.getBoundingClientRect();return [r.left,r.top,r.width,r.height].map(Math.round).join(',');}\
    setInterval(function(){var g=window.__xg;if(!g)return;var s=g.st(),t=g.stats();\
    d.textContent='probe phase='+s.phase+' hp='+Math.round(s.hp)+' hearts='+s.hearts+' bx='+Math.round(s.bx)+' plx='+Math.round(s.plx)+\
    ' shots='+t.shots+' hits='+t.hits+' paused='+(g.paused()?1:0)+' tries='+g.tries()+' cv='+R(document.getElementById('c'))+\
    ' xb='+R(document.getElementById('x'))+' vw='+window.innerWidth+','+window.innerHeight+U(g);},150);\
    function U(g){if(!g.ui)return '';var u=g.ui(),o=u.geo||{},c=g.clr&&g.clr(),t=' scr='+(u.scr||'-');\
    ['again','exit','start'].forEach(function(k){if(o[k])t+=' '+k+'='+o[k].join(',');});\
    return t+' sk='+u.skill.join(',')+' clr='+(c?c.status:'-')+' pe='+ev.d+','+ev.m+','+ev.u+','+ev.c+' pl='+pl.join('.');}})();
    """
    /// 웹 시험 갈고리(`window.__xg` — santa-web-test.js 와 같은 것)로 시작 → 맞지 않는 몸으로 잡기까지.
    package static let autoWinScript = """
    (function(){var g=window.__xg;if(!g)return;g.act();setTimeout(function(){g.god(true);var n=0;\
    while(g.st().phase==='play'&&n<18000){g.setPtr(g.st().bx);if(n%9===0)g.act();g.step(1/60);n++;}g.god(false);},900);})();
    """
}
#endif
