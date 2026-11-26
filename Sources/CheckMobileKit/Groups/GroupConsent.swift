import CheckCore
import Foundation

// 기존 사용자 나이 · 약관 한 번 확인(그룹 개편 SF-09 · 명세 14-4 · 계약 §13-7 '약관 판 글자').
// 세 기기 같은 규칙(총괄 전달 11-26 — 안드로이드 · CheckCore 와 맞춤):
//   ① **그룹 모드에서만** 띄운다(app_bootstrap mode='group'). legacy · 함수 없음 · 모름은 띄우지 않는다.
//   ② 띄울 까닭: `me.age_confirmed == false` 이거나 `me.terms_version` 이 `release.terms_version`(지금 시행 판)과 다르다.
//   ③ **대결 중이면 판이 끝난 뒤로 미룬다**(수 시계 · 침묵 판정이 걸린 판을 덮지 않는다 — 확성기 배너 · 생일 선물과 같은 대접).
//   ④ 한번 화면에 서면 [확인] 전에는 닫히지 않는다(닫을 수 없는 전체 화면).
// 값은 11-28 CheckCore 공용 층(app_bootstrap)을 합칠 때 `applyConsent` 로 들어온다. 그 전에는 데모만 채운다.

package enum GroupConsentText {
    package static let title = "한 가지만 확인할게요"
    package static let ageCheck = "만 14세 이상입니다"
    package static let termsCheck = "바뀐 이용약관과 개인정보 처리방침에 동의합니다"
    /// 서버가 다른 글을 주지 않을 때의 작은 글(켜는 날이 밀리면 서버 글로 바뀐다 — 명세 14-4).
    package static let defaultNote = "12월 1일부터 '팀'이 '그룹'이 되면서 약관과 처리방침이 바뀌어요"
    package static let confirm = "확인"
    package static let failed = "확인하지 못했어요. 잠시 뒤 다시 눌러 주세요"
    /// '만 14세가 안 됐어요' → 쓸 수 없다는 안내 + [로그아웃] [계정 삭제](대표 #d_OmMkwSxy2YaR "쓸 수 없다고 알리고 로그아웃·계정 삭제 단추를 보여 주기" — 세 기기 같음).
    package static let under14 = "만 14세가 안 됐어요"
    package static let under14Title = "만 14세 미만은 아잉체크를 쓸 수 없어요"
    package static let under14Body = "로그아웃하거나 계정을 지울 수 있어요."
    package static let signOut = "로그아웃"
    package static let deleteAccount = "계정 삭제"
    package static let back = "돌아가기"
}

package enum GroupConsentRules {
    /// ①② — 확인이 필요한 계정인가(판정 한 곳). `currentTerms` 를 모르면 `confirm_age` 에 실을 판이 없어 띄우지 않는다.
    package static func needsConfirm(mode: ServerMode?, ageConfirmed: Bool?, myTerms: String?, currentTerms: String?) -> Bool {
        guard mode?.isGroup == true else { return false }
        guard let currentTerms, !currentTerms.isEmpty else { return false }
        if ageConfirmed == false { return true }
        return myTerms != currentTerms
    }

    /// ③④ — 지금 화면에 세울까. 이미 서 있으면 판이 시작돼도 내리지 않는다(내리면 [확인] 중이던 사람이 놓친다).
    package static func shouldPresent(pending: Bool, onScreen: Bool, matchScreenVisible: Bool, liveMatch: Bool) -> Bool {
        guard pending else { return false }
        if onScreen { return true }
        return !matchScreenVisible && !liveMatch
    }

    /// [확인]을 누를 수 있나 — 체크 둘 다 · 보내는 중 아님.
    package static func canConfirm(age: Bool, terms: Bool, isSubmitting: Bool) -> Bool { age && terms && !isSubmitting }
}

/// 확인 화면 한 벌의 상태(스토어가 쥔다).
package struct GroupConsentState: Equatable, Sendable {
    package enum Stage: Equatable, Sendable {
        case ask
        /// '만 14세가 안 됐어요'를 골랐다 — 쓸 수 없다는 안내 + [로그아웃] [계정 삭제].
        case under14
    }

    /// `confirm_age(p_terms_version)` 에 실을 지금 시행 판.
    package var termsVersion: String
    package var note: String
    package var stage: Stage = .ask
    package var isSubmitting = false
    package var failed = false

    package init(termsVersion: String, note: String? = nil) {
        self.termsVersion = termsVersion
        let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.note = trimmed.isEmpty ? GroupConsentText.defaultNote : trimmed
    }
}

extension GroupsStore {
    /// app_bootstrap 을 읽은 뒤(또는 데모) 부른다. 확인이 필요 없으면 들고 있던 화면 상태를 지운다.
    package func applyConsent(mode: ServerMode?, ageConfirmed: Bool?, myTerms: String?, currentTerms: String?, note: String? = nil) {
        guard GroupConsentRules.needsConfirm(mode: mode, ageConfirmed: ageConfirmed, myTerms: myTerms, currentTerms: currentTerms),
              let currentTerms else {
            consent = nil
            return
        }
        if consent?.termsVersion == currentTerms { return }  // 같은 판이면 고르던 단계 · 보내는 중을 지킨다
        consent = GroupConsentState(termsVersion: currentTerms, note: note)
    }

    /// [확인] — `confirm_age(p_terms_version)`. 성공하면 화면을 내린다. 실패하면 한 줄 안내 후 다시 누를 수 있다.
    package func confirmConsent() async {
        guard var state = consent, !state.isSubmitting else { return }
        state.isSubmitting = true
        state.failed = false
        consent = state
        let ok = await (consentConfirmCall?(state.termsVersion) ?? false)
        guard consent?.termsVersion == state.termsVersion else { return }  // 그 사이 로그아웃 · 다른 판
        if ok {
            consent = nil
        } else {
            consent?.isSubmitting = false
            consent?.failed = true
        }
    }

    package func chooseUnder14() { consent?.stage = .under14 }
    package func backFromUnder14() { consent?.stage = .ask }
}
