#if os(iOS)
import CheckMobileShared
import SwiftUI

/// 로그인 화면(SPEC-ios §2 · 재디자인 B): 이메일·비밀번호 로그인 + 맨 아래 두 길(가입하기 · 비밀번호를 잊었어요 — w16).
/// 가운데 정렬 — 아잉 + 워드마크 · 입력 그룹(자리표시 회색) · 로그인 버튼(맥 startGradient — 로그인 전용) · 맨 아래 두 길.
///
/// 로그인 아래 화면(가입 `MobileSignUpView` · 재설정 `MobilePasswordResetView`)은 이 뷰의 `NavigationStack` 에 쌓인다 —
/// 뒤로 가는 길이 시스템 뒤로 버튼 하나라 닫기를 따로 두지 않는다. 로그인 화면 자체는 막대를 숨긴다(가운데 정렬이 막대만큼 내려앉지 않게).
/// 예전엔 "가입은 맥 앱에서 해요 / 재설정은 맥 앱에서" 두 줄이었다 — 맥이 없는 사용자(앱스토어)가 생긴다(SPEC 작업 B).
struct MobileLoginView: View {
    let session: MobileSessionStore
    /// 구글 · 애플 로그인(1.0.20). 문(`session.socialLoginOpen`)이 열렸을 때만 단추가 선다.
    var social: MobileSocialSignInStore? = nil
    /// 데모 라우트(`signup` · `reset`)로 바로 열 아래 화면. 실제 실행은 nil.
    var initialRoute: MobileAuthRoute? = nil

    @State private var email = ""
    @State private var password = ""
    @State private var path: [MobileAuthRoute] = []
    @State private var didOpenInitialRoute = false
    @FocusState private var focused: Field?
    /// 입력 줄 기호 칸 폭(글자 크기를 따라 — 고정 24pt 면 접근성 크기에서 기호가 자리표시 글자를 덮었다, AX3 실측).
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = MobileLoginMetrics.iconWidth

    private enum Field { case email, password }

