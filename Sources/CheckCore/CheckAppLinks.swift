import Foundation

/// 아이폰 앱(아잉체크)으로 가는 주소·문구 — **여기 한 곳에만** 있다. 공지 카드의 QR 과 설정의 QR 이 둘 다 이걸 쓴다.
/// 두 곳에 적히면 한쪽만 고쳐진다. 소스 계약 테스트(V0340AppNoticeTests)가 `Sources/` 전체에서 이 주소와 앱 ID 가
/// 이 파일에만 있음을 잰다 — 화면 코드에 글자로 다시 적지 마라.
package enum CheckAppLinks {
    /// 앱스토어 앱 ID. 2026-09-28 `itunes.apple.com/lookup?id=6812768622&country=kr` 실측:
    /// trackName "아잉체크"(붙여쓰기) · version 1.0.2 · minimumOsVersion 18.0.
    package static let iosAppStoreID = "6812768622"

    /// 아이폰 앱 앱스토어 주소. **지역 코드(`/kr/` 등)를 넣지 않는다** — 이 모양이 HTTP 200 이고 애플이 **보는 사람의
    /// 지역으로 알아서 보낸다**(175개 지역 판매 중). `/kr/` 을 박으면 해외에서 여는 사람이 엉뚱한 스토어로 간다.
    /// 슬러그(`아잉체크`)도 애플이 붙이니 우리가 쓸 필요 없고, itunes lookup 의 `trackViewUrl` 에 붙는 `?uo=4` 는
    /// 제휴 추적 파라미터라 뺀다. 테스트가 "지역 코드 없음 · 쿼리 없음 · 경로 = /app/id<ID>" 를 단언한다 —
    /// "한국 앱이니 /kr/ 을 넣자"로 되돌리기 쉬운 자리다.
    package static let iosAppStore = URL(string: "https://apps.apple.com/app/id\(iosAppStoreID)")!

    /// 스토어의 최소 iOS 버전 문구. 출처: 2026-09-28 `itunes.apple.com/lookup` 실측 `minimumOsVersion = 18.0`.
    /// 구형 아이폰이 QR 을 찍으면 "이 기기와 호환되지 않음"을 만나므로 화면이 이 문구를 주소 옆에 둔다.
    /// **스토어에서 최소 버전을 올리면 여기도 고쳐라** — 실제 값과 갈리면 이 문구는 거짓말이 된다.
    package static let iosMinimumVersionText = "iOS 18 이상"

    /// 안드로이드 앱 패키지 이름(0.4.9 · 12-18 기능 조사 21 — 대표 #d_bjulQAWRXGu3 "지금 하기"). 안드로이드 앱 `AppLinks.kt` · 홈페이지 Play 배지와 같은 값.
    package static let androidPackageName = "com.yehsung.aingcheck"
    /// 안드로이드 앱 Play 스토어 주소 — 맥 설정 '폰 앱 · 약관' 칸의 둘째 QR. 컴퓨터에서는 두 스토어를 함께 보인다(#d_88MQEAwesX78).
    package static let androidPlayStore = URL(string: "https://play.google.com/store/apps/details?id=\(androidPackageName)")!

    /// 개인정보 처리방침(v0.3.51 — 맥). 심사 지침 5.1.1(i) 은 스토어 메타데이터와 **앱 안** 둘 다에 링크를 요구한다.
    /// 저장소 `docs/privacy.md` 를 GitHub Pages 로 켠 주소이고, 폰의 나 → 설정·가입 화면(`MeText.privacyPolicyURL` ·
    /// `MobileSignUpText.privacyURL`)과 **같은 주소**다.
    package static let privacyPolicy = URL(string: "https://yehsung.github.io/check/privacy")!
    /// 이용약관(v0.3.51 — 맥). 가입 화면의 동의 한 줄과 설정 머리 줄이 쓴다. 폰의 가입 화면(`MobileSignUpText.termsURL`)과 나 → 설정(`MeText.termsOfServiceURL`)도 이 값이다.
    package static let termsOfService = URL(string: "https://yehsung.github.io/check/terms")!
}
