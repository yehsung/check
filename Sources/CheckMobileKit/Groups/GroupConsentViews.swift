#if os(iOS)
import CheckCore
import SwiftUI

/// 기존 사용자 나이 · 약관 한 번 확인(SF-09 · 명세 14-4). 닫을 수 없는 전체 화면 — 규칙은 공용 층 `CheckCore/Group/GroupConsent.swift`.
struct GroupConsentScreen: View {
    let groups: GroupsStore
    let me: MeStore

    @State private var ageChecked = false
    @State private var termsChecked = false
    @State private var showsDeletion = false

    var body: some View {
        Group {
            if let state = groups.consent {
                switch state.stage {
                case .ask: ask(state)
                case .under14: under14
                }
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MobileTheme.background.ignoresSafeArea())
        .interactiveDismissDisabled()
        .onAppear { groups.consentOnScreen = true }
        .onDisappear { groups.consentOnScreen = false }
        .sheet(isPresented: $showsDeletion) {
            MeAccountDeletionSheet(store: me) { showsDeletion = false }
        }
    }

    private func ask(_ state: GroupConsentState) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: MobileTheme.space4) {
                    Text(GroupConsentText.title)
                        .font(MobileTheme.title(.largeTitle))
                        .foregroundStyle(MobileTheme.label)
                        .padding(.top, MobileTheme.space6)
                    InsetGroup {
                        VStack(spacing: 0) {
                            ConsentCheckRow(isOn: $ageChecked, labelToggles: true) {
                                Text(GroupConsentText.ageCheck)
                            }
                            Divider().padding(.leading, MobileTheme.cardPadding + 34)
                            ConsentCheckRow(isOn: $termsChecked, labelToggles: false) {
                                Text(Self.termsLine)
                            }
                        }
                    }
                    Text(state.note)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                    if state.failed {
                        InlineNotice(text: GroupConsentText.failed, kind: .error)
                    }
                }
                .padding(.horizontal, MobileTheme.sideMargin)
            }
            VStack(spacing: 10) {
                AingButton(GroupConsentText.confirm, kind: .filled, size: .lg, fillsWidth: true, isBusy: state.isSubmitting) {
                    Task { await groups.confirmConsent() }
                }
                .disabled(!GroupConsentRules.canConfirm(age: ageChecked, terms: termsChecked, isSubmitting: state.isSubmitting))
                AingButton(GroupConsentText.under14, kind: .plain, size: .md, fillsWidth: true) {
                    groups.chooseUnder14()
                }
                .disabled(state.isSubmitting)
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.bottom, MobileTheme.space3)
        }
    }

    private var under14: some View {
        VStack(alignment: .leading, spacing: MobileTheme.space4) {
            Spacer(minLength: 0)
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(MobileTheme.label2)
                .accessibilityHidden(true)
            Text(GroupConsentText.under14Title)
                .font(MobileTheme.title(.title2))
                .foregroundStyle(MobileTheme.label)
                .fixedSize(horizontal: false, vertical: true)
            Text(GroupConsentText.under14Body)
                .font(.subheadline)
                .foregroundStyle(MobileTheme.label2)
            Spacer(minLength: 0)
            VStack(spacing: 10) {
                AingButton(GroupConsentText.signOut, kind: .filled, size: .lg, fillsWidth: true) {
                    Task { await me.signOut() }
                }
                AingButton(GroupConsentText.deleteAccount, kind: .gray, size: .lg, fillsWidth: true, role: .destructive) {
                    showsDeletion = true
                }
                AingButton(GroupConsentText.back, kind: .plain, size: .md, fillsWidth: true) {
                    groups.backFromUnder14()
                }
            }
        }
        .padding(.horizontal, MobileTheme.sideMargin)
        .padding(.bottom, MobileTheme.space3)
    }

    /// "바뀐 이용약관과 개인정보 처리방침에 동의합니다" — 두 낱말에 링크(가입 화면과 같은 주소 · `MobileSignUpText`).
    private static var termsLine: AttributedString {
        var text = AttributedString(GroupConsentText.termsCheck)
        if let range = text.range(of: MobileSignUpText.termsLink) {
            text[range].link = MobileSignUpText.termsURL
            text[range].underlineStyle = .single
        }
        if let range = text.range(of: MobileSignUpText.privacyLink) {
            text[range].link = MobileSignUpText.privacyURL
            text[range].underlineStyle = .single
        }
        return text
    }
}

/// 체크 한 줄(누르면 켜고 끔). 글 안 링크는 링크대로 열린다.
private struct ConsentCheckRow<Label: View>: View {
    @Binding var isOn: Bool
    /// 글을 눌러도 켜고 끄나 — 링크가 든 줄(약관)은 아니다(링크를 누르면 체크까지 바뀌면 안 된다). 그 줄은 동그라미로 고른다.
    let labelToggles: Bool
    @ViewBuilder let label: Label

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Button { isOn.toggle() } label: {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? MobileTheme.accent : MobileTheme.label3)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .padding(.vertical, -11)
            .buttonStyle(.plain)
            .accessibilityHidden(true)
            label
                .font(.body)
                .foregroundStyle(MobileTheme.label)
                .tint(MobileTheme.accent)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture { if labelToggles { isOn.toggle() } }
        }
        .padding(.leading, MobileTheme.cardPadding - 11)
        .padding(.trailing, MobileTheme.cardPadding)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isOn ? "선택됨" : "선택 안 됨")
        .accessibilityAction { isOn.toggle() }
    }
}
#endif
