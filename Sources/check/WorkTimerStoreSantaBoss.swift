import CheckCore
import Foundation

// MARK: - 산타 보스전 — 맥 배선(12-21 · 대표 #d_DsRR0MIxBrlY "이 그림으로 정하고 세 기기 만들기로 넘어가기")
//
// 입구는 미션 화면 맨 위 '크리스마스 이벤트' 묶음의 산타 줄 하나(`EventMissionSectionView` — 순록 근무 미션 줄과 같은 뼈대 · 같은 높이).
// 줄은 서버 `event_boss_state` 가 open ∧ off 아님 ∧ 업데이트 필요 아님이고 게임 스위치에 `santa_boss` 가 없을 때만 선다.
// [도전] → 게임 창(`SantaBossWindowController` — 웹뷰에 번들 `santa-boss.html`). 서버 호출 · 표(token)는 여기와 창이 쥔다(웹은 모른다).
// 상태 읽기는 도전 미션 조회 박자(`refreshAchievements`)에 같이 나간다 — 새 타이머 없음.

/// 미션 화면 산타 줄에 그릴 것(입구가 열렸을 때만 있다).
struct SantaBossRowModel: Equatable, Sendable {
    let owned: Bool
    let until: String
}

/// 시작 결과(창이 웹에 `started` 로 옮긴다).
struct SantaBossStartResult: Equatable, Sendable {
    let ok: Bool
    let status: String
    let token: String?
    let tries: Int?
    let owned: Bool?
}

extension WorkTimerStore {
    /// 산타 줄(입구가 닫혔으면 nil — 로그인 전 · 상태 모름 · 기간 밖 · 꺼짐 · 업데이트 필요).
    var santaBossRow: SantaBossRowModel? {
        guard session != nil, let state = santaBossState, state.isEntryOpen(switchOff: gameSwitches.off) else { return nil }
        return SantaBossRowModel(owned: state.owned, until: SantaBossWire.untilLabel(endsAt: state.endsAt))
    }

