#if os(iOS)
import AuthenticationServices
import CheckCore
import SwiftUI
import UIKit

// 구글 · 애플 로그인 화면 조각(1.0.20 · 명세 14-1 · 14-2 · 14-3). 논리는 `MobileSocialSignInStore` · `MobileProfileCompletionStore`.

/// 브라우저 로그인 창(구글) — 시스템 `ASWebAuthenticationSession`. 앱 창 위에 시스템 시트로 뜬다(사람이 단추를 눌렀을 때만).
/// `ephemeral` 이면 저장된 로그인(쿠키)을 쓰지 않는 창이다 — 계정 삭제 전 다시 확인에서만(대표 #d_HTFKRoLs8AMI). 평소 로그인은 끈다.
/// `cancel()` 은 떠 있는 창을 닫고 기다리던 쪽을 nil(취소)로 끝낸다 — 시스템 완료 처리기가 늦게 와도 두 번 끝내지 않는다.
@MainActor
final class MobileWebAuthenticator: NSObject, MobileWebAuthenticating, ASWebAuthenticationPresentationContextProviding {
    private var current: ASWebAuthenticationSession?
    private var continuation: CheckedContinuation<URL?, Error>?

    func callback(for url: URL, callbackScheme: String, ephemeral: Bool) async throws -> URL? {
        // 앞 창이 남아 있으면 '닫음'으로 끝낸다(기다리던 쪽이 영원히 매달리지 않게).
        cancel()
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            // 〔1.0.24 · F09 · 대표 #d_0hQrVzU9RDoa〕 완료 처리기는 `@Sendable` — 이 클래스가 @MainActor 라 그냥 두면 Swift 6 이 처리기를
            // 메인 격리로 추론하고, 시스템이 메인 밖에서 부르면 `_dispatch_assert_queue_fail` 로 꺼진다(12-01 방향 콜백 a98cd718 과 같은 덫).
            // 결과만 들고 메인으로 넘어가 끝낸다.
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { @Sendable [weak self] callback, error in
                let result: Result<URL?, Error>
                if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
                    result = .success(nil)
                } else if let error {
                    result = .failure(error)
                } else {
                    result = .success(callback)
                }
                Task { @MainActor [weak self] in self?.finish(result) }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = ephemeral
            current = session
            if !session.start() {
                finish(.success(nil))
            }
        }
    }

    func cancel() {
        let session = current
        finish(.success(nil))
        session?.cancel()
    }

    private func finish(_ result: Result<URL?, Error>) {
        current = nil
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first.map { UIWindow(windowScene: $0) } ?? ASPresentationAnchor()
        }
    }
}

/// 애플 기기 안 로그인을 단추 없이 띄운다(계정 삭제 전 다시 확인 — 사람이 [영구 삭제]를 눌렀을 때만). 시스템 시트가 앱 창 위에 뜬다.
/// id_token 과 함께 `authorizationCode`(애플 연결 끊기용 · 5분 · 한 번)를 돌려준다. 사람이 닫으면 nil.
@MainActor
final class MobileAppleAuthorizer: NSObject, MobileAppleAuthorizing, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<MobileAppleCredential?, Error>?
    private var controller: ASAuthorizationController?

    func authorize(nonceSHA256: String) async throws -> MobileAppleCredential? {
        // 앞 요청이 남아 있으면 '닫음'으로 끝낸다(기다리던 쪽이 영원히 매달리지 않게).
        finish(.success(nil))
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.email]   // 로그인 단추와 같은 범위(위 주석)
        request.nonce = nonceSHA256
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        self.controller = controller
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            controller.performRequests()
        }
    }

    func cancel() {
        let controller = self.controller
        finish(.success(nil))
        controller?.cancel()
    }

    private func finish(_ result: Result<MobileAppleCredential?, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        controller = nil
        continuation.resume(with: result)
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        let credential = authorization.credential as? ASAuthorizationAppleIDCredential
        let idToken = credential?.identityToken.flatMap { String(data: $0, encoding: .utf8) }
        let code = credential?.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        MainActor.assumeIsolated {
            if let idToken, !idToken.isEmpty {
                finish(.success(MobileAppleCredential(idToken: idToken, authorizationCode: code)))
            } else {
                finish(.failure(URLError(.badServerResponse)))
            }
        }
    }

    nonisolated func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let canceled = (error as? ASAuthorizationError)?.code == .canceled
        MainActor.assumeIsolated {
            finish(canceled ? .success(nil) : .failure(error))
        }
    }

    nonisolated func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first.map { UIWindow(windowScene: $0) } ?? ASPresentationAnchor()
        }
    }
}

