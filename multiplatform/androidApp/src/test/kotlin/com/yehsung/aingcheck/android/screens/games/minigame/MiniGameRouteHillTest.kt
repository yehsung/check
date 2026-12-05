// 원본: 없음 — 언덕 드라이브 폰 노출의 **부르는 자리**(androidApp 경로): 라우트 글자 → 화면 → 페달 줄 → 구동기 → 엔진. 설계서 SPEC-v0.1 §2.8 · §5.3
//
// 페달이 굳지 않는 출구를 **실제 손가락 입력**으로 잰다: 뗌 · 시스템 취소 · Activity ON_PAUSE(얼림) · [그만두기](결과 진입) · 페달 줄이 사라짐.
// 각 출구 앞에서 '밟는 중'이 정말 엔진에 닿았는지 먼저 본다(늘 거짓인 단언이 아니게).
package com.yehsung.aingcheck.android.screens.games.minigame

import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.yehsung.aingcheck.android.screens.games.hub.GamesAndroidRig
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind
import com.yehsung.aingcheck.core.rules.minigame.hill.HillGame
import com.yehsung.aingcheck.core.stores.games.GamesMiniGameText
import com.yehsung.aingcheck.core.stores.games.GamesPlayController
import com.yehsung.aingcheck.core.stores.minigame.MiniGamePauseState
import com.yehsung.aingcheck.ui.games.minigame.MiniGameScreenTags
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedalTags
import com.yehsung.aingcheck.ui.games.minigame.hill.HillPedals
import com.yehsung.aingcheck.ui.theme.AingTheme
import kotlinx.coroutines.awaitCancellation
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w360dp-h740dp-xhdpi")
class MiniGameRouteHillTest {
    @get:Rule
    val compose = createComposeRule()

    private class Scene : LifecycleOwner {
        val registry: LifecycleRegistry = LifecycleRegistry.createUnsafe(this)
        override val lifecycle: Lifecycle get() = registry
        init {
            registry.handleLifecycleEvent(Lifecycle.Event.ON_CREATE)
            registry.handleLifecycleEvent(Lifecycle.Event.ON_START)
            registry.handleLifecycleEvent(Lifecycle.Event.ON_RESUME)
        }
    }

    private val pressed = SemanticsMatcher("stateDescription == 밟는 중") { node ->
        SemanticsProperties.StateDescription in node.config && node.config[SemanticsProperties.StateDescription] == GamesMiniGameText.hillPedalPressedValue
    }
    private val notPressed = SemanticsMatcher("stateDescription 없음") { node -> SemanticsProperties.StateDescription !in node.config }

    private fun open(rig: GamesAndroidRig, scene: Scene): GamesPlayController {
        rig.signIn()
        rig.store.miniGames.pauseSleep = { awaitCancellation() }
        compose.setContent {
            CompositionLocalProvider(LocalLifecycleOwner provides scene) {
                AingTheme(dark = false) { MiniGameRoute(rig.store, "hill", null, onBack = {}) }
            }
        }
        compose.mainClock.autoAdvance = false // 판이 돌면 프레임 루프가 안 멈춰 idle 이 오지 않는다
        compose.waitForIdle()
        assertTrue("선발급 토큰", rig.pumpUntil { rig.store.miniGames.roundToken != null })
        return requireNotNull(rig.store.miniGames.controller)
    }

    private fun frame(rig: GamesAndroidRig) {
        rig.settle(20)
        compose.mainClock.advanceTimeByFrame()
    }

    /** 라우트가 언덕을 열고 페달 줄을 붙인다 · 가속을 누르면 출발 · 떼면 놓는다 · 브레이크는 시스템 취소(가짜 뗌)에도 놓는다. */
    @Test
    fun theRouteOpensHillAndThePedalsDriveAndRelease() {
        GamesAndroidRig().use { rig ->
            val c = open(rig, Scene())
            assertEquals(MiniGameKind.hill, c.kind)
            compose.onNodeWithTag(MiniGameScreenTags.CANVAS).assertExists()
            compose.onNodeWithTag(HillPedalTags.GAS).assertExists().assert(notPressed)
            compose.onNodeWithTag(HillPedalTags.BRAKE).assertExists()
            assertEquals(HillGame.Phase.Ready, c.hill.phase)

            compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
            frame(rig)
            assertEquals("가속 누름이 판을 켜지 않았다", HillGame.Phase.Running, c.hill.phase)
            assertTrue("가속이 엔진에 안 닿았다", c.hill.gasHeld)
            compose.onNodeWithTag(HillPedalTags.GAS).assert(pressed)
            compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { up() }
            frame(rig)
            assertFalse("뗐는데 가속이 밟힌 채다", c.hill.gasHeld)
            compose.onNodeWithTag(HillPedalTags.GAS).assert(notPressed)

            compose.onNodeWithTag(HillPedalTags.BRAKE).performTouchInput { down(center) }
            frame(rig)
            assertTrue("브레이크가 엔진에 안 닿았다", c.hill.brakeHeld)
            compose.onNodeWithTag(HillPedalTags.BRAKE).performTouchInput { cancel() }
            frame(rig)
            assertFalse("시스템 취소 뒤에 브레이크가 밟힌 채다", c.hill.brakeHeld)
        }
    }

