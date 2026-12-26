// 원본: Sources/CheckMobileKit/App/MobileAppModel.swift(soccerPractice · 탱크) — 조립(AppScreens)에서 떼어 낸 두 게임 몫.
//
// 숨겨 둔 두 게임(박치기 축구 · 혼자 하는 탱크)의 앱 쪽 한 벌. 내는 앱에는 싣지 않는다 — AppScreens 가 `if (shipsBumpSoccer())` · `if (shipsSoloTank())`
// 안에서만 만든다(core:foundation ShippedGames). 1:1 탱크가 쓰는 것(그림 저장소 `AppScreens.tankArt`)은 여기 두지 않는다.
package com.yehsung.aingcheck.android.nav

import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.stores.bumpsoccer.BumpSoccerPracticeModel
import com.yehsung.aingcheck.core.stores.minigame.GamesMiniGameHub
import com.yehsung.aingcheck.core.stores.tank.TankBoardModel
import com.yehsung.aingcheck.core.stores.tank.TankPlayModel
import com.yehsung.aingcheck.core.stores.tank.TankRoundRecorder
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.feature.phone.app.PhoneAppModel
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerArt
import com.yehsung.aingcheck.ui.games.bumpsoccer.BumpSoccerArtSource

/** 아잉 박치기 축구 — 그림 저장소와 연습 판. */
class BumpSoccerParts(prefs: KeyValueStore, phone: PhoneAppModel, artSource: BumpSoccerArtSource?) {
    /** 그림 저장소(받기는 실행에 한 번 · 없는 그림은 벡터). */
    val art: BumpSoccerArt = BumpSoccerArt(artSource)

    /** 연습(혼자 — 서버 없음). 화면을 떠났다 와도 정지한 판이 남는다. 연습(컴퓨터 상대)은 그룹이 막지 않는다(GGL v2). */
    val practice: BumpSoccerPracticeModel = BumpSoccerPracticeModel(prefs)

    init {
        // 1:1 판이 이 기기에서 시작되면 연습을 접는다(아이폰 onMatchStarted 의 `soccerPractice.quit()` · RULES §2.12 — 12-08).
        phone.games.quitBumpSoccerPractice = { practice.quit() }
    }
}

/**
 * 아잉 탱크 혼자 판. 이어하기 자리 · 내 최고는 계정별 기기 값(`aing.minigame.tank.*.<uid>`)이고 로그아웃 사슬에서 지운다.
 * 혼자 판이라 그룹이 막지 않는다(GGL v2).
 */
class SoloTankParts(prefs: KeyValueStore, private val phone: PhoneAppModel) {
    val play: TankPlayModel = TankPlayModel(prefs, userID = { phone.session.userID })

    /**
     * 서버 점수 올리기(판 시작 토큰 → 판 끝 제출 → 순위 새로 고침). 미니게임 허브와 같은 문맥 · 같은 받기 · 같은 공개 여부(game 'tank').
     * 서버에 'tank' 가 없는 창에서는 토큰이 없어 조용히 지나간다.
     */
    val recorder: TankRoundRecorder = TankRoundRecorder.of(phone.games.miniGames)

    /**
     * 게임 고르기 탱크 칸의 오늘 순위(탱크 화면의 순위 칸과 같은 받기 · game 'tank'). 아이폰은 탱크가 미니게임 종류라 허브 요약이 함께 받는다 —
     * 여기서는 [refreshHubBoard] 가 같은 규칙(60초 스로틀 · 새 판이 서버에 올라갔으면 바로)으로 받는다.
     */
    val hubBoard: TankBoardModel = TankBoardModel.of(phone.games.miniGames.context)
    private var hubLoadedAt: SwiftDate? = null
    private var hubRevision: Long = -1L
    private var hubUser: String? = null

    /** 게임 고르기를 열 때(GamesHubTank.refresh). 계정이 바뀌었거나 · 새 판이 올라갔거나 · 60초가 지났으면 오늘 순위를 받는다. */
    suspend fun refreshHubBoard() {
        val now = phone.environment.clock.now()
        val user = phone.session.userID
        val last = hubLoadedAt
        val fresh = last != null && user == hubUser && recorder.recordedRevision == hubRevision &&
            now.timeIntervalSince(last) < GamesMiniGameHub.summaryThrottleSeconds
        if (fresh || hubBoard.board.loading) return
        hubLoadedAt = now
        hubUser = user
        hubRevision = recorder.recordedRevision
        hubBoard.loadToday(withWinner = false)
    }

    init {
        // 로그아웃 사슬 — 앞 계정의 이어하기 · 최고를 지우고 돌던 판을 접는다. 앞 계정의 토큰 · 인편도 버린다.
        phone.signOutListeners += {
            play.sessionDidSignOut()
            recorder.reset()
        }
        // 앞으로 올 때 · 로그인 — 지난 실행이 기기에 남긴 탱크 점수를 민다(탱크 화면을 안 열어도).
        phone.activeListeners += { recorder.flush() }
        play.onRoundStarted = { recorder.roundStarted() }
        play.onRoundFinished = { score -> recorder.roundFinished(score) }
    }
}
