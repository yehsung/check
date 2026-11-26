#if os(iOS)
import CheckCore
import SwiftUI
import UIKit

/// 가입 화면(w16 · 재디자인 B — 로그인과 같은 틀: 가운데 정렬 · 인셋 그룹 입력 · 채운 버튼 하나). 규칙은 전부 `MobileSignUpStore` 에 있다.
///
/// 〔1.0.20 · MV-03 · 안드로이드 판 10 WP-04 와 같은 칸〕 별명(아래 한 줄: 쓸 수 있어요 · 이유) → 이메일 → 비밀번호 → 초대 코드(선택) →
/// [만 14세 이상이에요] · [이용약관과 개인정보 처리방침에 동의해요](두 링크) → [가입]. 소속 센터 · 팀 만들기는 없앴다(팀은 '지금' 탭 카드에서).
/// 두 체크는 **기본 꺼짐**이고 둘 다 켜야 채운 버튼이 켜진다(스토어 `canSubmit`). 키보드 제출은 버튼을 보지 않고 스토어 가드를
/// 지나 이유를 말한다(맥 `submitPrimary` 주석 — 비활성만 두면 왜 막혔는지 말할 기회가 없다).
///
/// ★ 한글 조합(별명): iOS 도 조합 중인 마지막 음절은 marked text 라 바인딩에 아직 없다 — 메시지 입력줄이 겪은 결함
///   (`MessagesComposerView` 머리 주석 · 맥 v0.3.14 "팀명 마지막 글자 유실"). 여기서는 제출 전에 포커스를 내려 UIKit 이 조합을 확정해
///   바인딩에 싣게 한 뒤, 다음 차례에 스토어를 부른다(`submit()`). 키보드의 제출 키는 조합을 확정한 뒤 `onSubmit` 을 부른다(오목 채팅 실측).
///
/// ★ 가입 이메일 인증코드(w16 · SPEC-signup-otp 작업 P): 계정이 만들어졌는데 세션이 없으면(설정을 켠 서버) 이 화면이 **코드 단계**로
///   바뀐다. 코드 칸은 비밀번호 재설정과 같은 부품(`MobileCodeEntryGroup`)이다. 지금 서버(가입 즉시 세션)에서는 이 단계가 아예 뜨지 않는다.
struct MobileSignUpView: View {
    @State private var store: MobileSignUpStore
    @State private var previewDebounce: Task<Void, Never>?
    /// 인증 코드는 **화면이 쥔다**(스토어에 남기지 않는다 — 화면을 벗어나면 사라지는 게 맞다, 재설정과 같다).
    @State private var code = ""
    /// 출구로 들어왔을 때 한 번만 코드를 보낸다(뷰가 다시 그려질 때마다 메일이 나가면 서버 간격에 걸린다).
    @State private var confirmEmail: String?
    @State private var didBeginConfirmation = false
    @FocusState private var focused: Field?
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = MobileLoginMetrics.iconWidth
    @Environment(\.openURL) private var openURL

    private enum Field { case displayName, email, password, teamCode, code }

    /// 코드 미리보기 · 별명 검사 디바운스(맥 `TeamCodeField` 와 같은 0.5초).
    static let previewDebounceSeconds: Double = 0.5

    init(session: MobileSessionStore) {
        _store = State(initialValue: MobileSignUpStore(session: session))
    }

    /// 미확인 계정의 출구(`MobileAuthRoute.signUpConfirm`) — 가입 폼을 건너뛰고 코드 단계로 연다. 계정은 이미 있으므로
    /// 들어가면서 코드를 **다시 보낸다**(`beginConfirmation`).
    init(session: MobileSessionStore, confirmEmail: String) {
        _store = State(initialValue: MobileSignUpStore(session: session))
        _confirmEmail = State(initialValue: confirmEmail)
    }

