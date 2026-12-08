import CheckCore
import SwiftUI

// MARK: - 설정 › 차단 · 계정 › 로그인한 기기(A45 12-08 · 맥 0.4.6)
//
// 화면 정본: 안드로이드 판 14 `android-v14-a45-done.md` 2~3절(글 · 차례 · 칩 · 안내). 맥에서 다른 곳만:
// · 자리: 차단 · 계정 칸의 '계정' 묶음, [계정 삭제] 위(맥 설정 창에는 이메일 · 로그아웃 줄이 없다).
// · 확인: 대화상자 창 대신 줄 아래 펼침(설정 창의 다른 2단 확인 — 차단 해제 · 다른 기기 끊기 — 과 같은 꼴).
// · 이 기기 [로그아웃]: 팝오버 푸터 로그아웃과 같은 길(맥에는 로그아웃 확인이 없다).
// · 색: 설정 창 한 벌(`SettingsLook`) — 칩 '이 기기'는 강조색, '알림 받음'은 ok, '로그아웃됨'은 보조색. 구성은 밝은 · 어두운 모드가 같다.
// 판정 · 글은 전부 공용 `SignedInDeviceRules` · `SignedInDeviceText`(아이폰과 같은 표). 이 파일은 다시 세지 않는다.

/// 계정 묶음의 '로그인한 기기 · N대' 줄. 목록을 받은 뒤에만 선다(`store.signedInDevicesMenuShown` — 부르는 쪽이 건다).
struct SignedInDevicesSettingsEntryRow: View {
    let store: WorkTimerStore

    var body: some View {
        Button {
            store.openSignedInDevicesSettings()
        } label: {
            HStack(alignment: .center, spacing: 10) {
                SettingsRowLabel(title: SignedInDeviceText.menuTitle)
                Spacer(minLength: 8)
                Text(SignedInDeviceText.count(store.signedInDevices.count))
                    .font(.system(size: 12.5))
                    .foregroundStyle(SettingsLook.secondaryText)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SettingsLook.secondaryText)
                    .accessibilityHidden(true)
            }
            .settingsRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel("\(SignedInDeviceText.menuTitle) \(SignedInDeviceText.count(store.signedInDevices.count))")
    }
}

/// 차단 · 계정 › 로그인한 기기(하위 화면). 목차는 그대로, 계정 칸 자리에 선다. ‹ 로 돌아간다.
struct CheckSignedInDevicesSettingsPage: View {
    let store: WorkTimerStore
    var now: () -> Date = { Date() }

    /// 이 수를 넘으면 목록만 스크롤한다(한 사람 최대 10줄 — 칸 높이 432 계약). 그 아래는 스크롤 없이 그대로 선다.
    static let unscrolledRows = 5
    static let listMaxHeight: CGFloat = 300

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsSubpageHeader(title: SignedInDeviceText.menuTitle, backHelp: SettingsPane.account.title) {
                store.closeSignedInDevicesSettings()
            }
            Text(SignedInDeviceText.header)
                .font(.system(size: 12))
                .foregroundStyle(SettingsLook.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            if let notice = store.signedInDevicesNotice {
                Text(notice)
                    .font(SettingsLook.smallFont)
                    .foregroundStyle(store.signedInDevicesNoticeIsError ? SettingsLook.error : SettingsLook.ok)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            Group {
                if store.signedInDevices.count > Self.unscrolledRows {
                    ScrollView { SettingsGroup { rows } }
                        .frame(maxHeight: Self.listMaxHeight)
                } else {
                    SettingsGroup { rows }
                }
            }
            .padding(.top, SettingsLook.groupGap)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(Array(store.signedInDevices.enumerated()), id: \.element.id) { index, device in
                if index > 0 { SettingsHairline() }
                deviceRow(device)
                if store.signedInDeviceConfirmID == device.id {
                    confirm(device)
                }
            }
        }
    }

    private func deviceRow(_ device: SignedInDevice) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: device.platform.isComputer ? "desktopcomputer" : "iphone")
                .font(.system(size: 13))
                .foregroundStyle(SettingsLook.accent)
                .frame(width: 28, height: 28)
                .background(Circle().fill(SettingsLook.accent.opacity(0.14)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(SignedInDeviceRules.title(device))
                        .font(SettingsLook.rowFont)
                        .foregroundStyle(SettingsLook.primaryText)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    ForEach(SignedInDeviceRules.chips(device), id: \.self) { chip in
                        SettingsTag(text: Self.chipText(chip), tint: Self.chipTint(chip))
                    }
                }
                if let detail = SignedInDeviceRules.detailLine(device) {
                    Text(detail)
                        .font(SettingsLook.smallFont)
                        .foregroundStyle(SettingsLook.secondaryText)
                        .lineLimit(1)
                }
                if let lastSeen = SignedInDeviceRules.lastSeenLine(device, now: now()) {
                    Text(lastSeen)
                        .font(SettingsLook.smallFont)
                        .foregroundStyle(SettingsLook.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if device.isCurrent {
                SettingsPillButton(title: SignedInDeviceText.signOut) { store.signOutLeavingRummy() }
            } else {
                SettingsDangerOutlineButton(
                    title: SignedInDeviceText.remove,
                    enabled: store.signedInDeviceRemovingID == nil && store.signedInDeviceConfirmID != device.id
                ) {
                    store.askRemoveSignedInDevice(device.id)
                }
            }
        }
        .settingsRow(vertical: 7)
    }

    /// 줄 아래 확인(제목 · 본문 · [취소] · [빼기]). 맥을 뺄 때는 본문에 한 줄을 더한다(공용 `confirmBody`).
    private func confirm(_ device: SignedInDevice) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(SignedInDeviceText.confirmTitle)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(SettingsLook.primaryText)
            Text(SignedInDeviceRules.confirmBody(device))
                .font(SettingsLook.smallFont)
                .foregroundStyle(SettingsLook.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                SettingsPillButton(title: SignedInDeviceText.cancel) { store.cancelRemoveSignedInDevice() }
                SettingsFilledButton(title: SignedInDeviceText.remove, fill: SettingsLook.dangerFill, textColor: .white) {
                    store.removeSignedInDevice(device.id)
                }
            }
        }
        .padding(.horizontal, SettingsLook.rowSide)
        .padding(.bottom, 10)
    }

    static func chipText(_ chip: SignedInDeviceRules.Chip) -> String {
        switch chip {
        case .thisDevice: return SignedInDeviceText.thisDevice
        case .pushOn: return SignedInDeviceText.pushOn
        case .loggedOut: return SignedInDeviceText.loggedOut
        }
    }

    static func chipTint(_ chip: SignedInDeviceRules.Chip) -> Color {
        switch chip {
        case .thisDevice: return SettingsLook.accent
        case .pushOn: return SettingsLook.ok
        case .loggedOut: return SettingsLook.secondaryText
        }
    }
}
