import CheckCore
import CheckMobileShared
import Foundation
#if os(iOS)
import SwiftUI
#endif

// 〔1.0.25 · B06〕 대결 신청 알림을 누르면 그 신청이 아직 살아 있는지 서버에 묻고, 끝났으면 한 줄로 알린다 — 결재 #d_yuLrfv05dBWP "지금 하기".
// 그 전에는 알림이 그 게임 로비만 열고 판 id 를 버렸다(`routeStep` 의 `.duelInvite(game, _)`) — 이미 취소 · 만료 · 수락된 신청이면
// 아무 안내 없이 빈 받은 칸만 보였다. 살아 있는 신청은 로비 받은 칸에 그대로 서고(그 판으로 바로), 이미 판이 됐으면 판 화면이 선다.
//
// 판정은 **서버의 새 답 하나**로만 한다 — 읽기가 실패했거나 · 모양이 틀렸거나 · 모르는 게임이면 아무 말도 하지 않는다(끝났다고 지어내지 않는다).
//  · 체스 · 테트리스 · 뒤집기 · 길건너: 그 게임 로비 읽기(`*_lobby`)를 한 번 더 부른다(스토어 조회와 겹쳐도 화면 상태는 스토어 몫 그대로).
//  · 알까기: 공개 읽기가 없어 스토어 로비를 새로 읽고, 그 바퀴가 실제로 돌았고(`lastLobbyRequestAt` 이 움직임) 실패가 아닐 때만 본다.
//  · 큐브 · 마작은 방 초대라 이 일 밖(로비가 열리는 지금 그대로).
//  · 체스 로비는 받은 신청을 **하나만** 말한다(`incoming_match_id`) — 다른 신청이 보이면 우리 것이 가려졌을 수 있어 '모름'.

/// 알림으로 연 신청의 처지.
package enum GamesDuelInviteFate: Equatable, Sendable {
    /// 아직 받은 칸에 있다.
    case live
    /// 이미 판이 됐다(다른 기기에서 수락 등) — 판 화면이 선다.
    case playing
    /// 취소 · 만료 · 거절 · 끝난 판 — 한 줄로 알린다.
    case ended
}

package enum GamesDuelInviteRules {
    /// 끝난 신청 한 줄(인계 B06 글 그대로).
    package static let endedText = "이미 끝난 신청이에요"
    /// 한 줄이 떠 있는 시간(초).
    package static let noticeSeconds: Double = 3

    /// 이 알림을 확인하는 게임인가(1:1 대결 다섯 — 방 초대 둘은 아니다).
    package static func probes(_ game: AingRoute.DuelGame) -> Bool {
        switch game {
        case .chess, .tetris, .reversi, .crossy, .alkkagi: return true
        case .rummy, .mahjong: return false
        }
    }

    /// 서버 답 → 처지. `incoming` 은 받은 신청 id 들, `activeID` 는 지금 흐르는 내 판. `listIsPartial` 이면(체스) 다른 신청이 보일 때 모름(nil).
    package static func fate(matchID: String, incoming: [String], activeID: String?, listIsPartial: Bool) -> GamesDuelInviteFate? {
        let id = matchID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !id.isEmpty else { return nil }
        if activeID?.lowercased() == id { return .playing }
        let ids = incoming.map { $0.lowercased() }
        if ids.contains(id) { return .live }
        if listIsPartial, !ids.isEmpty { return nil }
        return .ended
    }
}

extension GamesStore {
    /// 알림으로 연 신청을 확인하기 시작한다(앞 확인은 접는다). `routeStep` 이 그 게임 화면을 쌓을 때만 부른다.
    func startDuelInviteProbe(_ game: AingRoute.DuelGame, matchID: String) {
        duelInviteProbe?.cancel()
        duelInviteProbe = nil
        if duelInviteNotice != nil { duelInviteNotice = nil }
        guard GamesDuelInviteRules.probes(game), context.session.isSignedIn else { return }
        let generation = context.generation
        duelInviteProbe = Task { @MainActor [weak self] in
            guard let self else { return }
            let fate = await self.probeDuelInvite(game, matchID: matchID)
            guard !Task.isCancelled, generation == self.context.generation else { return }
            self.duelInviteProbe = nil
            if fate == .ended { self.duelInviteNotice = GamesDuelInviteRules.endedText }
        }
    }

