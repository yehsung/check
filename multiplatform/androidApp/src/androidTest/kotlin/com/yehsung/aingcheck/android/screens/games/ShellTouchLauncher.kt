// 원본 없음 — 〔12-22 · 대표 상시 규칙 #r_xUCeHcKLSfgO〕 조립 셸(AingShell — 진짜 라우트 · 탭 · 허브 · 화면)을 기기 스텁 서버(망 0)로 띄우고
// 로그인을 손가락 · 키 이벤트로 한다(시험 틀 없이 — 진짜 프레임 시계). 손가락 기기 시험(언덕 혼자 · 윷 연습)이 쓴다. 시험 APK 전용.
package com.yehsung.aingcheck.android.screens.games

import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.test.core.app.ActivityScenario
import com.yehsung.aingcheck.android.app.AssembledStubApp
import com.yehsung.aingcheck.android.screens.now.NowTags
import com.yehsung.aingcheck.android.shell.AingShell
import com.yehsung.aingcheck.android.shell.ShellPhases
import com.yehsung.aingcheck.ui.screens.session.SessionTags
import com.yehsung.aingcheck.ui.screens.session.kit.LocalScreenTicking
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.flow.receiveAsFlow

object ShellTouchLauncher {
    /** 시험 Activity 에 조립 셸을 그리고 앱을 켠다. [onActivity] 로 Activity 를 받는다(사진 · 자리 읽기). */
    fun launch(a: AssembledStubApp, dark: Boolean, onActivity: (ComponentActivity) -> Unit): ActivityScenario<ComponentActivity> {
        val s = ActivityScenario.launch(ComponentActivity::class.java)
        s.onActivity { act ->
            onActivity(act)
            // 막대 글자색은 앱에서 MainActivity 가 칠한다 — 이 시험 Activity 는 그 길을 안 지나 밝은 모드에서도 흰 글자로 남았다(12-25 실측: 진짜 앱은 네 가지 모두 맞음).
            androidx.core.view.WindowCompat.getInsetsController(act.window, act.window.decorView).run {
                isAppearanceLightStatusBars = !dark
                isAppearanceLightNavigationBars = !dark
            }
            act.setContent {
                AingTheme(dark = dark) {
                    CompositionLocalProvider(LocalScreenTicking provides false) {
                        val phase by a.phone.session.phaseFlow.collectAsState()
                        val flow = remember { a.requests.receiveAsFlow() }
                        AingShell(ShellPhases.of(phase), flow, onVisibleRoute = {}, onAccept = {}, app = a.screens)
                    }
                }
            }
            a.phone.start()
            // 앱의 앞/뒤를 운영 조립과 같게 잇는다 — AingApplication.startPhone 이 프로세스 수명(ON_START/ON_STOP)을
            // phone.sceneDidBecomeActive/sceneDidEnterBackground 에 붙인다. 이것이 없으면 games.isAppActive 가 false 로 남아
            // 윷 연습판 컴퓨터가 한 수도 안 둔다(12-22 기기 실측: '컴퓨터 차례가 20초 동안 안 둔다 — games.isAppActive=false').
            // 시험 Activity 하나뿐이라 그 수명이 곧 앱 앞/뒤다. 붙이는 순간 ON_START 까지 따라잡아 한 번 부른다.
            act.lifecycle.addObserver(
                LifecycleEventObserver { _, event ->
                    when (event) {
                        Lifecycle.Event.ON_START -> a.phone.sceneDidBecomeActive()
                        Lifecycle.Event.ON_STOP -> a.phone.sceneDidEnterBackground()
                        else -> Unit
                    }
                },
            )
        }
        return s
    }

    /** 로그인 화면 → 칸을 손가락으로 누르고 키 이벤트로 글자를 넣는다 → [로그인] 손가락 → 지금 탭. */
    fun signInByTouch(kit: SystemTouchKit) {
        kit.waitTag(SessionTags.LOGIN_SCREEN)
        Thread.sleep(800)
        kit.tapTag(SessionTags.EMAIL)
        Thread.sleep(500)
        kit.type("me@stub.invalid")
        // 아주 작은 화면(360×640)에서는 키보드가 비밀번호 칸을 덮는다 — 사람처럼 키보드를 내리고 누른다.
        kit.hideKeyboardIfShown()
        kit.tapTag(SessionTags.PASSWORD)
        Thread.sleep(500)
        kit.type("pw-123456")
        kit.hideKeyboardIfShown()
        Thread.sleep(300)
        kit.tapTag(SessionTags.SIGN_IN)
        kit.waitTag(NowTags.SCREEN, 30_000)
        kit.report("sign-in", "로그인 칸 손가락 + 키 이벤트 글자 → [로그인] 손가락 → 지금 탭")
    }
}