/// [Apple로 계속하기](시스템 단추) · [Google로 계속하기] · 실패 한 줄.
struct MobileSocialButtons: View {
    let social: MobileSocialSignInStore
    @Environment(\.colorScheme) private var colorScheme

    /// 〔R07〕 구글 단추 색 — developers.google.com/identity/branding-guidelines 의 밝은 · 어두운 테마 값(안드로이드 SocialSignInSlot 과 같음).
    private var googleColors: (fill: Color, stroke: Color, text: Color) {
        colorScheme == .dark
            ? (Self.rgb(0x131314), Self.rgb(0x8E918F), Self.rgb(0xE3E3E3))
            : (Self.rgb(0xFFFFFF), Self.rgb(0x747775), Self.rgb(0x1F1F1F))
    }

    private static func rgb(_ hex: Int) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    var body: some View {
        VStack(spacing: MobileTheme.space2) {
            SignInWithAppleButton(.continue) { request in
                // 메일 범위는 꼭 묻는다 — 맥 · 안드로이드 브라우저 흐름(GoTrue 기본 'email name')과 같게. 사람은 애플 시트에서
                // '이메일 가리기'를 고를 수 있다. 메일 없는 애플 토큰은 로그인 서버 · 가입 트리거가 받지 않을 수 있다.
                request.requestedScopes = [.email]
                request.nonce = social.beginApple()
            } onCompletion: { result in
                Task { @MainActor in
                    switch result {
                    case .success(let authorization):
                        let credential = authorization.credential as? ASAuthorizationAppleIDCredential
                        let token = credential?.identityToken.flatMap { String(data: $0, encoding: .utf8) }
                        await social.finishApple(idToken: token, error: token == nil ? URLError(.badServerResponse) : nil)
                    case .failure(let error):
                        // 사람이 닫았으면 아무 일도 없다(명세 14-1 '취소하면 아무 일도 없습니다').
                        let canceled = (error as? ASAuthorizationError)?.code == .canceled
                        await social.finishApple(idToken: nil, error: canceled ? nil : error)
                    }
                }
            }
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(height: 50)
            .clipShape(Capsule())
            .disabled(social.isWorking)
            .accessibilityLabel(Text(MobileSocialText.apple))

            Button {
                Task { await social.signInWithGoogle() }
            } label: {
                HStack(spacing: 10) {
                    if social.working == .google {
                        ProgressView()
                    } else {
                        MobileGoogleLogo().frame(width: 20, height: 20)  // 〔1.0.25 출시 전 R07〕 공식 G 로고(전엔 보라 글자 'G')
                    }
                    Text(MobileSocialText.google).font(.body.weight(.semibold)).foregroundStyle(googleColors.text)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                // 〔1.0.25 출시 전 R07〕 구글 브랜딩 지침의 단추 색(밝은 테마 흰 바탕 · 어두운 테마 #131314) — 안드로이드와 같은 값.
                // 지침: 색 'G'를 밝은 · 어두운 · 중립 말고 다른 색 바탕에 두지 않는다(앱 남색 surface 가 걸릴 수 있어 바꿨다). 구성은 두 모드 같음.
                .background(Capsule().fill(googleColors.fill))
                .overlay(Capsule().strokeBorder(googleColors.stroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(social.isWorking)

            if let notice = social.notice {
                InlineNotice(text: notice, kind: .error)
            }
        }
    }
}

/// 가는 줄 "또는 이메일로".
struct MobileEmailDivider: View {
    var body: some View {
        HStack(spacing: 10) {
            Rectangle().fill(MobileTheme.separator).frame(height: 1)
            Text(MobileSocialText.emailDivider).font(.footnote).foregroundStyle(MobileTheme.label2).fixedSize()
            Rectangle().fill(MobileTheme.separator).frame(height: 1)
        }
    }
}

/// 켜는 날부터의 가입 화면(§13-5 — 새 가입은 구글 · 애플로만). 이메일은 '기존 계정 로그인'만 남는다.
struct MobileSocialSignUpView: View {
    let social: MobileSocialSignInStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        MobileCenteredScreen {
            VStack(spacing: 0) {
                MobileBrandHeader(mood: .working, title: MobileSocialText.signUpTitle, message: MobileSocialText.signUpLead)
                MobileSocialButtons(social: social)
                    .padding(.top, MobileTheme.space6)
                Text(MobileSocialText.existingEmailHelp)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                    .multilineTextAlignment(.center)
                    .padding(.top, MobileTheme.space4)
            }
        } footer: {
            AingButton(MobileSocialText.backToLogin, kind: .plain, size: .sm) { dismiss() }
                .frame(maxWidth: .infinity)
        }
        .toolbar(.hidden, for: .navigationBar)
    }
}

/// 소셜 첫 로그인 — 별명 · 만 14세 · 약관(닫을 수 없음 · 그만두기는 로그아웃).
struct MobileProfileCompletionView: View {
    let store: MobileProfileCompletionStore
    @Environment(\.openURL) private var openURL

    var body: some View {
        @Bindable var store = store
        MobileCenteredScreen {
            VStack(alignment: .leading, spacing: 0) {
                MobileBrandHeader(mood: .working, title: MobileProfileCompletionText.title, message: MobileProfileCompletionText.body)
                InsetGroup {
                    GroupRow(divider: .none, minHeight: MobileLoginMetrics.rowHeight) {
                        Image(systemName: "person.text.rectangle").foregroundStyle(MobileTheme.label2).accessibilityHidden(true)
                        TextField(text: $store.displayName, prompt: Text(MobileProfileCompletionText.displayName).foregroundStyle(MobileTheme.label3Text)) {
                            Text(MobileProfileCompletionText.displayName)
                        }
                        .textContentType(.nickname)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                    }
                }
                .padding(.top, MobileTheme.space6)
                // 별명 칸 아래 한 줄(쓸 수 있어요 · 이유). 높이를 지켜 체크 칸이 흔들리지 않게.
                Text(store.nameLine?.text ?? " ")
                    .font(.footnote)
                    .foregroundStyle(store.nameLine?.isError == true ? MobileTheme.danger : MobileTheme.label2)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                    .padding(.top, 6)
                InsetGroup {
                    GroupRow(divider: .inset(MobileTheme.cardPadding)) {
                        checkRow(MobileProfileCompletionText.ageCheck, isOn: $store.ageConfirmed)
                    }
                    GroupRow(divider: .none) {
                        checkRow(MobileProfileCompletionText.termsCheck, isOn: $store.termsAgreed)
                    }
                }
                .padding(.top, MobileTheme.space3)
                HStack(spacing: 12) {
                    Button(MobileSignUpText.termsLink) { openURL(MobileSignUpText.termsURL) }
                    Button(MobileSignUpText.privacyLink) { openURL(MobileSignUpText.privacyURL) }
                }
                .font(.footnote)
                .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
                .padding(.top, 8)
                if let notice = store.notice {
                    InlineNotice(text: notice, kind: .error).padding(.top, MobileTheme.space3)
                }
                AingButton(MobileProfileCompletionText.start, kind: .filled, size: .lg, fillsWidth: true, isBusy: store.isSubmitting) {
                    Task { await store.submit() }
                }
                .disabled(!store.canSubmit)
                .padding(.top, MobileTheme.space4)
            }
        } footer: {
            AingButton(MobileProfileCompletionText.signOut, kind: .plain, size: .sm) {
                Task { await store.signOut() }
            }
            .frame(maxWidth: .infinity)
        }
        .task(id: store.displayName) {
            // 입력이 멈춘 뒤 0.5초(맥과 같은 쉼) — 한 글자마다 서버를 두드리지 않는다.
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await store.checkDisplayName()
        }
    }

    private func checkRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title).font(.body).foregroundStyle(MobileTheme.label)
        }
        .toggleStyle(MobileCheckToggleStyle())
    }
}

/// 체크 칸(동그라미 체크) — 스위치가 아니라 '동의' 모양.
struct MobileCheckToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(configuration.isOn ? MobileTheme.accent : MobileTheme.label3)
                configuration.label
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}
#endif
