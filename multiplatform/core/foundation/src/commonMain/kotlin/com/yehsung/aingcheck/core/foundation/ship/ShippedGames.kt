// 원본: 없음 — 숨겨 둔 두 게임(박치기 축구 · 혼자 하는 탱크)을 내는 앱에 안 싣는다. 코드는 저장소에 남고 개발판 · 시험에서는 그대로 돈다.
//
// 어떻게 빠지나: 내는 앱을 만들 때 R8 이 아래 두 함수의 답을 '거짓'으로 정한다(androidApp/proguard-rules.pro `-assumenosideeffects … return false`).
// 그러면 `if (shipsBumpSoccer()) …` 의 안쪽이 죽은 코드가 되어 거기서만 만들던 클래스 · 글이 함께 빠진다.
//
// 지킬 것:
//   · **만드는 자리에서 바로** `if (shipsBumpSoccer())` 로 묻는다. 값을 변수 · 기본 인자 · 설정 객체 · StateFlow 에 담아 건네면 R8 이 못 지운다.
//   · 이름 · 꾸러미를 바꾸면 proguard 규칙도 같이 바꾼다(HiddenGamesReleaseRuleTest 가 둘을 견준다).
//   · 영문 키(`bump_soccer` · `tank`)는 여기로 가리지 않는다 — 그룹이 막아 둔 값 · 실시간 이름 · 미션 거르개가 그 키를 알아야 한다.
//   · 1:1 탱크는 이번 두 게임이 아니다.
package com.yehsung.aingcheck.core.foundation.ship

private var soccerIn: Boolean = true
private var soloTankIn: Boolean = true

/** 이 앱에 아잉 박치기 축구(1:1 · 연습)가 실려 있나. 내는 앱에서는 거짓이다. */
fun shipsBumpSoccer(): Boolean = soccerIn

/** 이 앱에 혼자 하는 아잉 탱크가 실려 있나. 내는 앱에서는 거짓이다. */
fun shipsSoloTank(): Boolean = soloTankIn

/** 시험 전용 — 내는 앱의 모양(둘 다 없음)을 흉내 낸다. 앱 코드는 부르지 않는다. 되돌리는 것까지 [likeTheShippedApp] 이 한다. */
fun setShippedGamesForTest(soccer: Boolean, soloTank: Boolean) {
    soccerIn = soccer
    soloTankIn = soloTank
}

/** 시험 전용 — [block] 동안만 내는 앱의 모양으로 돈다. */
inline fun <T> likeTheShippedApp(block: () -> T): T {
    setShippedGamesForTest(soccer = false, soloTank = false)
    try {
        return block()
    } finally {
        setShippedGamesForTest(soccer = true, soloTank = true)
    }
}
