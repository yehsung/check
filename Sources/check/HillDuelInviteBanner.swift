import AppKit
import SwiftUI
import CheckCore

// 아잉 언덕 드라이브 1:1 — **창 밖에서 아는 표면**(메뉴바 점 · 팝오버 배너 · 캐릭터 말풍선)의 문구와 배너 부품 · 미니게임 사이드바 문.
//
// 줄다리기 `TugInviteBanner` 를 베끼고 문구만 바꿨다. 신청이 1분이라 남은 초는 세지 않는다(만료는 스토어 `pruneExpiredInvites` 가
// 걷는다 — 이 파일은 시계를 읽지 않는다). 스토어의 공개 표면(`visibleInvites` · `hasIncomingInvite` · `respond` · `openWindow` ·
// `isWorking` · `doorOpen`)만 읽는다.

/// 창 밖 문구 — 배너 · 말풍선 · 메뉴바 점이 **한 곳**에서 읽는다. 게임 이름은 코어 `HillDuelNoticeText` 하나다.
enum HillDuelInviteText {
    static let gameName = HillDuelNoticeText.title
    /// 메뉴바 점 보이스오버 사유.
    static var dotReason: String { HillDuelNoticeText.dotReason }
    static let accept = "수락"
    static let accepting = "수락 중…"
    static let decline = "거절"
    static let open = "열기"
    static var acceptHelp: String { "신청을 받고 \(gameName) 창을 열어요" }
    static var openHelp: String { "대답하지 않고 \(gameName) 창에서 먼저 봐요" }

    /// 배너 첫 줄: '구름빵님의 1:1 언덕 드라이브 신청'(코어 `HillDuelNoticeText.inviteTitle` — 세 기기 창 밖 글, 12-07 결정 H6).
    static func bannerTitle(name: String?) -> String { HillDuelNoticeText.inviteTitle(name: name) }
    /// 배너 둘째 줄: '판돈 5루비 · 이기면 +5' · 판돈 없으면 '판돈 없이'(코어 `HillDuelNoticeText.inviteSubtitle`).
    static func bannerSubtitle(stake: Int) -> String { HillDuelNoticeText.inviteSubtitle(stake: stake) }

    /// 신청 말풍선(접기 — 마작 · 윷 · 줄다리기 말풍선과 같은 규칙): 이름 있는 꼴(배너 첫 줄과 같은 글) → 이름 없는 꼴(메뉴바 점 사유와 같은 글).
    static func bubbleText(name: String?) -> String {
        let shortName = OverlayMessageBubble.clippedName(HillDuelNoticeText.displayName(name))
        let full = HillDuelNoticeText.inviteTitle(name: shortName)
        if OverlayMessageBubble.fitsCapsule(full) { return full }
        return HillDuelNoticeText.dotReason
    }

    /// 판 시작 말풍선의 마지막 접기 — '1:1 언덕 드라이브 출발!'(게임 이름은 코어 `title` 하나 · 아이폰 게임 탭 카드 이름과 같은 차례.
    /// 옛 '언덕 드라이브 1:1 출발!'은 이름 차례가 거꾸로였다).
    static var startFallback: String { "\(HillDuelNoticeText.title) \(HillDuelNoticeText.go)" }

    /// 판 시작 말풍선(창이 안 보이거나 가려졌을 때만 — 스토어 규칙 1).
    static func startBubbleText(name: String?) -> String {
        let shortName = OverlayMessageBubble.clippedName(HillDuelNoticeText.displayName(name))
        let full = HillDuelNoticeText.matchStarted(shortName)
        if OverlayMessageBubble.fitsCapsule(full) { return full }
        return startFallback
    }
}

/// 팝오버의 **받은 언덕 드라이브 1:1 신청 배너** — 다른 대결 배너와 모양 · 높이(92)가 같다.
struct HillDuelInviteBanner: View {
    let room: HillDuelInviteRow
    var isBusy: Bool = false
    let onJoin: () -> Void
    let onDecline: () -> Void
    var onOpen: (() -> Void)? = nil
    /// 〔GGL §4-3〕 수락이 `game_blocked` 로 거절됐거나 내 그룹이 언덕을 막았으면 까닭 — 둘째 줄이 자물쇠 + 까닭이 되고 [수락]을 뺀다
    /// ([거절] · [열기]만). 높이(92)는 그대로다. nil 이면 지금과 같다.
    var blockReason: String? = nil

    /// 두 줄 — '구름빵님의 1:1 언덕 드라이브 신청' / '판돈 5루비 · 이기면 +5'(판돈 없으면 '판돈 없이'). 아이폰 받은 신청 카드 글에 게임 이름을
    /// 넣은 창 밖 글(12-07 결정 H6 — 안드로이드 게임 탭 칩 · 알림과 같은 코어 글).
    var title: String { HillDuelInviteText.bannerTitle(name: room.from?.displayName) }
    var subtitle: String { HillDuelInviteText.bannerSubtitle(stake: room.stake) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: HillDuelEntryIcon.resolved)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if let blockReason {
                        Label(blockReason, systemImage: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(CheckTheme.secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    } else {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundStyle(CheckTheme.secondaryText)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
            }
            HStack(spacing: 8) {
                if blockReason == nil {
                    HillDuelBannerButton(title: isBusy ? HillDuelInviteText.accepting : HillDuelInviteText.accept, primary: true,
                                         action: onJoin)
                        .checkTooltip(HillDuelInviteText.acceptHelp)
                        .disabled(isBusy)
                }
                HillDuelBannerButton(title: HillDuelInviteText.decline, primary: false, action: onDecline)
                    .disabled(isBusy)
                if let onOpen {
                    HillDuelBannerButton(title: HillDuelInviteText.open, primary: false, action: onOpen)
                        .checkTooltip(HillDuelInviteText.openHelp)
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(CheckTheme.accent.opacity(0.16))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(CheckTheme.accent.opacity(0.45), lineWidth: 1))
        )
    }
}

private struct HillDuelBannerButton: View {
    let title: String
    let primary: Bool
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(.bold))
                .foregroundStyle(primary ? Color.white : CheckTheme.accent)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(primary ? CheckTheme.accent : CheckTheme.accent.opacity(0.14))
                        .overlay(RoundedRectangle(cornerRadius: 8)
                            .stroke(CheckTheme.accent.opacity(primary ? 0 : 0.45), lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.5)
    }
}

// MARK: - 미니게임 사이드바 문

enum HillDuelEntryIcon {
    /// 혼자 판(`MiniGameKind.hill.icon` — car.side.fill)과 다른 기호여야 사이드바에서 둘이 갈린다.
    static let symbol = "flag.checkered.2.crossed"
    static let fallbackSymbol = "car.2.fill"

    @MainActor
    static var resolved: String {
        NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil ? symbol : fallbackSymbol
    }
}

/// 미니게임 창 사이드바의 언덕 드라이브 1:1 문. **서버 문이 열렸을 때만** 사이드바가 세운다(`HillDuelStore.doorOpen`).
struct MiniGameHillDuelEntryButton: View {
    static let title = HillDuelNoticeText.title
    static let help = HillDuelNoticeText.sidebarHelp

    var hasInvite: Bool = false
    /// 〔GGL〕 내 그룹이 언덕을 막았고 하던 판이 없으면 까닭 — 줄 끝 자물쇠 · 흐림 0.55 · 말풍선 까닭(스토어가 문을 열지 않는다).
    var lockReason: String? = nil
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: HillDuelEntryIcon.resolved, tint: CheckTheme.accent, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, lockReason: lockReason, action: action)
    }
}
