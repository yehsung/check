import CheckCore
import SwiftUI

// 맥 셋째 판 · 미니게임 창 — 같이 하기 줄 둘째 줄 · 판 중 자물쇠(인계 §4-4-1 `minigame-hub` #1 · #2 · #4).
// 대표 12-12 원문 "전체적으로 지저분하게 너무 많은 정보 다 표시할려고 하는 경향이 있어" · 결재 #d_UMZl7FceLmbN.
//
// 이 파일이 지키는 것:
//  ① 줄 둘째 줄은 둘뿐이다 — 받은 신청 '민수 · 48초'(빨강) · 창을 닫은 내 판 '대결 중'(초록). 둘이 겹치면 받은 신청이 앞선다.
//     기다리기만 하면 되는 '내 차례' · '내 방' · '보낸 신청' · 놓친 신청은 줄에 띄우지 않는다(내 방 · 보낸 신청은 그 대기창 안).
//  ② 혼자 판이 도는 동안(정지 아님) 같이 하기는 잠기되 **까닭은 제목 옆 자물쇠 말풍선**에만 둔다. 신청이 온 줄만 밝게 남아 누를 수 있다
//     (누르면 그 대기창이 열리고 미니게임 창이 내려가며 판이 멈춘다 — 정지 중 문을 누른 것과 같은 길).
//     자물쇠는 그룹 게임 잠그기(`lock.fill` — 대기창 줄 · 신청 띠)와 모양을 가른다: 테두리 자물쇠(`lock`) · 같이 하기 제목 옆 한 곳.
//  ③ 남은 초는 잎(`MiniGameDoorLineText`)만 읽는다 — 창 몸(`CheckMiniGameWindowView`)은 시계를 읽지 않는다(V0367 계약).
//  색은 `CheckTheme` 그대로(새 색 없음).

/// 같이 하기 줄 둘째 줄 한 벌.
enum MiniGameDoorLine: Equatable, Sendable {
    /// 받은 신청 — 보낸 사람 · 끝나는 시각(모르면 nil — 이름만).
    case invite(name: String, expiresAt: Date?)
    /// 창을 닫은 내 판(끝나지 않음).
    case live

    var isInvite: Bool {
        if case .invite = self { return true }
        return false
    }
}

/// 미니게임 창 셋째 판 글(한 곳).
enum MiniGameHubText {
    static let live = "대결 중"
    /// 같이 하기 제목 옆 자물쇠 말풍선(둘째 판의 제목 옆 글을 말풍선 안으로 — 인계 §4-4-1 '뺀 정보가 가는 곳').
    static let lockHelp = "판 중엔 잠겨요 · 멈추면 열려요"
    static let someone = "상대"
    /// '민수 · 48초' 의 이름 쪽(빈 이름은 '상대').
    static func inviteName(_ raw: String?) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? someone : trimmed
    }
    /// '48초' 한 꼴(맨 위 신청 띠와 같은 글 — `TopBannerText.countdown`).
    static func remaining(_ seconds: Double) -> String { TopBannerText.countdown(seconds) }
}

/// 문마다 둘째 줄(없으면 줄이 한 줄 — 지금 그대로). 스토어의 판 · 받은 신청에서 만든다 — 새 조회 없음 · 시계를 읽지 않는다.
struct MiniGameDoorLines: Sendable {
    var lines: [MiniGameDuelDoor: MiniGameDoorLine] = [:]
    /// 남은 초를 셀 때의 지금을 고정한다(시험 전용 · 앱은 nil = 잎이 그때그때 시계를 읽는다).
    var fixedNow: Date? = nil

    subscript(door: MiniGameDuelDoor) -> MiniGameDoorLine? { lines[door] }

    init(_ lines: [MiniGameDuelDoor: MiniGameDoorLine] = [:], fixedNow: Date? = nil) {
        self.lines = lines
        self.fixedNow = fixedNow
    }

