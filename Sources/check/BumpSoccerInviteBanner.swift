import AppKit
import CheckCore
import SwiftUI

// 아잉 박치기 축구 1:1 — **창 밖에서 아는 표면**(메뉴바 점 · 팝오버 배너 · 캐릭터 말풍선)의 문구와 배너 부품.
//
// 언덕 1:1 `HillDuelInviteBanner`(← 줄다리기 `TugInviteBanner`)를 베끼고 문구만 바꿨다. 신청이 1분이라 남은 초는 세지 않는다(만료는
// 스토어 `pruneExpiredInvites` 가 걷는다 — 이 파일은 시계를 읽지 않는다). 스토어의 공개 표면(`visibleInvites` · `hasIncomingInvite` ·
// `respond` · `openWindow` · `isWorking`)만 읽는다 — `visibleInvites` 는 서버 문이 닫히면 비어 있다(언덕 bb540cd4).

/// 창 밖 문구 — 배너 · 말풍선 · 메뉴바 점이 **한 곳**에서 읽는다. 게임 이름은 코어 `BumpSoccerDuelText` 하나다.
enum BumpSoccerInviteText {
    static let gameName = BumpSoccerDuelText.title
    /// 메뉴바 점 보이스오버 사유.
    static var dotReason: String { BumpSoccerDuelText.dotReason }
    static let accept = "수락"
    static let accepting = "수락 중…"
    static let decline = "거절"
    static let open = "열기"
    static var acceptHelp: String { "신청을 받고 \(gameName) 창을 열어요" }
    static var openHelp: String { "대답하지 않고 \(gameName) 창에서 먼저 봐요" }

    static func bannerTitle(name: String?) -> String { BumpSoccerDuelText.bannerTitle(name: name) }

    /// 신청 말풍선(3단 줄임 — 언덕 · 줄다리기 말풍선과 같은 접기 규칙): 이름 있는 꼴 → 짧은 꼴 → 이름 없는 꼴.
    static func bubbleText(name: String?) -> String {
        let shortName = OverlayMessageBubble.clippedName(BumpSoccerDuelText.displayName(name))
        let full = "\(shortName)님이 박치기 축구 1:1을 신청했어요"
        if OverlayMessageBubble.fitsCapsule(full) { return full }
        let short = "\(shortName)님의 박치기 축구 신청"
        if OverlayMessageBubble.fitsCapsule(short) { return short }
        return "박치기 축구 1:1 신청"
    }

    /// 판 시작 말풍선(창이 안 보이거나 가려졌을 때만 — 스토어 규칙 1).
    static func startBubbleText(name: String?) -> String {
        let shortName = OverlayMessageBubble.clippedName(BumpSoccerDuelText.displayName(name))
        let full = BumpSoccerDuelText.matchStarted(shortName)
        if OverlayMessageBubble.fitsCapsule(full) { return full }
        return "박치기 축구 1:1 시작!"
    }
}

/// 팝오버의 **받은 박치기 축구 1:1 신청 배너** — 다른 대결 배너와 모양 · 높이(92)가 같다.
struct BumpSoccerInviteBanner: View {
    let room: BumpSoccerDuelInviteRow
    var isBusy: Bool = false
    let onJoin: () -> Void
    let onDecline: () -> Void
    var onOpen: (() -> Void)? = nil
    /// 〔GGL §4-3〕 수락이 `game_blocked` 로 거절됐거나 내 그룹이 박치기 축구를 막았으면 까닭 — 둘째 줄이 자물쇠 + 까닭이 되고 [수락]을 뺀다
    /// ([거절] · [열기]만). 높이(92)는 그대로다. nil 이면 지금과 같다(언덕 1:1 띠와 같은 꼴).
    var blockReason: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: MiniGameBumpSoccerEntryButton.icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(BumpSoccerInviteText.bannerTitle(name: room.from?.displayName))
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
                        Text(BumpSoccerDuelText.bannerSubtitle(stake: room.stake))
                            .font(.caption2)
                            .foregroundStyle(CheckTheme.secondaryText)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
            }
            HStack(spacing: 8) {
                if blockReason == nil {
                    BumpSoccerBannerButton(title: isBusy ? BumpSoccerInviteText.accepting : BumpSoccerInviteText.accept, primary: true,
                                           action: onJoin)
                        .checkTooltip(BumpSoccerInviteText.acceptHelp)
                        .disabled(isBusy || !room.matchesThisApp)
                }
                BumpSoccerBannerButton(title: BumpSoccerInviteText.decline, primary: false, action: onDecline)
                    .disabled(isBusy)
                if let onOpen {
                    BumpSoccerBannerButton(title: BumpSoccerInviteText.open, primary: false, action: onOpen)
                        .checkTooltip(BumpSoccerInviteText.openHelp)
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

private struct BumpSoccerBannerButton: View {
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
