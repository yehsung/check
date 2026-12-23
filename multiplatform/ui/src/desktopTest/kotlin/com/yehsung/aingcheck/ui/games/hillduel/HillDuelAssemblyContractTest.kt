// 원본: 없음 — 작업 지시 'Windows desktopVisibleKinds 에서 언덕 1:1 빼기'(Windows v1 기능 동결 · 메모 windows-v1-feature-freeze) · 안드로이드 조립 몫.
//
// 조립 계약(주석을 걷고 본다 — 메모 source-contract-tests-need-comment-stripping). 화면 결과 시험(HillDuelScreenDesktopTest)이 "스토어가 없으면 카드도
// 없다"를 재고, 여기서는 **어느 조립에 스토어가 꽂히는가**를 잰다: 폰 조립 · 안드로이드 길(목적지 → 화면)에는 있고, Windows 조립(desktopApp ·
// feature/desktop)에는 없다. 기준선: 같은 판정기가 폰 조립에서는 배선을 찾는다(찾지 못하는 판정기면 Windows 쪽 0 이 늘 초록).
package com.yehsung.aingcheck.ui.games.hillduel

import com.yehsung.aingcheck.ui.theme.SwiftStyleComments
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class HillDuelAssemblyContractTest {
    private val mp = File(requireNotNull(System.getProperty("aingcheck.mpRoot")) { "aingcheck.mpRoot 가 없다 — Gradle 시험 작업으로 돌린다" })

    private fun code(file: File): String = SwiftStyleComments.strip(file.readText()).filter { !it.isWhitespace() }
    private fun code(rel: String): String = code(File(mp, rel))

    /** 폴더 아래 Kotlin 원문 중 [needle] 이 (주석 밖에서) 나오는 파일. */
    private fun filesMentioning(dir: String, needle: String): List<String> =
        File(mp, dir).walkTopDown().onEnter { it.name != "build" }.filter { it.isFile && it.extension == "kt" }
            .filter { code(it).contains(needle) }.map { it.relativeTo(mp).invariantSeparatorsPath }.toList()

    @Test
    fun windowsAssemblyHasNoHillDuelWhilePhoneAssemblyDoes() {
        // 폰: 스토어 · 초인종 · 게임 탭 문맥 · 로그아웃 비우기.
        val phone = code("feature/phone/src/commonMain/kotlin/com/yehsung/aingcheck/feature/phone/app/PhoneAppModel.kt")
        assertTrue(phone.contains("hillDuel=if(env.appConfig.hillDuelEnabled)"), "기준선: 폰 조립이 언덕 1:1 스토어를 만든다")
        assertTrue(phone.contains("realtime.hillDuel=object:RealtimeSignalReceiver"))
        assertTrue(phone.contains("hillDuel?.reset()"), "로그아웃 사슬")
        assertTrue(filesMentioning("feature/phone/src/commonMain", "hillDuel").size >= 3, "기준선: 판정기가 폰 쪽 배선 파일을 찾는다")
        // Windows: desktopApp 어디에도 언덕 1:1 스토어 · 화면이 없다(GamesContext.hillDuel 기본 null → 카드 · 배지 · 방 칸 없음).
        assertEquals(emptyList(), filesMentioning("desktopApp/src/main", "hillDuel") + filesMentioning("desktopApp/src/main", "HillDuel"),
            "Windows v1 동결인데 언덕 1:1 이 desktopApp 에 꽂혔다")
        // 실시간 'hill_duel' 신호는 Windows 에서 빈 가지(받을 스토어가 없다).
        val runner = code("feature/desktop/src/desktopMain/kotlin/com/yehsung/aingcheck/feature/desktop/realtime/DesktopRealtimeRunner.kt")
        assertTrue(runner.contains("RealtimeEffect.HillDuelSignal->Unit"), "Windows 실시간이 언덕 1:1 신호를 어딘가로 보낸다")
        assertEquals(listOf("feature/desktop/src/desktopMain/kotlin/com/yehsung/aingcheck/feature/desktop/realtime/DesktopRealtimeRunner.kt"),
            filesMentioning("feature/desktop/src", "HillDuel"))
        // 코어 기본값이 null 이어야 Windows 조립이 아무것도 안 해도 빠진다.
        val context = code("core/stores/src/commonMain/kotlin/com/yehsung/aingcheck/core/stores/games/GamesContext.kt")
        assertTrue(context.contains("valhillDuel:com.yehsung.aingcheck.core.stores.hillduel.HillDuelStore?get()=null") ||
            context.contains("valhillDuel:HillDuelStore?get()=null"), "GamesContext.hillDuel 기본이 null 이 아니다")
    }

    /** 안드로이드 길: 게임 탭 목적지 → 화면(실제 화면 · 자리표시 둘 다) · 허브 길. 빠지면 카드를 눌러도 아무 데도 안 간다. */
    @Test
    fun androidRoutesTheDestinationToTheScreen() {
        val screens = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/nav/AppScreens.kt")
        assertTrue(screens.contains("GamesDestination.HillDuel->Dest.HillDuel"))
        val graph = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/nav/NavGraph.kt")
        // 〔판 15 · 게임 스위치〕 화면은 새 판 문(GamesNewRoundsGate — 쉬는 중이면 [다시] · 새 판을 막는다) 안에서 연다.
        assertTrue(
            graph.contains("shellScreen<Dest.HillDuel>{com.yehsung.aingcheck.ui.games.GamesNewRoundsGate(p.games.isSwitchedOff(com.yehsung.aingcheck.core.wire.gameswitch.GameSwitchKeys.hillDuel)){com.yehsung.aingcheck.android.screens.games.hillduel.HillDuelRoute("),
            "실제 그래프가 언덕 1:1 화면을 안 연다",
        )
        val hub = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/games/hub/GamesHubRoute.kt")
        assertTrue(hub.contains("GamesDestination.HillDuel->Dest.HillDuel"))
        // 생명주기: ON_PAUSE 에 페달 놓기 + 곧바로 보고 · ON_STOP 에 보고 · 돌아오면 상태 다시.
        val route = code("androidApp/src/main/kotlin/com/yehsung/aingcheck/android/screens/games/hillduel/HillDuelRoute.kt")
        assertTrue(route.contains("Lifecycle.Event.ON_PAUSE->hill.sceneWillResignActive()"), "ON_PAUSE 배선")
        assertTrue(route.contains("hill.appDidEnterBackground()"), "ON_STOP 배선")
        assertTrue(route.contains("hill.appDidBecomeActive(screenVisible="), "돌아옴 배선")
    }
}