    var body: some View {
        @Bindable var store = store
        MobileCenteredScreen {
            VStack(spacing: 0) {
                MobileBrandHeader(mood: store.stage == .confirmCode ? .plain : .working, title: store.title, message: store.headline)

                switch store.stage {
                case .account:
                    accountGroup
                        .padding(.top, MobileTheme.space6)
                    // 별명 칸 아래 한 줄(쓸 수 있어요 · 이유). 높이를 지켜 아래 칸이 흔들리지 않게(소셜 별명 화면과 같은 모양).
                    Text(store.nameLine?.text ?? " ")
                        .font(.footnote)
                        .foregroundStyle(store.nameLine?.isError == true ? MobileTheme.danger : MobileTheme.label2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                        .padding(.top, 6)
                    inviteBlock
                        .padding(.top, MobileTheme.space2)
                    consentBlock
                        .padding(.top, MobileTheme.space3)
                case .confirmCode:
                    MobileCodeEntryGroup(sentToEmail: store.confirmSentEmail, code: $code, field: Field.code, focused: $focused, onSubmit: submit)
                        .padding(.top, MobileTheme.space6)
                }

                if let notice = store.notice {
                    InlineNotice(text: notice, kind: store.noticeIsError ? .error : .info)
                        .padding(.top, MobileTheme.space3)
                }

                // 미확인 계정의 출구 — "이미 가입된 이메일"에서 코드 화면으로 간다(가입 도중 앱을 닫은 사람의 유일한 길).
                if store.offersConfirmationExit {
                    AingButton(MobileSignUpText.confirmExit, kind: .plain, size: .sm) { beginConfirmation(email: store.email) }
                        .disabled(store.isSubmitting || store.isResending)
                        .padding(.top, MobileTheme.space2)
                }

                AingButton(store.primaryTitle, kind: .filled, size: .lg, fillsWidth: true, isBusy: store.isSubmitting, action: submit)
                    .disabled(!store.isPrimaryEnabled(code: code))
                    .padding(.top, MobileTheme.space4)

                if store.stage == .confirmCode {
                    // 재전송 + 고정 도움말(이미 인증된 계정이면 메일이 오지 않는다 — 그 사람이 할 일은 로그인이다).
                    MobileResendRow(title: store.resendTitle, isEnabled: store.isResendEnabled) {
                        Task { await store.resendCode() }
                    }
                    .padding(.top, MobileTheme.space2)
                    Text(MobileSignUpText.confirmHelp)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        .padding(.top, MobileTheme.space2)
                }
            }
        } footer: {
            EmptyView()
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .animation(.easeInOut(duration: 0.22), value: store.stage)
        .task {
            // 출구로 열렸으면 코드를 보내고 코드 단계에 선다. 한 번만(다시 그려질 때마다 메일이 나가면 서버 간격에 걸린다).
            guard let confirmEmail, !didBeginConfirmation else { return }
            didBeginConfirmation = true
            await store.beginConfirmation(email: confirmEmail)
        }
        // 코드 단계로 넘어가면 커서를 코드 칸으로 — 없으면 사용자가 칸부터 눌러야 한다(재설정 화면과 같다).
        .onChange(of: store.stage) { _, stage in
            if stage == .confirmCode { focused = .code } else if focused == .code { focused = nil }
        }
        .task(id: store.displayName) {
            // 입력이 멈춘 뒤 0.5초(맥과 같은 쉼) — 한 글자마다 서버를 두드리지 않는다.
            guard store.stage == .account else { return }
            try? await Task.sleep(for: .seconds(Self.previewDebounceSeconds))
            guard !Task.isCancelled else { return }
            await store.checkDisplayName()
        }
        .onChange(of: store.teamCode) { _, new in
            // 대문자 · 공백/하이픈 제거(맥 TeamCodeField 의 uppercases + allowsSpace:false). 바뀔 때만 되써 루프를 만들지 않는다.
            let normalized = SupabaseWorkService.normalizeInviteCode(new)
            if normalized != new {
                store.teamCode = normalized
                return
            }
            previewDebounce?.cancel()
            previewDebounce = Task { @MainActor in
                try? await Task.sleep(for: .seconds(Self.previewDebounceSeconds))
                guard !Task.isCancelled else { return }
                store.previewTeamCode()
            }
        }
        // 화면을 떠나면 날아가 있는 왕복과 카운트다운만 끊는다(상태는 그대로 — 서버의 계정은 미확인으로 남고,
        // 다음 로그인/가입 시도의 문구가 다시 이 화면으로 데려온다).
        .onDisappear {
            previewDebounce?.cancel()
            store.cancelPendingWork()
        }
    }

    // MARK: - 계정 칸

    private var accountGroup: some View {
        @Bindable var store = store
        return InsetGroup {
            inputRow("person.text.rectangle") {
                TextField(text: $store.displayName, prompt: prompt(MobileSignUpText.displayName)) { Text(MobileSignUpText.displayName) }
                    .textContentType(.nickname)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focused, equals: .displayName)
                    .onSubmit { focused = .email }
                    .font(.body)
                    .foregroundStyle(MobileTheme.label)
            }
            inputRow("envelope") {
                TextField(text: $store.email, prompt: prompt(MobileSignUpText.email)) { Text(MobileSignUpText.email) }
                    .textContentType(.username)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focused, equals: .email)
                    .onSubmit { focused = .password }
                    .font(.body)
                    .foregroundStyle(MobileTheme.label)
            }
            inputRow("lock", last: true) {
                SecureField(text: $store.password, prompt: prompt(MobileSignUpText.password)) { Text(MobileSignUpText.password) }
                    .textContentType(.newPassword)
                    .submitLabel(.next)
                    .focused($focused, equals: .password)
                    .onSubmit { focused = .teamCode }
                    .font(.body)
                    .foregroundStyle(MobileTheme.label)
            }
        }
    }

