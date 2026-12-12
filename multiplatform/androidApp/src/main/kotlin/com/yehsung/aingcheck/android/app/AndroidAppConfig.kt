// 원본: 없음 — G §8-17 #1(판돈 대결 Android 빌드 깃발). W2-a 앱 구성 계약 AppConfig 의 Android 조립.
package com.yehsung.aingcheck.android.app

import com.yehsung.aingcheck.android.BuildConfig
import com.yehsung.aingcheck.core.rules.groupgames.GameBlockKeys
import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown
import com.yehsung.aingcheck.core.session.app.AppConfig

/**
 * BuildConfig → 앱 구성 계약. 판돈 대결 깃발을 읽는 곳은 이 함수 하나다(스토어·화면이 BuildConfig 를 직접 읽지 않는다 —
 * 시험이 AppConfig 를 주입해 켜짐·꺼짐을 둘 다 재야 하므로).
 */
object AndroidAppConfig {
    /**
     * 〔12-11 내림〕 윷놀이 · 줄다리기 떼어 내기 깃발은 내린 게임 목록([GamesTakedown]) 하나를 따른다 — 목록에 있으면 스토어를 만들지 않아
     * 게임 고르기 칸 · 1:1 신청 · 받은 신청 · 방 · 실시간 가지 · 미션 꼬리가 모두 없던 때 그대로다. 다시 열 때는 목록에서 빼면 된다.
     */
    fun fromBuildConfig(): AppConfig = AppConfig(
        duelsEnabled = BuildConfig.DUELS_ENABLED,
        yutEnabled = !GamesTakedown.hides(GameBlockKeys.yut),
        tugEnabled = !GamesTakedown.hides(GameBlockKeys.tug),
        // 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 1:1 언덕 · 박치기 축구 1:1 도 같은 목록을 따른다 — 스토어가 없으면 'hill_duel' · 'bump_soccer'
        // 실시간 가지 · 판 소켓 · 받은 신청 · 방 · 진행 중 띠 · 탭 배지 · 문(min_build) 조회가 모두 없던 때 그대로다(HillDuelRoute 는 곧바로 물러난다).
        hillDuelEnabled = !GamesTakedown.hides(GameBlockKeys.hill),
        bumpSoccerDuelEnabled = !GamesTakedown.hides(GameBlockKeys.bumpSoccer),
    )
}
