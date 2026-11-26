import CheckCore
import Foundation

// 기존 사용자 나이 · 약관 한 번 확인(그룹 개편 SF-09 · 명세 14-4 · 계약 §13-7 '약관 판 글자').
// 세 기기 같은 규칙(총괄 전달 11-26 — 안드로이드 · CheckCore 와 맞춤):
//   ① **그룹 모드에서만** 띄운다(app_bootstrap mode='group'). legacy · 함수 없음 · 모름은 띄우지 않는다.
//   ② 띄울 까닭: `me.age_confirmed == false` 이거나 `me.terms_version` 이 `release.terms_version`(지금 시행 판)과 다르다.
//   ③ **대결 중이면 판이 끝난 뒤로 미룬다**(수 시계 · 침묵 판정이 걸린 판을 덮지 않는다 — 확성기 배너 · 생일 선물과 같은 대접).
//   ④ 한번 화면에 서면 [확인] 전에는 닫히지 않는다(닫을 수 없는 전체 화면).
// 값은 11-28 CheckCore 공용 층(app_bootstrap)을 합칠 때 `applyConsent` 로 들어온다. 그 전에는 데모만 채운다.
//
// 문구 · 판정 · 상태 세 타입(`GroupConsentText` · `GroupConsentRules` · `GroupConsentState`)은 CheckCore
// `Sources/CheckCore/Group/GroupConsent.swift` 가 정본이다(글자 그대로 옮김 — 맥 통합 인계 HANDOFF-mac-int-1126 4물결).
// 여기 사본은 지웠다(CheckCore 와 CheckMobileKit 를 같이 import 하는 시험에서 이름이 모호해진다). 상태를 쥐는 확장만 남긴다.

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