    // MARK: - 초대 코드(선택)

    @ViewBuilder
    private var inviteBlock: some View {
        @Bindable var store = store
        InsetGroup {
            inputRow("key", last: true) {
                TextField(text: $store.teamCode, prompt: prompt(store.inviteCodeLabel)) { Text(store.inviteCodeLabel) }
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .submitLabel(.go)
                    .focused($focused, equals: .teamCode)
                    .onSubmit(submit)
                    .font(.body)
                    .foregroundStyle(MobileTheme.label)
            }
        }
        // 미리보기 한 줄: 찾은 팀 요약(안내색) · 못 찾음/확인 중(못 찾음은 오류색). 없으면 도움말(없어도 가입할 수 있어요).
        if let line = store.previewLine {
            InlineNotice(text: line.text, kind: line.isSuccess || line.text == MobileSignUpText.previewChecking ? .info : .error)
                .padding(.top, MobileTheme.space2)
        } else {
            Text(store.inviteCodeHelp)
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                .padding(.top, 6)
        }
    }

    // MARK: - 만 14세 · 약관(필수 · 기본 꺼짐)

    /// 체크 둘 + 두 링크(누르면 시스템 브라우저가 GitHub Pages 문서를 연다 — 약관 본문에 괴롭힘·혐오·음란물 무관용과 계정 정지가 적혀 있다).
    private var consentBlock: some View {
        @Bindable var store = store
        return VStack(alignment: .leading, spacing: 0) {
            InsetGroup {
                GroupRow(divider: .inset(MobileTheme.cardPadding)) {
                    Toggle(isOn: $store.ageConfirmed) {
                        Text(MobileSignUpText.ageCheck).font(.body).foregroundStyle(MobileTheme.label)
                    }
                    .toggleStyle(MobileCheckToggleStyle())
                }
                GroupRow(divider: .none) {
                    Toggle(isOn: $store.termsAgreed) {
                        Text(MobileSignUpText.termsCheck).font(.body).foregroundStyle(MobileTheme.label)
                    }
                    .toggleStyle(MobileCheckToggleStyle())
                }
            }
            HStack(spacing: 12) {
                Button(MobileSignUpText.termsLink) { openURL(MobileSignUpText.termsURL) }
                Button(MobileSignUpText.privacyLink) { openURL(MobileSignUpText.privacyURL) }
            }
            .font(.footnote)
            .tint(MobileTheme.accent)
            .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
            .padding(.top, 8)
        }
    }

    // MARK: - 공용 조각(로그인 화면과 같은 모양)

    private func inputRow<Content: View>(_ icon: String, last: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        GroupRow(
            divider: last ? .none : .inset(MobileTheme.cardPadding + iconWidth + MobileTheme.space3),
            minHeight: MobileLoginMetrics.rowHeight
        ) {
            fieldIcon(icon)
            content()
        }
    }

    /// 자리표시자: 3단 글자(회색) — 로그인 화면과 같다.
    private func prompt(_ text: String) -> Text {
        Text(text).foregroundStyle(MobileTheme.label3Text)
    }

    private func fieldIcon(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.body)
            .foregroundStyle(MobileTheme.label2)
            .frame(width: iconWidth)
            .accessibilityHidden(true)
    }

    /// 조합 확정(포커스 내리기) → 다음 차례에 스토어 제출(머리 주석 ★). 막는 일은 스토어 가드가 한다 — 여기서 먼저 끊지 않는다.
    /// 코드 단계의 주 버튼만 다른 함수를 탄다(코드는 화면이 쥐므로 값을 실어 보낸다 — 재설정 화면과 같은 규약).
    private func submit() {
        focused = nil
        let code = code
        Task { @MainActor in
            await Task.yield()
            if store.stage == .confirmCode {
                await store.verifyCode(code)
            } else {
                store.submit()
            }
        }
    }

    /// 미확인 계정의 출구(가입 화면 안 · "이미 가입된 이메일"). 코드 칸은 비우고 시작한다 — 새 코드가 올 것이다.
    private func beginConfirmation(email: String) {
        focused = nil
        code = ""
        Task { @MainActor in
            await Task.yield()
            await store.beginConfirmation(email: email)
        }
    }
}
#endif
