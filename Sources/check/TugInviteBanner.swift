import AppKit
import SwiftUI
import CheckCore

// 아잉 줄다리기 — **창 밖에서 아는 표면**(메뉴바 점 · 팝오버 배너 · 캐릭터 말풍선)의 문구와 배너 부품 · 미니게임 사이드바 문.
//
// 윷 `YutInviteBanner`(마작 배너 꼴)를 베끼고 문구만 바꿨다. 신청이 1분이라 남은 초는 세지 않는다(만료는 스토어 `pruneExpiredInvites` 가
// 걷는다 — 이 파일은 시계를 읽지 않는다). 스토어의 공개 표면(`visibleInvites` · `hasIncomingInvite` · `respond` · `openWindow` ·
// `isWorking`)만 읽는다.

/// 창 밖 문구 — 배너 · 말풍선 · 메뉴바 점이 **한 곳**에서 읽는다. 게임 이름은 코어 `TugNoticeText.title` 하나다.
enum TugInviteText {
    static let gameName = TugNoticeText.title
    /// 메뉴바 점 보이스오버 사유.
    static var dotReason: String { TugNoticeText.dotReason }
    static let accept = "수락"
    static let accepting = "수락 중…"
    static let decline = "거절"
    static let open = "열기"
    static var acceptHelp: String { "신청을 받고 \(gameName) 창을 열어요" }
    static var openHelp: String { "대답하지 않고 \(gameName) 창에서 먼저 봐요" }

    /// 배너 첫 줄: "OO님이 아잉 줄다리기를 신청했어요".
    static func bannerTitle(name: String?) -> String { TugNoticeText.bannerTitle(name: name) }

    /// 신청 말풍선(3단 줄임 — 마작 · 윷 말풍선과 같은 접기 규칙): 이름 있는 꼴 → 짧은 꼴 → 이름 없는 꼴.
    static func bubbleText(name: String?) -> String {
        let shortName = OverlayMessageBubble.clippedName(TugNoticeText.displayName(name))
        let full = "\(shortName)님이 \(gameName)를 신청했어요"
        if OverlayMessageBubble.fitsCapsule(full) { return full }
        let short = "\(shortName)님의 \(gameName) 신청"
        if OverlayMessageBubble.fitsCapsule(short) { return short }
        return "\(gameName) 신청"
    }
}

/// 팝오버의 **받은 아잉 줄다리기 신청 배너** — 다른 대결 배너와 모양 · 높이(92)가 같다.
struct TugInviteBanner: View {
    let room: TugInviteRow
    var isBusy: Bool = false
    let onJoin: () -> Void
    let onDecline: () -> Void
    var onOpen: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: TugEntryIcon.resolved)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(TugInviteText.bannerTitle(name: room.from?.displayName))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CheckTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(TugNoticeText.bannerSubtitle(stake: room.stake))
                        .font(.caption2)
                        .foregroundStyle(CheckTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
            }
            HStack(spacing: 8) {
                TugBannerButton(title: isBusy ? TugInviteText.accepting : TugInviteText.accept, primary: true, action: onJoin)
                    .checkTooltip(TugInviteText.acceptHelp)
                    .disabled(isBusy)
                TugBannerButton(title: TugInviteText.decline, primary: false, action: onDecline)
                    .disabled(isBusy)
                if let onOpen {
                    TugBannerButton(title: TugInviteText.open, primary: false, action: onOpen)
                        .checkTooltip(TugInviteText.openHelp)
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

private struct TugBannerButton: View {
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

enum TugEntryIcon {
    static let symbol = "figure.strengthtraining.functional"
    static let fallbackSymbol = "arrow.left.and.right"

    @MainActor
    static var resolved: String {
        NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil ? symbol : fallbackSymbol
    }
}

/// 미니게임 창 사이드바의 아잉 줄다리기 문(열째).
struct MiniGameTugEntryButton: View {
    static let title = TugNoticeText.title
    static let help = TugNoticeText.sidebarHelp

    var hasInvite: Bool = false
    /// 〔GGL〕 내 그룹이 막았고 하던 판이 없으면 까닭 — 줄 끝 자물쇠 · 흐림 0.55 · 말풍선 까닭(문 함수도 같은 판정으로 창을 열지 않는다).
    var lockReason: String? = nil
    let action: () -> Void

    var body: some View {
        MiniGameSidebarRow(title: Self.title, icon: TugEntryIcon.resolved, tint: CheckTheme.accent, opensWindow: true,
                           hasInvite: hasInvite, help: Self.help, lockReason: lockReason, action: action)
    }
}
