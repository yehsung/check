import AppKit
import CheckCore
import SwiftUI

// 그룹 개편 M4(맥 화면 2) — 가입 · 로그인 조각과 첫 로그인 한 번 묻기 카드. 판정 · 흐름 · 문구는 `WorkTimerStoreGroupAccount.swift`.
//  · `SocialLoginButtons`   — 구글 · 애플로 계속하기(가입 쪽은 두 확인 칸을 체크해야 켜진다).
//  · `GroupSignUpChecks`    — 만 14세 확인 · 약관 동의(두 낱말이 링크).
//  · `GroupSignUpInviteField` — 그룹 모드 이메일 가입의 초대 코드(선택).
//  · `AccountQuestionCard`  — 팀 카드 자리의 한 번 묻기(별명 · AI 토큰). 근무 단추(위 헤더 카드)는 그대로다.
//    나이 · 약관 확인은 팝오버 전체 덮개 `CheckGroupConsentCover`(CheckGroupConsentCover.swift)다.
// 체크 칸은 순수 SwiftUI(단추 + 그림)라 ImageRenderer 로 그대로 그려진다.

/// 체크 칸 한 줄. `linksTerms` 면 글자의 두 낱말이 이용약관 · 처리방침 링크다(`SignUpTermsText` 와 같은 주소).
struct GroupCheckRow: View {
    let title: String
    @Binding var isOn: Bool
    var linksTerms: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            Button {
                isOn.toggle()
            } label: {
                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isOn ? CheckTheme.accent : CheckTheme.secondaryText)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : [.isButton])
            if linksTerms {
                Text(Self.termsAttributed(title))
                    .font(.caption)
                    .foregroundStyle(CheckTheme.primaryText)
                    .tint(CheckTheme.accent)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.primaryText)
                    .onTapGesture { isOn.toggle() }
            }
            Spacer(minLength: 0)
        }
    }

    static func termsAttributed(_ title: String) -> AttributedString {
        var text = AttributedString(title)
        if let range = text.range(of: SignUpTermsText.termsLink) {
            text[range].link = CheckAppLinks.termsOfService
            text[range].underlineStyle = .single
        }
        if let range = text.range(of: SignUpTermsText.privacyLink) {
            text[range].link = CheckAppLinks.privacyPolicy
            text[range].underlineStyle = .single
        }
        return text
    }
}

extension GroupAccountCopy {
    /// 가입 단추가 흐린 까닭(셋째 판 4-4-4 3번). 둘 다 했으면 nil(줄 없음).
    static func signupCheckReason(age14: Bool, terms: Bool) -> String? {
        if !terms { return "이용약관 · 개인정보 처리방침에 동의해 주세요" }
        if !age14 { return "만 14세 이상인지 확인해 주세요" }
        return nil
    }
}

