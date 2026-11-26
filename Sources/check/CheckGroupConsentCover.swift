import CheckCore
import SwiftUI

// MARK: - 기존 사용자 나이 · 약관 한 번 확인 덮개 (그룹 개편 SF-09 · 명세 14-4 — 세 기기 같은 규칙)
//
// 팝오버 **전체**를 덮는 닫을 수 없는 화면이다(아이폰 `GroupConsentScreen` 의 fullScreenCover 와 같은 대접). 세우는 곳은 막기 문지기
// `UpdateGatedMenuContent` 한 곳(업데이트 막기 다음 순위) — 레일 · 패널 · 설정 문이 없으니 다른 화면으로 비켜 가지 못한다.
// 띄울지 · 미룰지는 스토어(`showsGroupConsentCover` — 공용 `GroupConsentRules`), 글은 공용 `GroupConsentText` 그대로다.
//
// 두 단계:
//  · 체크(`.ask`) — 체크 둘(만 14세 · 바뀐 약관 동의, 두 낱말이 링크) · 작은 글 · 실패 한 줄 · [확인] · [만 14세가 안 됐어요].
//  · 안내(`.under14`) — '만 14세 미만은 아잉체크를 쓸 수 없어요' · [로그아웃] [계정 삭제] [돌아가기](대표 #d_OmMkwSxy2YaR).
//    [계정 삭제]는 맥에 이미 있는 계정 삭제 화면(v0.3.51)을 이 덮개 안에 그대로 세운다. [뒤로]면 안내로 돌아온다.
//  · 모든 단계 맨 아래 [앱 끄기] — 덮개가 팝오버 바닥(로그아웃 · 앱 종료)까지 가리는데 메뉴 막대 앱은 팝오버 말고 끌 곳이 없다.
//    업데이트 막기 화면(`CheckUpdateRequiredView`)과 같은 글 · 같은 자리 · 같은 종료 문(`AppTerminationRequest`, 검토 consent#2).
//    체크 단계에 [로그아웃]은 두지 않는다 — 아이폰 덮개와 같은 모양(로그아웃은 '만 14세가 안 됐어요' 안내 단계의 단추).
// 창 없이 그릴 수 있다(ImageRenderer) — 렌더 시험이 두 단계를 그림으로 남긴다.

struct CheckGroupConsentCover: View {
    let store: WorkTimerStore
    @Bindable var state: GroupAccountState
    /// [앱 끄기] — 막기 화면과 같은 문(메인 큐 블록 밖에서 끝낸다 — 근무 중이면 퇴근 정리 포함). 시험은 대역을 넘긴다.
    let onQuit: () -> Void

    /// 로그인 · 막기 화면과 같은 팝오버 폭.
    static let width: CGFloat = CheckMenuView.compactWindowWidth

    init(store: WorkTimerStore, onQuit: @escaping () -> Void = { AppTerminationRequest.terminate() }) {
        self.store = store
        self.state = store.groupAccount
        self.onQuit = onQuit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                if state.consentStage == .under14 && store.showsAccountDeletionInSettings {
                    CheckAccountDeletionSettingsPage(store: store)
                } else if state.consentStage == .under14 {
                    under14
                } else {
                    ask
                }
            }
            quitRow
        }
        .padding(16)
        .frame(width: Self.width, alignment: .topLeading)
        .background(CheckTheme.background)
        .foregroundStyle(CheckTheme.primaryText)
        .onAppear { if !state.consentOnScreen { state.consentOnScreen = true } }
        .onDisappear { if state.consentOnScreen { state.consentOnScreen = false } }
    }

    private var ask: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(CheckTheme.accent)
                    .accessibilityHidden(true)
                Text(GroupConsentText.title)
                    .font(.headline)
                    .foregroundStyle(CheckTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 0) {
                GroupCheckRow(title: GroupConsentText.ageCheck, isOn: $state.ageConfirmAge14)
                    .padding(.vertical, 10)
                PanelDivider()
                GroupCheckRow(title: GroupConsentText.termsCheck, isOn: $state.ageConfirmTerms, linksTerms: true)
                    .padding(.vertical, 10)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panelStyle()
            Text(GroupConsentText.defaultNote)
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if let message = state.ageConfirmMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(spacing: 8) {
                let ready = store.canSubmitAgeConfirmation
                AuthButton(title: state.ageConfirmInFlight ? "…" : GroupConsentText.confirm, icon: "checkmark.circle.fill",
                           prominent: true) {
                    Task { @MainActor in await store.submitAgeConfirmation() }
                }
                .disabled(!ready)
                .opacity(ready ? 1 : 0.55)
                ConsentPlainButton(title: GroupConsentText.under14) { store.chooseConsentUnder14() }
                    .disabled(state.ageConfirmInFlight)
            }
        }
    }

    /// 막기 화면의 [앱 끄기]와 같은 글 · 같은 자리(오른쪽 아래 작은 글자 단추).
    private var quitRow: some View {
        HStack {
            Spacer(minLength: 0)
            Button(UpdateRequiredText.quit, action: onQuit)
                .buttonStyle(.plain)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
        }
    }

    private var under14: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(CheckTheme.secondaryText)
                .accessibilityHidden(true)
            Text(GroupConsentText.under14Title)
                .font(.headline)
                .foregroundStyle(CheckTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text(GroupConsentText.under14Body)
                .font(.callout)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                AuthButton(title: GroupConsentText.signOut, icon: "rectangle.portrait.and.arrow.right", prominent: true) {
                    store.signOutFromConsent()
                }
                ConsentDestructiveButton(title: GroupConsentText.deleteAccount, icon: "trash") {
                    store.openConsentAccountDeletion()
                }
                ConsentPlainButton(title: GroupConsentText.back) { store.backFromConsentUnder14() }
            }
            .padding(.top, 4)
        }
    }
}

/// 테두리 없는 글자 단추(아이폰 `AingButton(kind: .plain)` 자리).
private struct ConsentPlainButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(CheckTheme.secondaryText)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 되돌릴 수 없는 쪽으로 가는 단추(아이폰 `AingButton(kind: .gray, role: .destructive)` 자리) — `AuthButton` 꼴에 danger 글자.
private struct ConsentDestructiveButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(CheckTheme.danger)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.white.opacity(0.06))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
                )
                .brightness(hovering ? 0.05 : 0)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