    /// 서버에 새로 묻는다. 실패 · 모양 오류 · 확인하지 않는 게임 → nil(아무 말도 하지 않는다).
    private func probeDuelInvite(_ game: AingRoute.DuelGame, matchID: String) async -> GamesDuelInviteFate? {
        let context = context
        let service = context.service
        do {
            switch game {
            case .chess:
                let lobby = try await context.withMobileSessionRetry { try await service.chessLobby(accessToken: $0.accessToken) }
                guard lobby.status == .ok, let me = lobby.me else { return nil }
                return GamesDuelInviteRules.fate(matchID: matchID, incoming: [me.incomingMatchId].compactMap { $0 },
                                                 activeID: me.activeMatchId, listIsPartial: true)
            case .tetris:
                let lobby = try await context.withMobileSessionRetry { try await service.tetrisLobby(accessToken: $0.accessToken) }
                guard lobby.status == .ok, let me = lobby.me, let rows = me.incoming else { return nil }
                return GamesDuelInviteRules.fate(matchID: matchID, incoming: rows.compactMap(\.matchId),
                                                 activeID: me.activeMatchId, listIsPartial: false)
            case .reversi:
                let lobby = try await context.withMobileSessionRetry { try await service.reversiLobby(accessToken: $0.accessToken) }
                guard lobby.status == .ok, let me = lobby.me, let rows = me.incoming else { return nil }
                return GamesDuelInviteRules.fate(matchID: matchID, incoming: rows.compactMap(\.matchId),
                                                 activeID: me.activeMatchId, listIsPartial: false)
            case .crossy:
                let lobby = try await context.withMobileSessionRetry {
                    try await service.crossyDuelLobby(accessToken: $0.accessToken, users: false)
                }
                guard lobby.status == .ok, let me = lobby.me, let rows = me.incoming else { return nil }
                return GamesDuelInviteRules.fate(matchID: matchID, incoming: rows.compactMap(\.matchId),
                                                 activeID: me.activeMatchId, listIsPartial: false)
            case .alkkagi:
                let store = alkkagi
                let mark = store.lastLobbyRequestAt
                await store.refreshLobby()
                // 그 바퀴가 실제로 돌지 않았거나(겹친 조회에 합쳐짐 · 로그아웃) 실패했으면 들고 있는 목록이 낡았을 수 있다.
                guard store.lastLobbyRequestAt != mark, !store.lobbyLoadFailed else { return nil }
                return GamesDuelInviteRules.fate(matchID: matchID, incoming: store.incoming.map(\.id),
                                                 activeID: store.state?.id, listIsPartial: false)
            case .rummy, .mahjong:
                return nil
            }
        } catch {
            return nil
        }
    }
}

#if os(iOS)
/// 게임 탭 위 짧은 한 줄(`GamesStore.duelInviteNotice`) — 그룹 화면 안내와 같은 꼴 · 3초 뒤 스스로 지운다.
struct GamesDuelInviteNoticeOverlay: ViewModifier {
    let store: GamesStore

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let text = store.duelInviteNotice {
                Text(text)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(Capsule().fill(Color.black.opacity(0.8)))
                    .padding(.horizontal, MobileTheme.sideMargin)
                    .padding(.bottom, 24)
                    .transition(.opacity)
                    .task(id: text) {
                        try? await Task.sleep(for: .seconds(GamesDuelInviteRules.noticeSeconds))
                        if store.duelInviteNotice == text { withAnimation { store.duelInviteNotice = nil } }
                    }
                    .accessibilityAddTraits(.isStaticText)
            }
        }
        .animation(.snappy, value: store.duelInviteNotice)
    }
}
#endif