/// 가입 화면의 두 확인 칸(만 14세 · 약관).
struct GroupSignUpChecks: View {
    @Bindable var state: GroupAccountState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            GroupCheckRow(title: GroupAccountCopy.age14, isOn: $state.signupAge14)
            GroupCheckRow(title: GroupAccountCopy.terms, isOn: $state.signupTermsAgreed, linksTerms: true)
            // 체크가 빠져 가입 단추가 흐릴 때만 그 까닭 한 줄(맥 셋째 판 4-4-4 3번 — 전엔 단추가 까닭 없이 흐렸다).
            if let reason = GroupAccountCopy.signupCheckReason(age14: state.signupAge14, terms: state.signupTermsAgreed) {
                // 시안 first-fix-b: 주황 ! + 같은 색 글(가입 단추가 왜 흐린지 바로 읽히게).
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .accessibilityHidden(true)
                    Text(reason)
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(CheckTheme.pending)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 구글 · 애플 단추(둘 다 — AU-02). 브라우저 로그인 창은 누른 순간에만 뜬다.
struct SocialLoginButtons: View {
    let store: WorkTimerStore
    let signUp: Bool

    var body: some View {
        let enabled = store.canStartSocial(signUp: signUp)
        VStack(spacing: 8) {
            button(.google, title: GroupAccountCopy.google, icon: "globe", enabled: enabled)
            button(.apple, title: GroupAccountCopy.apple, icon: "apple.logo", enabled: enabled)
            if let message = store.groupAccount.socialMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func button(_ provider: SocialProvider, title: String, icon: String, enabled: Bool) -> some View {
        let busy = store.groupAccount.socialInFlight == provider
        return AuthButton(title: busy ? "여는 중…" : title, icon: icon, prominent: provider == .google) {
            Task { @MainActor in await store.beginSocialLogin(provider, signUp: signUp) }
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }
}

/// 그룹 모드 이메일 가입의 초대 코드(선택) + 한 줄 안내.
struct GroupSignUpInviteField: View {
    @Bindable var state: GroupAccountState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GroupTextField(title: GroupAccountCopy.inviteCodeOptional, icon: "key.fill", text: $state.signupInviteCode,
                           enforcesASCII: true, allowsSpace: false)
            Text(GroupAccountCopy.inviteCodeNote)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// 별명 칸 아래 한 줄 — `check_display_name` 결과(쓸 수 있어요 · 이미 있는 별명이에요 · 쓸 수 없는 낱말 …). 결과가 없어도 높이를 지켜
/// 입력 중 카드가 튀지 않는다(팀 코드 미리보기 자리 `TeamCodePreviewSlot` 과 같은 결). 함수가 없는 서버면 이 줄을 아예 세우지 않는다(부르는 쪽).
struct DisplayNameCheckLineView: View {
    let line: DisplayNameCheckLine?

    var body: some View {
        HStack(spacing: 6) {
            if let line {
                Image(systemName: line.tone == .available ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text(line.text)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(line?.tone == .available ? CheckTheme.working : CheckTheme.danger)
        .frame(maxWidth: .infinity, minHeight: 16, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 첫 로그인 한 번 묻기(팀 카드 자리)

struct AccountQuestionCard: View {
    let store: WorkTimerStore
    let question: AccountQuestion

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch question {
            case .completeProfile: CompleteProfileQuestion(store: store, state: store.groupAccount)
            case .tokenConsent: TokenConsentQuestion(store: store)
            }
        }
        .padding(12)
        .pagePanelStyle()
    }
}

private struct QuestionHeader: View {
    let icon: String
    let title: String
    let lead: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(CheckTheme.accent)
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(CheckTheme.primaryText)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 27)
            Text(lead)
                .font(.caption)
                .foregroundStyle(CheckTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct QuestionMessage: View {
    let text: String?

    var body: some View {
        if let text {
            Text(text)
                .font(.caption)
                .foregroundStyle(CheckTheme.danger)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct CompleteProfileQuestion: View {
    let store: WorkTimerStore
    @Bindable var state: GroupAccountState

    var body: some View {
        QuestionHeader(icon: "hand.wave.fill", title: GroupAccountCopy.profileTitle, lead: GroupAccountCopy.profileLead)
        PanelDivider()
        VStack(alignment: .leading, spacing: 4) {
            GroupTextField(title: GroupAccountCopy.profileName, icon: "person.text.rectangle.fill", text: $state.profileName)
                .onChange(of: state.profileName) { _, _ in store.displayNameFieldDidChange(.profile) }
            if store.showsDisplayNameCheckSlot(.profile) {
                DisplayNameCheckLineView(line: state.profileNameCheck)
            }
        }
        // 확인 덮개(또는 서버)가 만 14세 · 약관을 이미 받았으면 별명만 묻는다 — 같은 체크를 두 번 묻지 않는다(검토 consent#1).
        if store.completeProfileAsksChecks {
            VStack(alignment: .leading, spacing: 6) {
                GroupCheckRow(title: GroupAccountCopy.age14, isOn: $state.profileAge14)
                GroupCheckRow(title: GroupAccountCopy.terms, isOn: $state.profileTermsAgreed, linksTerms: true)
            }
        }
        QuestionMessage(text: state.profileMessage)
        let ready = store.canSubmitCompleteProfile
        AuthButton(title: state.profileInFlight ? "…" : GroupAccountCopy.profileSubmit, icon: "checkmark.circle.fill", prominent: true) {
            FeedbackReplySend.commitThenSend(slot: .authForm) {
                Task { @MainActor in await store.submitCompleteProfile() }
            }
        }
        .disabled(!ready)
        .opacity(ready ? 1 : 0.55)
    }
}

private struct TokenConsentQuestion: View {
    let store: WorkTimerStore

    var body: some View {
        let state = store.groupAccount
        QuestionHeader(icon: "chart.bar.fill", title: GroupAccountCopy.consentTitle, lead: GroupAccountCopy.consentLead)
        Text(GroupAccountCopy.consentSettingsDetail.replacingOccurrences(of: "끄면", with: "설정에서 언제든 끌 수 있고, 끄면"))
            .font(.caption2)
            .foregroundStyle(CheckTheme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        QuestionMessage(text: state.tokenConsentMessage)
        HStack(spacing: 8) {
            AuthButton(title: GroupAccountCopy.consentNo, icon: "xmark") {
                Task { @MainActor in await store.setTokenCollection(false) }
            }
            .disabled(state.tokenConsentInFlight)
            AuthButton(title: state.tokenConsentInFlight ? "…" : GroupAccountCopy.consentYes, icon: "checkmark", prominent: true) {
                Task { @MainActor in await store.setTokenCollection(true) }
            }
            .disabled(state.tokenConsentInFlight)
        }
    }
}