    var body: some View {
        NavigationStack(path: $path) {
            loginScreen
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: MobileAuthRoute.self) { route in
                    destination(route)
                        .pushedBarFollowsAppScheme()
                }
        }
        .onAppear {
            if let initialRoute, !didOpenInitialRoute {
                didOpenInitialRoute = true
                path = [initialRoute]
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: MobileAuthRoute) -> some View {
        switch route {
        case .signUp:
            if let social, session.socialLoginOpen {
                // 켜는 날부터 새 가입은 구글 · 애플로만(계약 §13-5). 이메일은 기존 계정 로그인만 남는다.
                MobileSocialSignUpView(social: social)
            } else {
                MobileSignUpView(session: session)
            }
        case .signUpConfirm(let email):
            // 미확인 계정의 출구 — 가입 화면을 코드 단계로 연다(들어가면서 코드를 다시 보낸다).
            MobileSignUpView(session: session, confirmEmail: email)
        case .passwordReset:
            // 지금 입력해 둔 이메일을 그대로 들고 넘어간다 — 재설정 화면에서 다시 타이핑시키지 않는다(맥 PasswordResetEntryLink).
            MobilePasswordResetView(session: session, email: email)
        }
    }

    private var loginScreen: some View {
        MobileCenteredScreen {
            VStack(spacing: 0) {
                // 〔1.0.20 · 명세 10〕 로그아웃 상태에서 초대 링크를 열었다 — 로그인 · 가입하면 그 초대로 이어진다.
                if let invite = session.signedOutInvite {
                    MobileInviteBanner(text: invite.bannerText, badgeName: invite.badgeName, photoURL: invite.photoURL,
                                       gameBlocksLine: invite.gameBlocksLine)
                        .padding(.bottom, MobileTheme.space4)
                }
                MobileBrandHeader(
                    mood: .working,
                    title: CheckMobileIdentifiers.appDisplayName,
                    message: "맥·PC의 aing-check 와 같은 계정으로 로그인해요"
                )

                if let social, session.socialLoginOpen {
                    // 명세 14-1: [애플로 계속하기] · [구글로 계속하기] · "또는 이메일로" · 이메일 로그인.
                    MobileSocialButtons(social: social)
                        .padding(.top, MobileTheme.space6)
                    MobileEmailDivider()
                        .padding(.top, MobileTheme.space4)
                }

                InsetGroup {
                    GroupRow(divider: .inset(MobileTheme.cardPadding + iconWidth + MobileTheme.space3), minHeight: MobileLoginMetrics.rowHeight) {
                        fieldIcon("envelope")
                        TextField(text: $email, prompt: prompt("이메일")) { Text("이메일") }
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
                    GroupRow(divider: .none, minHeight: MobileLoginMetrics.rowHeight) {
                        fieldIcon("lock")
                        SecureField(text: $password, prompt: prompt("비밀번호")) { Text("비밀번호") }
                            .textContentType(.password)
                            .submitLabel(.go)
                            .focused($focused, equals: .password)
                            .onSubmit(signIn)
                            .font(.body)
                            .foregroundStyle(MobileTheme.label)
                    }
                }
                .padding(.top, MobileTheme.space6)

                if let notice = session.notice {
                    InlineNotice(text: notice, kind: .error)
                        .padding(.top, MobileTheme.space3)
                    // ★ 미확인 계정의 출구(SPEC-signup-otp 작업 P). 가입 도중 앱을 닫은 사람은 계정만 만들어진 채
                    //   미확인이라 로그인하면 "이메일 확인 필요"만 본다 — 여기서 코드 화면으로 갈 길이 없으면 그 계정은
                    //   운영자가 Admin API 로 풀어 주기 전까지 영영 못 쓴다. 판정은 스토어(코어 매퍼의 문장)가 한다.
                    if MobileSignUpStore.offersConfirmationExit(for: notice) {
                        AingButton(MobileSignUpText.confirmExit, kind: .plain, size: .sm) {
                            path.append(.signUpConfirm(email: email))
                        }
                        .padding(.top, MobileTheme.space2)
                    }
                }

                // 〔새 디자인 §9〕 [로그인] = 주 단추(Btn.pri) — 옛 초록→청록 그라데이션 캡슐 + 남색 글 없앰. 글 · 막힘 · 도는 표시 그대로.
                AingButton(session.isSigningIn ? "로그인 중" : "로그인", kind: .filled, size: .lg, fillsWidth: true,
                           isBusy: session.isSigningIn, action: signIn)
                    .disabled(session.isSigningIn)
                    .padding(.top, MobileTheme.space4)
            }
        } footer: {
            // 두 길은 글자 버튼(채운 버튼은 로그인 하나). 큰 글자에서는 "계정이 없나요?" 와 "가입하기" 가 줄을 바꿔 선다.
            VStack(spacing: 0) {
                HStack(spacing: 2) {
                    Text(MobileSessionText.signUpPrompt)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                    AingButton(MobileSessionText.signUpAction, kind: .plain, size: .sm) {
                        path.append(.signUp(createTeam: false))
                    }
                }
                AingButton(MobileSessionText.forgotPassword, kind: .plain, size: .sm) {
                    path.append(.passwordReset)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            if email.isEmpty, let stored = session.storedEmail { email = stored }
        }
    }

    /// 자리표시자: 3단 글자(회색). 파랑·진한 색이면 이미 채운 값이나 링크처럼 읽힌다(비평 40).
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

    private func signIn() {
        focused = nil
        let email = email
        let password = password
        Task { await session.signIn(email: email, password: password) }
    }
}

/// 업데이트 필요 화면(SPEC-ios §2): 이 빌드 < 서버 최소 빌드 → App Store 열기. 로그인과 같은 가운데 정렬(시무룩한 아잉 — 막힌 상태).
struct MobileUpdateRequiredView: View {
    let minBuild: Int
    let currentBuild: Int
    /// 〔1.0.20〕 서버 문지기가 거절했을 때(426)의 서버 문구 — 있으면 본문을 그대로 바꾼다(명세 15). nil 이면 지금 글.
    var serverMessage: String? = nil
    var isRechecking = false
    /// [다시 확인] — 되돌리기로 풀렸을 때를 위해(명세 15 ◇). nil 이면 단추를 그리지 않는다.
    var onRecheck: (() -> Void)? = nil
    @Environment(\.openURL) private var openURL

    var body: some View {
        MobileCenteredScreen {
            VStack(spacing: 0) {
                MobileBrandHeader(
                    mood: .off,
                    title: MobileSessionText.updateTitle,
                    message: serverMessage ?? MobileSessionText.updateBody
                )
                InsetGroup {
                    // 필요한 빌드를 알 때만(서버가 거절만 하고 최소 빌드를 안 줬으면 지금 빌드 한 줄).
                    let knowsMinimum = minBuild > currentBuild
                    GroupRow(divider: knowsMinimum ? .inset(MobileTheme.cardPadding) : .none) {
                        buildRow("지금 빌드", value: "\(currentBuild)")
                    }
                    if knowsMinimum {
                        GroupRow(divider: .none) {
                            buildRow("필요한 빌드", value: "\(minBuild) 이상")
                        }
                    }
                }
                .padding(.top, MobileTheme.space6)
                AingButton(MobileSessionText.updateButton, kind: .filled, size: .lg, fillsWidth: true) {
                    openURL(MobileSessionText.appStoreURL)
                }
                .padding(.top, MobileTheme.space4)
                if let onRecheck {
                    AingButton(MobileSessionText.updateRecheck, kind: .plain, size: .md, isBusy: isRechecking, action: onRecheck)
                        .padding(.top, MobileTheme.space2)
                }
            }
        } footer: {
            EmptyView()
        }
    }

    @ViewBuilder
    private func buildRow(_ title: String, value: String) -> some View {
        Text(title)
            .font(.body)
            .foregroundStyle(MobileTheme.label2)
        Spacer(minLength: 8)
        Text(value)
            .font(MobileTheme.number(.body))
            .monospacedDigit()
            .foregroundStyle(MobileTheme.label)
    }
}

// MARK: - 로그인 · 업데이트 · 가입 · 재설정 공용(세션 화면 네 벌이 같은 틀을 쓴다 — w16 부터 파일 밖 두 화면도)

enum MobileLoginMetrics {
    /// 입력 줄 높이(시안 그룹 행 44 보다 조금 높게 — 손가락 입력칸).
    static let rowHeight: CGFloat = 52
    /// 입력 줄 기호 칸 폭(〔새 디자인 §9〕 22 · label2).
    static let iconWidth: CGFloat = 22
    /// 아잉 그림 크기(아잉 원본 192px — 3배 화면에서 크게 키우면 흐려진다).
    static let brandArt: CGFloat = 104
    /// 코드 칸 하나(〔새 디자인 §9〕 sf · 모서리 14 · 48 × 56 · 여섯).
    static let codeCellWidth: CGFloat = 48
    static let codeCellHeight: CGFloat = 56
    static let codeCellRadius: CGFloat = 14
}

/// 가운데 머리: 아잉(표정 = 상태) · 큰 제목 · 설명.
struct MobileBrandHeader: View {
    let mood: CharacterMood
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: MobileTheme.space3) {
            CharacterPortrait(id: nil, mood: mood, size: MobileLoginMetrics.brandArt, framed: false)
                .accessibilityHidden(true)
            // 〔새 디자인 §9 BrandHeader〕 제목 28 / 700 가운데 · 한 줄 13 label2.
            Text(title)
                .scaledFont(size: 28, weight: .bold, relativeTo: .title)
                .foregroundStyle(MobileTheme.label)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(MobileTheme.type13)
                .foregroundStyle(MobileTheme.label2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 6자리 코드 입력 그룹(비밀번호 재설정 · 가입 이메일 인증 **공용** — w16 SPEC-signup-otp 작업 P).
///
/// 두 흐름의 코드 단계는 화면상 완전히 같다: 어디로 보냈는지 알리는 두 줄 + 숫자 칸 하나. 한 벌로 두는 이유는 문구가 아니라
/// **동작**이다 — `.oneTimeCode`(메일 코드 자동 채움) · 숫자 키패드 · 고정폭 숫자 · 제출 키. 복사해 두면 한쪽만 고쳐지는 날이 온다.
///
/// 포커스 값은 부모의 Field 타입을 그대로 받는다(두 화면의 단계 집합이 다르다) — 그래서 제네릭이다.
struct MobileCodeEntryGroup<Field: Hashable>: View {
    /// 코드를 보낸 주소(정규화된 값). 주소를 잘못 적었을 때 스스로 알아챌 **유일한 단서**라 코드 칸보다 위에 둔다.
    let sentToEmail: String
    @Binding var code: String
    let field: Field
    @FocusState.Binding var focused: Field?
    let onSubmit: () -> Void
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = MobileLoginMetrics.iconWidth

    var body: some View {
        InsetGroup {
            GroupRow(divider: .inset(MobileTheme.cardPadding), minHeight: MobileTheme.rowHeightTwoLine) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(MobilePasswordResetText.sentTo)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                    Text(sentToEmail)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MobileTheme.label)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .accessibilityElement(children: .combine)
            }
        }
        // 〔새 디자인 §9〕 코드 = 칸 여섯(sf · 모서리 14 · 48 × 56) · 지금 칸 라벤더 테 2. 옛 한 줄 입력칸.
        MobileCodeCells(code: $code, field: field, focused: $focused, onSubmit: onSubmit)
            .padding(.top, MobileTheme.space3)
    }
}

/// 코드 칸 여섯. 입력은 **보이지 않는 TextField 하나**가 받는다 — 문자 자동 채우기(oneTimeCode) · 붙여넣기 ·
/// 숫자 자판 · [이동] 제출이 옛 입력칸과 같게 산다. 칸 여섯은 그 글을 그리기만 한다(누르면 아래 입력칸이 받는다).
/// 숫자만 · 여섯 자까지 담는다(칸 밖 일곱째 글이 보이지 않게 숨는 일을 막는다 — 검사 · 보내는 값은 옛과 같이 스토어가 정규화).
struct MobileCodeCells<Field: Hashable>: View {
    @Binding var code: String
    let field: Field
    @FocusState.Binding var focused: Field?
    let onSubmit: () -> Void

    var body: some View {
        let digits = Array(MobilePasswordResetStore.normalizedCode(code))
        let length = MobilePasswordResetStore.codeLength
        ZStack {
            // 자리표시는 빈 글 — 라벨이 자리표시로 칸 뒤에 비친다(캡처 실측). 이름은 아래 보이스오버 라벨이 말한다.
            TextField(text: $code, prompt: Text(verbatim: "")) { Text(MobilePasswordResetText.codeLabel) }
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .submitLabel(.go)
                .focused($focused, equals: field)
                .onSubmit(onSubmit)
                .foregroundStyle(Color.clear)
                .tint(Color.clear)
                .frame(maxWidth: .infinity, minHeight: MobileLoginMetrics.codeCellHeight)
                .accessibilityLabel(Text(MobilePasswordResetText.codeLabel))
            HStack(spacing: 8) {
                ForEach(0..<length, id: \.self) { index in
                    cell(index < digits.count ? String(digits[index]) : "",
                         isCurrent: focused == field && index == min(digits.count, length - 1))
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .onChange(of: code) { _, new in
            let cleaned = String(MobilePasswordResetStore.normalizedCode(new).prefix(length))
            if cleaned != new { code = cleaned }
        }
    }

    private func cell(_ digit: String, isCurrent: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: MobileLoginMetrics.codeCellRadius, style: .continuous)
        return Text(digit)
            .font(MobileTheme.number(.title2, weight: .semibold))
            .foregroundStyle(MobileTheme.label)
            .frame(maxWidth: MobileLoginMetrics.codeCellWidth, minHeight: MobileLoginMetrics.codeCellHeight)
            .background(shape.fill(MobileTheme.surface))
            .overlay(shape.strokeBorder(isCurrent ? MobileTheme.accent : MobileTheme.stroke,
                                        lineWidth: isCurrent ? 2 : MobileTheme.hairline))
    }
}

/// "코드가 안 왔나요? [다시 받기 (N초)]" 줄(재설정 · 가입 인증 공용). 채운 버튼은 화면당 하나라 여기선 글자 버튼이다.
struct MobileResendRow: View {
    let title: String
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 2) {
            Text(MobilePasswordResetText.resendPrompt)
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
            AingButton(title, kind: .plain, size: .sm, action: action)
                .disabled(!isEnabled)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 화면 높이 안에서 가운데로 모으고(짧은 화면의 아래 절반이 비지 않게), 넘치면 스크롤한다. `footer` 는 맨 아래에 붙는다.
struct MobileCenteredScreen<Content: View, Footer: View>: View {
    private let content: Content
    private let footer: Footer

    init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: MobileTheme.space6)
                    content
                    Spacer(minLength: MobileTheme.space6)
                    footer
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.bottom, MobileTheme.space4)
                // 폭은 화면 폭으로 못 박는다 — 유연한 틀(maxWidth)만 두면 큰 글자에서 자식의 이상 폭(520)으로 커져 글자가 화면 밖으로 잘렸다(AX3 실측).
                .frame(width: min(proxy.size.width, 520))
                .frame(width: proxy.size.width)
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(MobileTheme.background.ignoresSafeArea())
    }
}

/// 실행 직후(client_release · 복원) 잠깐 보이는 화면.
struct MobileLaunchingView: View {
    var body: some View {
        VStack(spacing: 16) {
            Text(CheckMobileIdentifiers.appDisplayName)
                .font(MobileTheme.title(.largeTitle))
                .foregroundStyle(MobileTheme.label)
            ProgressView()
                .accessibilityLabel(Text("불러오는 중"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MobileTheme.background.ignoresSafeArea())
    }
}
#endif

#if os(iOS)
/// 로그인 화면 위 초대 띠(명세 10). 누르는 곳은 없다 — 로그인 · 가입하면 앱이 그 초대 시트로 이어 간다.
struct MobileInviteBanner: View {
    let text: String
    /// 〔그룹 사진 1.0.23 · 계약 §8-3-6〕 사진이 있는 띠만 값이 있다(`MobileSignedOutInvite.badgeName`) — 그때 봉투 자리에 그룹 표지.
    var badgeName: String? = nil
    var photoURL: URL? = nil
    /// 〔1.0.25 · GGL §3-2〕 막힌 게임 한 줄(띠 글 아래 · 회색).
    var gameBlocksLine: String? = nil

    var body: some View {
        // 표지 갈래는 가운데 정렬 — 기준선 정렬이면 글자 없는 28pt 네모의 바닥이 첫 줄 기준선에 붙어 위로 솟는다.
        HStack(alignment: badgeName == nil ? .firstTextBaseline : .center, spacing: 8) {
            if let badgeName {
                // 띠는 .combine 이고 글자에 이미 이름이 있다 — 표지는 숨긴다(계약 §8-3-5).
                GroupBadgeIcon(name: badgeName, url: photoURL, size: 28).accessibilityHidden(true)
            } else {
                Image(systemName: "envelope.open")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MobileTheme.accent)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(MobileTheme.label)
                    .fixedSize(horizontal: false, vertical: true)
                if let gameBlocksLine {
                    Text(gameBlocksLine)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, MobileTheme.cardPadding)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous).fill(MobileTheme.accentTint))
        .accessibilityElement(children: .combine)
    }
}
#endif
