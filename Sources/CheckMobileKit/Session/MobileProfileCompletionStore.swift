import CheckCore
import Foundation
import Observation

// 소셜 첫 로그인 — 별명 · 만 14세 · 약관 한 화면(1.0.20 · 명세 14-3 · 계약 §3-1 `complete_profile` · `check_display_name` · §13-5).
// 이 계정의 `app_bootstrap.me.display_name_pending` 이 참이면 탭 앞에 선다(닫을 수 없음 — 그만두기는 로그아웃).
// 별명은 입력이 멈춘 뒤(0.5초 — 화면 몫) `check_display_name`(로그인 토큰)으로 미리 검사한다. 글자는 안드로이드 판 10 과 같다.
// ok 면 서버 문을 다시 읽고(display_name_pending=false · 동의 판) 그 뒤에 '마침'으로 적는다 — 그 사이 한 번 확인 화면이 같은 판을 다시 묻지 않게.

/// 별명 이유 한 줄(가입 화면 · 나 → 프로필과 같은 문장 — 안드로이드 `DisplayNameText`).
package enum MobileDisplayNameText {
    package static let checking = "확인 중"
    package static let available = "쓸 수 있는 별명이에요"
    package static let taken = MeText.displayNameTaken
    package static let forbiddenWord = "쓸 수 없는 말이 들어 있어요"
    package static let impersonation = "운영자로 오해할 수 있는 별명은 쓸 수 없어요"
    package static let invalid = "쓸 수 없는 별명이에요"

    /// `check_display_name` · `complete_profile` 상태 → 이유(ok · 모르는 낱말은 nil).
    package static func reason(_ status: RPCStatus?) -> String? {
        switch status {
        case .taken?: return taken
        case .forbiddenWord?: return forbiddenWord
        case .impersonation?: return impersonation
        case .invalid?: return invalid
        default: return nil
        }
    }
}

package enum MobileProfileCompletionText {
    package static let title = "별명을 정해 주세요"
    package static let body = "그룹 사람들이 보는 이름이에요 · 나 탭에서 바꿀 수 있어요"
    package static let displayName = "별명"
    package static let ageCheck = "만 14세 이상이에요"
    package static let termsCheck = "이용약관과 개인정보 처리방침에 동의해요"
    package static let start = "시작하기"
    package static let signOut = "로그아웃"
    package static let nameRequired = "별명을 입력해 주세요"
    package static let ageRequired = "만 14세 이상만 가입할 수 있어요"
    package static let termsRequired = "이용약관과 개인정보 처리방침에 동의해 주세요"
    package static let failed = "별명을 저장하지 못했어요 · 잠시 뒤 다시 시도해 주세요"
    /// 로그인 전 약관 판(로그인 뒤에는 `app_bootstrap.release.terms_version` 이 이긴다 — 맥 `GroupTermsVersion.fallback` 과 같다).
    package static let fallbackTermsVersion = "2026-12-01"

    /// `complete_profile` 상태 → 한 줄(ok 면 nil).
    package static func line(_ status: RPCStatus?) -> String? {
        switch status {
        case .ok?: return nil
        case .ageRequired?: return ageRequired
        case .termsRequired?: return termsRequired
        default: return MobileDisplayNameText.reason(status) ?? failed
        }
    }
}