    /// 행사 상태를 한 번 읽는다. 떠 있으면 요청 0건(nil).
    @discardableResult
    func refreshSantaBossState() -> Task<Void, Never>? {
        guard session != nil, santaBossFetchTask == nil else { return nil }
        let generation = sessionGeneration
        let protocolNumber = shopProtocolVersion
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { if generation == self.sessionGeneration { self.santaBossFetchTask = nil } }
            do {
                let response = try await self.withSessionRetry { activeSession in
                    try await self.service.santaBossState(accessToken: activeSession.accessToken, protocolNumber: protocolNumber)
                }
                guard generation == self.sessionGeneration else { return }
                self.lastSantaBossFetchAt = self.clock()
                self.applySantaBoss(response.state)
            } catch {
                guard generation == self.sessionGeneration else { return }
                // 함수가 없는 서버(바탕을 넣기 전) — 줄을 접는다. 망 오류는 마지막 값을 그대로 둔다(다음 박자가 다시 읽는다).
                if let known = error as? SupabaseWorkServiceError, BlockReportRules.isMissingFunction(known) {
                    self.lastSantaBossFetchAt = self.clock()
                    self.applySantaBoss(nil)
                }
            }
        }
        santaBossFetchTask = task
        return task
    }

    /// 팝오버를 연 순간(12-23 — 오른쪽 줄 [산타] 칸이 홈에 서면서 생긴 길). 도전 미션 박자는 근무 밖에서 안 돌아, 로그인 때 못 읽었거나
    /// 행사가 끝난 뒤에도 칸이 굳을 수 있다. 상태를 모르거나 행사 기간 중(서버가 잠깐 꺼 둔 때 포함)일 때만 묻고, 마지막 답에서 10분이 안
    /// 지났으면 요청 0건이다. 실패한 읽기는 세지 않는다(다음에 열 때 바로 다시 묻는다).
    func refreshSantaBossStateForMenu() {
        if let state = santaBossState, state.phase != .open { return }
        if let last = lastSantaBossFetchAt, clock().timeIntervalSince(last) < Self.santaBossMenuRefreshSeconds { return }
        refreshSantaBossState()
    }

    static let santaBossMenuRefreshSeconds: TimeInterval = 600

    /// 상태 반영(바뀔 때만 대입 — 관찰 무효화를 만들지 않게).
    func applySantaBoss(_ state: SantaBossState?) {
        if santaBossState != state { santaBossState = state }
    }

    /// [도전] — 게임 창을 열고 팝오버를 내린다.
    func openSantaBoss() {
        SantaBossWindowController.shared.show(store: self)
        WindowTopAnchor.dismissMenuPopover()
    }

    /// 시작(`event_boss_start`). 실패 낱말은 웹이 아는 넷 + net 으로 접는다(`SantaBossWire.startFailureStatus`).
    func santaBossStart() async -> SantaBossStartResult {
        // 클라우드 맥 실제 조작 시험(`--check-play-probe santa`)에서만 — 서버 대신 시험 문이 답한다(맥 앱스토어 판 · 평소엔 nil).
        if let fake = CheckPlaySanta.fakeStart() { return fake }
        guard session != nil else { return SantaBossStartResult(ok: false, status: "net", token: nil, tries: nil, owned: nil) }
        let protocolNumber = shopProtocolVersion
        do {
            let response = try await withSessionRetry { activeSession in
                try await self.service.santaBossStart(accessToken: activeSession.accessToken, protocolNumber: protocolNumber)
            }
            applySantaBoss(response.state)
            if response.status == "ok", let token = response.token {
                return SantaBossStartResult(ok: true, status: "ok", token: token, tries: response.state.tries, owned: response.state.owned)
            }
            let status = SantaBossWire.startFailureStatus(response.status)
            // 서버가 꺼 두었다 — 스위치를 다시 읽어 줄을 내린다(다른 게임과 같은 방아쇠).
            if status == "game_off" { refreshGameSwitches(force: true) }
            return SantaBossStartResult(ok: false, status: status, token: nil, tries: nil, owned: nil)
        } catch {
            return SantaBossStartResult(ok: false, status: "net", token: nil, tries: nil, owned: nil)
        }
    }

    /// 잡기(`event_boss_clear`). 망 오류면 **같은 표로** 두 번까지 다시 보낸다(1초 · 3초 — `SantaBoss.clearRetryDelays`).
    /// 첫 답이 유실된 뒤의 재시도는 `bad_token` 이지만 상태의 owned 가 참이다 — 웹이 owned 로 '잡았어요'를 가린다(BRIDGE §4-2).
    func santaBossClear(token: String, stats: [String: Int]) async -> (status: String, owned: Bool) {
        if let fake = CheckPlaySanta.fakeClear(token: token, stats: stats) { return fake }
        let protocolNumber = shopProtocolVersion
        var attempt = 0
        while true {
            do {
                let response = try await withSessionRetry { activeSession in
                    try await self.service.santaBossClear(accessToken: activeSession.accessToken, token: token,
                                                          protocolNumber: protocolNumber, stats: stats)
                }
                let ownedBefore = santaBossState?.owned ?? false
                applySantaBoss(response.state)
                // 산타를 처음 가졌다 — 상점 · 고르기 칸을 '보유'로 세운다(보유는 서버가 말한다).
                // 먼저 떠난 상점 조회가 아직 오는 중이면 그 낡은 답(산타 없음)이 이 보유를 덮지 않게 변이로 적고 다시 읽는다(검토 F5).
                if response.state.owned, !ownedBefore { noteShopMutation(); loadShopState() }
                return (SantaBossWire.clearStatus(response.status), response.state.owned)
            } catch {
                if case .cancelled = classifyAuthError(error) { return ("net", false) }
                guard attempt < SantaBoss.clearRetryDelays.count else { return ("net", false) }
                try? await Task.sleep(for: .seconds(SantaBoss.clearRetryDelays[attempt]))
                attempt += 1
            }
        }
    }
}