    /** 누른 채 앱이 내려가면(ON_PAUSE) 얼리며 놓는다 · 손가락이 남아 있어도 [이어하기] 뒤에 저절로 다시 밟히지 않는다. */
    @Test
    fun onPauseReleasesAHeldPedal() {
        GamesAndroidRig().use { rig ->
            val scene = Scene()
            val c = open(rig, scene)
            compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
            frame(rig)
            assertTrue("전제: 밟는 중", c.hill.gasHeld)
            scene.registry.handleLifecycleEvent(Lifecycle.Event.ON_PAUSE)
            assertEquals(MiniGamePauseState.Paused, c.pauseState)
            assertFalse("앱이 내려갔는데 가속이 밟힌 채다", c.hill.gasHeld)
            frame(rig)
            compose.onNodeWithTag(HillPedalTags.GAS).assert(notPressed)
            scene.registry.handleLifecycleEvent(Lifecycle.Event.ON_RESUME)
            frame(rig)
            compose.onNodeWithTag(MiniGameScreenTags.RESUME).performSemanticsAction(SemanticsActions.OnClick)
            val hub = rig.store.miniGames
            while (hub.advanceResumeCountdown()) Unit
            frame(rig)
            assertEquals(MiniGamePauseState.None, c.pauseState)
            compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { moveBy(androidx.compose.ui.geometry.Offset(2f, 0f)) }
            frame(rig)
            assertFalse("남은 손가락이 풀린 뒤 저절로 다시 밟았다", c.hill.gasHeld)
            compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { up() }
            compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
            frame(rig)
            assertTrue("기준선: 새로 누르면 밟힌다", c.hill.gasHeld)
        }
    }

    /** 누른 채 [그만두기](결과 진입) — 결과에서 페달은 죽어 있고(새 판을 안 연다) 엔진의 둘도 놓였다. */
    @Test
    fun quittingWhileHeldReleasesAndTheResultIgnoresPedals() {
        GamesAndroidRig().use { rig ->
            val scene = Scene()
            val c = open(rig, scene)
            compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
            frame(rig)
            assertTrue("전제: 밟는 중", c.hill.gasHeld)
            rig.store.miniGames.togglePause()
            frame(rig)
            compose.onNodeWithTag(MiniGameScreenTags.QUIT).performSemanticsAction(SemanticsActions.OnClick)
            frame(rig)
            assertEquals("[그만두기] 는 그 거리로 확정", HillGame.Phase.Result, c.hill.phase)
            assertFalse(c.hill.gasHeld || c.hill.brakeHeld)
            compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { up() }
            compose.onNodeWithTag(HillPedalTags.BRAKE).performTouchInput { down(center) }
            frame(rig)
            assertEquals("결과에서 페달이 새 판을 열었다", HillGame.Phase.Result, c.hill.phase)
            assertFalse(c.hill.brakeHeld)
            compose.onNodeWithTag(HillPedalTags.BRAKE).assert(notPressed)
        }
    }

    /** 누른 채 페달 줄이 화면에서 사라지면(다른 화면 · 회전 재구성) 놓는다. 기준선: 사라지지 않으면 그대로 밟혀 있다. */
    @Test
    fun leavingTheCompositionReleases() {
        val c = GamesPlayController(MiniGameKind.hill, 20_261_206u)
        var shown by mutableStateOf(true)
        compose.setContent {
            AingTheme(dark = false) { Box { if (shown) HillPedals(c, 360.dp, frozen = false) } }
        }
        compose.waitForIdle()
        compose.onNodeWithTag(HillPedalTags.GAS).performTouchInput { down(center) }
        compose.waitForIdle()
        assertTrue("전제: 밟는 중", c.hill.gasHeld)
        compose.mainClock.advanceTimeBy(500)
        compose.waitForIdle()
        assertTrue("기준선: 줄이 남아 있으면 계속 밟힌다", c.hill.gasHeld)
        shown = false
        compose.waitForIdle()
        assertFalse("페달 줄이 사라졌는데 가속이 밟힌 채다", c.hill.gasHeld)
    }
}
