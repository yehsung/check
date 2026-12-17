#if os(iOS)
import CheckCore
import SwiftUI

/// 〔1.0.25 · A45 · 서버 #d_z4QSuTzlzLFN〕 설정 › '로그인한 기기' — 목록 · 다른 기기 원격으로 빼기.
/// 정본 `.claude/feature-survey-1206/android/android-v14-a45-done.md` 2~3절(판정 · 글은 공용 `SignedInDeviceRules` · `SignedInDeviceText`).
/// 새 디자인 부품으로 조립한다(HANDOFF 0절 'C12 하위 머리줄 · C09 묶음 목록 · C20 확인 시트'):
/// 맨 위 한 줄(13 `label2`) → 안내 한 줄(빼기 결과) → 묶음 목록(이 기기 맨 앞) — 줄마다 기호 원 40 · 제목 16/500 · 칩 · '모델 · 앱 판' · '마지막 접속'
/// · 오른쪽 이 기기 = [로그아웃](보조 · 설정과 같은 확인 시트) · 다른 기기 = [빼기](위험 · 확인 시트 뒤 한 번에 하나).
/// 밝은 · 어두운 모드는 색만 다르고 구성이 같다(#r_HxsSbcUerv2o).
struct MeSignedInDevicesView: View {
    let store: MeStore
    @State private var pendingRemove: SignedInDevice?
    @State private var confirmingSignOut = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.space3) {
                Text(SignedInDeviceText.header)
                    .font(MobileTheme.type13)
                    .foregroundStyle(MobileTheme.label2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                if let notice = store.signedInDevicesNotice {
                    InlineNotice(text: notice, kind: store.signedInDevicesNoticeIsError ? .error : .info)
                }
                if let devices = store.signedInDevices {
                    InsetGroup {
                        ForEach(Array(devices.enumerated()), id: \.element.id) { index, device in
                            row(device, isLast: index == devices.count - 1)
                        }
                    }
                } else {
                    InsetGroup { GroupRow(divider: .none) { LoadingRow() } }
                }
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .refreshable { await store.loadSignedInDevices() }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(SignedInDeviceText.menuTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.signedInDevicesDidAppear() }
        // 다른 기기 [빼기] 확인 — 맥이면 '근무 중이어도 로그아웃' 한 줄을 더한다(공용 confirmBody).
        .sheet(item: $pendingRemove) { device in
            AingConfirmSheet(
                title: SignedInDeviceText.confirmTitle,
                message: SignedInDeviceRules.confirmBody(device),
                confirmTitle: SignedInDeviceText.remove,
                cancelTitle: SignedInDeviceText.cancel,
                onConfirm: {
                    pendingRemove = nil
                    Task { await store.removeSignedInDevice(device) }
                },
                onCancel: { pendingRemove = nil }
            )
        }
        // 이 기기 [로그아웃] — 설정의 로그아웃과 같은 확인 · 같은 길(서버 빼기를 부르지 않는다).
        .sheet(isPresented: $confirmingSignOut) {
            AingConfirmSheet(
                title: MeText.signOutConfirmTitle,
                message: MeText.signOutConfirmMessage,
                confirmTitle: MeText.signOut,
                cancelTitle: SignedInDeviceText.cancel,
                onConfirm: {
                    confirmingSignOut = false
                    Task { await store.signOut() }
                },
                onCancel: { confirmingSignOut = false }
            )
        }
    }

    private func row(_ device: SignedInDevice, isLast: Bool) -> some View {
        let removing = store.removingDeviceID == device.id
        return GroupRow(divider: isLast ? .none : .inset(MobileTheme.cardPadding + MeSignedInDevicesLayout.icon + MobileTheme.space3),
                        minHeight: MobileTheme.rowHeightTwoLine) {
            Circle()
                .fill(MobileTheme.accentTint)
                .overlay(Image(systemName: device.platform.isComputer ? "laptopcomputer" : "iphone")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(MobileTheme.accent))
                .frame(width: MeSignedInDevicesLayout.icon, height: MeSignedInDevicesLayout.icon)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(SignedInDeviceRules.title(device))
                    .font(MobileTheme.type16)
                    .foregroundStyle(MobileTheme.label)
                    .fixedSize(horizontal: false, vertical: true)
                let chips = SignedInDeviceRules.chips(device)
                if !chips.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(Array(chips.enumerated()), id: \.offset) { _, chip in chipView(chip) }
                    }
                }
                if let detail = SignedInDeviceRules.detailLine(device) {
                    Text(detail)
                        .font(MobileTheme.type13)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let seen = SignedInDeviceRules.lastSeenLine(device, now: store.context.clock.now()) {
                    Text(seen)
                        .font(MobileTheme.type13)
                        .foregroundStyle(MobileTheme.label3Text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 10)
            .accessibilityElement(children: .combine)
            Spacer(minLength: MobileTheme.space2)
            if device.isCurrent {
                AingButton(SignedInDeviceText.signOut, kind: .gray, size: .sm, isBusy: store.isSigningOut) { confirmingSignOut = true }
                    .disabled(store.isSigningOut)
            } else {
                AingButton(SignedInDeviceText.remove, kind: .destructive, size: .sm, isBusy: removing) { pendingRemove = device }
                    .disabled(store.removingDeviceID != nil || store.isSigningOut)
            }
        }
    }

    @ViewBuilder
    private func chipView(_ chip: SignedInDeviceRules.Chip) -> some View {
        switch chip {
        case .thisDevice:
            AingChip(text: SignedInDeviceText.thisDevice, tint: MobileTheme.accent, background: MobileTheme.accentTint, size: .small)
        case .pushOn:
            AingChip(text: SignedInDeviceText.pushOn, tint: MobileTheme.working, size: .small)
        case .loggedOut:
            AingChip(text: SignedInDeviceText.loggedOut, tint: MobileTheme.label2, background: MobileTheme.fill, size: .small)
        }
    }
}

/// 기기 화면 자리 값.
enum MeSignedInDevicesLayout {
    /// 줄 앞 기호 원(목록 · 순위 · 대화 목록과 같은 40).
    static let icon: CGFloat = 40
}
#endif