    /// 스토어에서 만든다. 받은 신청 점(`MiniGameDuelInvites`)이 선 문만 신청 줄을 단다 — 점과 줄이 갈리지 않게 한 술어.
    /// '대결 중'은 수를 두고 기다리는 네 게임(오목 · 체스 · 아잉 뒤집기 · 알까기)만 본다 — 팝오버 판 계속 띠와 같은 범위 · 같은 까닭
    /// (실시간 판은 상태가 초마다 여러 번 바뀌어 여기서 읽으면 창이 그 빠르기로 다시 그려진다).
    @MainActor
    init(store: WorkTimerStore, invites: MiniGameDuelInvites) {
        var out: [MiniGameDuelDoor: MiniGameDoorLine] = [:]
        func expiry(_ seconds: Double?) -> Date? { seconds.map { Date(timeIntervalSince1970: $0) } }
        if invites.gomoku, let i = store.gomoku.bannerInvite {
            out[.gomoku] = .invite(name: MiniGameHubText.inviteName(i.peer.displayName), expiresAt: i.expiresAt)
        }
        if invites.chess, let i = store.chess.visibleIncoming {
            out[.chess] = .invite(name: MiniGameHubText.inviteName(i.peer.displayName), expiresAt: i.expiresAt)
        }
        if invites.tetris, let i = store.tetris.visibleIncoming {
            out[.tetris] = .invite(name: MiniGameHubText.inviteName(i.peer.displayName), expiresAt: i.expiresAt)
        }
        if invites.rummy, let r = store.rummy.incomingInvites.first {
            out[.rummy] = .invite(name: MiniGameHubText.inviteName(r.host?.displayName), expiresAt: expiry(TopBannerOrder.expiry(r)))
        }
        if invites.reversi, let i = store.reversi.visibleIncoming {
            out[.reversi] = .invite(name: MiniGameHubText.inviteName(i.peer.displayName), expiresAt: i.expiresAt)
        }
        if invites.mahjong, let r = store.mahjong.visibleInvites.first {
            out[.mahjong] = .invite(name: MiniGameHubText.inviteName(r.host?.displayName), expiresAt: expiry(TopBannerOrder.expiry(r)))
        }
        if invites.crossyDuel, let i = store.crossyDuel.visibleIncoming {
            out[.crossyDuel] = .invite(name: MiniGameHubText.inviteName(i.peer.displayName), expiresAt: i.expiresAt)
        }
        if invites.alkkagi, let i = store.alkkagi.visibleIncoming {
            out[.alkkagi] = .invite(name: MiniGameHubText.inviteName(i.opponent.displayName), expiresAt: expiry(TopBannerOrder.expiry(i)))
        }
        if invites.yut, let r = store.yut.visibleInvites.first {
            out[.yut] = .invite(name: MiniGameHubText.inviteName(r.host?.name), expiresAt: expiry(TopBannerOrder.expiry(r)))
        }
        if invites.tug, let r = store.tug.visibleInvites.first {
            out[.tug] = .invite(name: MiniGameHubText.inviteName(r.from?.displayName), expiresAt: expiry(TopBannerOrder.expiry(r)))
        }
        if invites.hillDuel, let r = store.hillDuel.visibleInvites.first {
            out[.hillDuel] = .invite(name: MiniGameHubText.inviteName(r.from?.displayName), expiresAt: expiry(TopBannerOrder.expiry(r)))
        }
        if invites.bumpSoccer, let r = store.bumpSoccerDuel.visibleInvites.first {
            out[.bumpSoccer] = .invite(name: MiniGameHubText.inviteName(r.from?.displayName), expiresAt: expiry(TopBannerOrder.expiry(r)))
        }
        // 점은 섰는데 신청 줄을 못 꺼낸 문(목록 꼴이 다른 게임) — 이름 없이 '상대'로 선다(점과 줄이 갈리지 않게).
        for door in MiniGameDuelDoor.allCases where invites[door] && out[door] == nil {
            out[door] = .invite(name: MiniGameHubText.someone, expiresAt: nil)
        }
        if store.isSignedIn {
            if out[.gomoku] == nil, !store.gomoku.isWindowVisible, let m = store.gomoku.match, !m.isFinished { out[.gomoku] = .live }
            if out[.chess] == nil, !store.chess.isWindowVisible, let m = store.chess.match, !m.isFinished { out[.chess] = .live }
            if out[.reversi] == nil, !store.reversi.isWindowVisible, let m = store.reversi.match, !m.isFinished { out[.reversi] = .live }
            if out[.alkkagi] == nil, !store.alkkagi.isWindowVisible, let m = store.alkkagi.match, m.phase != .finished {
                out[.alkkagi] = .live
            }
        }
        self.init(out)
    }
}

private struct MiniGameDoorLinesKey: EnvironmentKey {
    static let defaultValue = MiniGameDoorLines()
}

private struct MiniGameDoorsLockedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// 같이 하기 줄 둘째 줄(사이드바가 내린다 · 줄이 제 문으로 꺼낸다). 다른 자리의 줄에는 비어 있다.
    var miniGameDoorLines: MiniGameDoorLines {
        get { self[MiniGameDoorLinesKey.self] }
        set { self[MiniGameDoorLinesKey.self] = newValue }
    }

    /// 혼자 판이 도는 중이라 같이 하기가 잠겼다 — 신청이 온 줄만 밝게 남는다(§4-4-1 #4).
    var miniGameDoorsLocked: Bool {
        get { self[MiniGameDoorsLockedKey.self] }
        set { self[MiniGameDoorsLockedKey.self] = newValue }
    }
}

/// 같이 하기 줄 둘째 줄(잎) — '민수 · 48초'(빨강) · '대결 중'(초록). 남은 초를 읽는 곳은 여기 하나다.
struct MiniGameDoorLineText: View {
    let line: MiniGameDoorLine
    /// nil = 시계를 읽는다(앱). 시험은 고정한다.
    var fixedNow: Date? = nil
    @Environment(\.controlActiveState) private var controlActiveState

    static let font = Font.system(size: 10, weight: .semibold)

    var body: some View {
        switch line {
        case .live:
            Text(MiniGameHubText.live)
                .font(Self.font)
                .foregroundStyle(CheckTheme.working)
                .lineLimit(1)
        case let .invite(name, expiresAt):
            HStack(spacing: 0) {
                Text(name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let expiresAt {
                    TimelineView(.animation(minimumInterval: 1, paused: controlActiveState == .inactive)) { _ in
                        Text(" · " + MiniGameHubText.remaining(expiresAt.timeIntervalSince(fixedNow ?? Date())))
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
            }
            .font(Self.font)
            .foregroundStyle(CheckTheme.danger)
        }
    }
}

/// 같이 하기 제목 옆 자물쇠(판 중에만) — 까닭은 말풍선. 그룹 게임 잠그기의 `lock.fill` 과 모양을 가른 테두리 자물쇠다.
struct MiniGameDoorsLockMark: View {
    static let symbol = "lock"

    var body: some View {
        Image(systemName: Self.symbol)
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(CheckTheme.secondaryText)
            .frame(width: 14, height: 14)
            .contentShape(Rectangle())
            .checkTooltip(MiniGameHubText.lockHelp)
            .accessibilityLabel(MiniGameHubText.lockHelp)
    }
}