@MainActor
@Observable
package final class MobileProfileCompletionStore {
    package enum NameCheck: Equatable, Sendable {
        case checking(String)
        case available(String)
        case rejected(String, message: String)

        var name: String {
            switch self {
            case .checking(let name), .available(let name), .rejected(let name, _): return name
            }
        }
    }

    package var displayName = ""
    package var ageConfirmed = false
    package var termsAgreed = false
    package private(set) var notice: String?
    package private(set) var isSubmitting = false
    package private(set) var nameCheck: NameCheck?
    /// 이 실행에서 별명 단계를 마친 계정.
    package private(set) var settledUserID: String?

    @ObservationIgnored private let session: MobileSessionStore
    @ObservationIgnored private var nameSerial = 0
    /// 데모 캡처용(`-AingCheckDemoProfile YES`) — 부트 없이 별명 화면을 세운다.
    @ObservationIgnored package var debugForceShow = false

    package init(session: MobileSessionStore) {
        self.session = session
    }

    /// 탭 앞에 세우는가 — 로그인했고 이 계정의 부트가 '별명 아직'(`display_name_pending`)이며 이 실행에서 마치지 않았다. 모드와 무관.
    package var needsProfile: Bool {
        guard session.isSignedIn, let user = session.userID else { return false }
        guard debugForceShow || session.bootstrap?.me?.displayNamePending == true else { return false }
        return settledUserID != user
    }

    private var trimmedName: String { displayName.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 지금 칸 글자에 대한 검사 줄만(칸을 고치면 앞 결과는 사라진다).
    package var nameLine: (text: String, isError: Bool)? {
        guard let check = nameCheck, check.name == trimmedName, !trimmedName.isEmpty else { return nil }
        switch check {
        case .checking: return (MobileDisplayNameText.checking, false)
        case .available: return (MobileDisplayNameText.available, false)
        case .rejected(_, let message): return (message, true)
        }
    }

    private var currentRejection: String? {
        if case .rejected(let name, let message)? = nameCheck, name == trimmedName { return message }
        return nil
    }

    package var canSubmit: Bool {
        !isSubmitting && !trimmedName.isEmpty && currentRejection == nil && ageConfirmed && termsAgreed
    }

    /// 실을 약관 판(이 계정의 `release.terms_version` — 없으면 게시한 판).
    package var termsVersion: String {
        session.bootstrap?.release?.termsVersion ?? MobileProfileCompletionText.fallbackTermsVersion
    }

    /// 별명 미리 검사(디바운스는 화면 몫 — 여기선 늦게 떠난 검사가 이긴다). 함수 없음 · 망 실패 · 모르는 낱말 → 줄 없음(저장 결과로 본다).
    package func checkDisplayName() async {
        nameSerial += 1
        let serial = nameSerial
        let name = trimmedName
        guard !name.isEmpty else {
            nameCheck = nil
            return
        }
        nameCheck = .checking(name)
        let service = session.service
        let response = try? await session.withMobileSessionRetry { current in
            try await service.checkDisplayName(name, accessToken: current.accessToken)
        }
        guard serial == nameSerial else { return }
        guard let response = response ?? nil else {
            nameCheck = nil
            return
        }
        if response.status == .ok {
            nameCheck = .available(name)
        } else if let reason = MobileDisplayNameText.reason(response.status) {
            nameCheck = .rejected(name, message: reason)
        } else {
            nameCheck = nil
        }
    }

    /// [시작하기]. 가드(별명 → 미리 검사 거절 → 만 14세 → 약관)에 걸리면 한 줄. ok 면 서버 문을 다시 읽은 뒤 '마침'.
    package func submit() async {
        guard !isSubmitting, needsProfile, let user = session.userID else { return }
        let name = trimmedName
        if name.isEmpty { notice = MobileProfileCompletionText.nameRequired; return }
        if let rejection = currentRejection { notice = rejection; return }
        if !ageConfirmed { notice = MobileProfileCompletionText.ageRequired; return }
        if !termsAgreed { notice = MobileProfileCompletionText.termsRequired; return }
        notice = nil
        isSubmitting = true
        defer { isSubmitting = false }
        let version = termsVersion
        let generation = session.generation
        let service = session.service
        let response: CompleteProfileResponse?
        do {
            response = try await session.withMobileSessionRetry { current in
                try await service.completeProfile(accessToken: current.accessToken, displayName: name, ageConfirmed: true, termsVersion: version)
            }
        } catch {
            guard generation == session.generation else { return }
            notice = AuthErrorRules.classify(error) == .cancelled ? nil : MobileProfileCompletionText.failed
            return
        }
        guard generation == session.generation, session.userID == user else { return }
        guard let response else {
            // 함수 없는 서버(옛 묶음) — 이 단계로 사람을 가두지 않는다.
            // 〔1.0.25 · A04〕 별명 단계는 새 계정에만 선다 — 마친 그 자리에서 첫 안내를 적는다(탭보다 먼저).
            session.firstRunGuide.markNewAccount(user)
            settledUserID = user
            return
        }
        if response.status == .ok {
            await session.recheckServerGate(.signedIn)?.value
            guard generation == session.generation else { return }
            session.firstRunGuide.markNewAccount(user)
            settledUserID = user
            return
        }
        if let reason = MobileDisplayNameText.reason(response.status) { nameCheck = .rejected(name, message: reason) }
        notice = MobileProfileCompletionText.line(response.status)
    }

    package func signOut() async {
        await session.signOut()
    }

    package func reset() {
        displayName = ""
        ageConfirmed = false
        termsAgreed = false
        notice = nil
        isSubmitting = false
        nameCheck = nil
        nameSerial += 1
    }
}
