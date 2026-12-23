// 원본: 없음 — G §2-3 W2-e ④ "미니게임 표시 깃발: 해당 골든이 초록인 빌드에서만 켠다(B§10-5, 서버 게이트 없음)".
package com.yehsung.aingcheck.core.stores.minigame

import com.yehsung.aingcheck.core.rules.groupgames.GamesTakedown
import com.yehsung.aingcheck.core.rules.minigame.MiniGameKind

/**
 * Android(·Windows) 에 **보이는** 미니게임 — 미니게임 표시 깃발(G §2-3 W2-e ④ · B§10-5).
 *
 * 왜 필요한가(B§10-5): 미니게임 점수에는 서버 상수 게이트가 없다 — Android 판이 내는 점수가 **iOS·맥과 같은 순위표**에 바로 올라간다.
 * 그래서 엔진 물리·시간 하한이 Swift 와 같다는 대조(W1-a 골든)가 **이 빌드에서 초록**인 게임만 화면에 세운다.
 *
 * 깃발 = 증거 골든 목록([evidenceGoldens]). 한 게임은 그 게임의 **모든** 증거 골든이
 *  ① `contract/golden/_manifest.json` 에 있고 ② 게이트가 돌리는 **켜진** Kotlin 시험(`@Test` 이고 함수·클래스에 `@Ignore`·`@Disabled` 가
 *  없다)이 그 이름을 `Golden.load` 로 대조할 때만 켜진다. ③ 증거 목록은 그 게임 골든 폴더 전부(1:1 대결 `duel*` 빼고)로 잠겨 있어 줄일 수 없다.
 * ①②③ 은 `MiniGameExposureGoldenTest`(core/stores desktopTest)가 잰다 — 그 시험과 증거 골든의 대조 시험(W1-a)이 같은 게이트에서
 * 돌므로 "깃발이 켜진 빌드 = 그 골든이 초록인 빌드" 다(빨간 골든이면 게이트가 빌드를 막는다). 골든이 하나라도 빠지면 그 게임은
 * 여기서 빠지고 허브·게임 탭이 그 게임을 열지 않는다.
 *
 * 폰 노출 규칙(`MiniGameKind.phoneCases`)이 먼저다: 증거가 있어도 폰 목록 밖이면 보이지 않는다. 깃발은 그 위에 **좁히기만** 한다.
 */
object MiniGameExposure {
    /**
     * 게임마다 대조가 초록이어야 하는 골든(W1-a 소유 — 이름은 `contract/golden/<영역>/<이름>.json`). 엔진 규칙표 · 대본 재생이 핵심이고,
     * 테트리스는 조각열(bags)·방해 줄 구멍·손으로 짠 판까지 본다.
     */
    val evidenceGoldens: Map<MiniGameKind, List<String>> = mapOf(
        MiniGameKind.timingBar to listOf("timing-bar/rules", "timing-bar/scripted"),
        MiniGameKind.flappy to listOf("flappy/rules", "flappy/scripted"),
        MiniGameKind.tetris to listOf("tetris/rules", "tetris/scripted", "tetris/bags", "tetris/garbage-holes", "tetris/fixtures"),
        MiniGameKind.crossy to listOf("crossy/rules", "crossy/lanes", "crossy/scripted"),
        // 언덕 드라이브(2026-12-06): 규칙표 · 지형 · 결정성 대본 · 한 판(커피 · 끝 · 카메라 · 사건). `hill/duel-game` 은 1:1 몫이라 뺀다(`duel*`).
        MiniGameKind.hill to listOf("hill/rules", "hill/terrain", "hill/scripted", "hill/game"),
    )

    /** 폰 노출 규칙 ∩ 증거가 있는 게임(입력 순서 = 화면 순서). 시험이 증거 표를 바꿔 넣어 좁혀지는지 잰다. */
    fun visibleKinds(evidence: Map<MiniGameKind, List<String>> = evidenceGoldens): List<MiniGameKind> =
        MiniGameKind.phoneCases.filter { !evidence[it].isNullOrEmpty() }

    /** 이 빌드에 보이는 게임. */
    val visible: List<MiniGameKind> = visibleKinds()

    fun isVisible(kind: MiniGameKind): Boolean = kind in visible

    /**
     * 〔12-12 새 게임 셋 내림 · 대표 #d_gyqkKyZxfxXW〕 **폰 조립**이 허브([GamesMiniGameHub.visibleKinds])에 건네는 목록 — [visible] 에서 내린 게임
     * ([GamesTakedown] — 지금은 언덕 드라이브)을 뺀다. 칸 · 오늘 순위 받기 · openScreen · `games/hill` 링크(GamesStore.routeStep) · MiniGameRoute 가
     * 모두 허브 목록 하나를 보므로 함께 빠진다. 증거 깃발([visible])과 엔진 · 골든 · 게임 시험은 그대로 돈다(다시 열 때 목록에서 빼면 그대로 돌아온다).
     */
    val phoneVisible: List<MiniGameKind> get() = visible.filterNot { GamesTakedown.hidesSolo(it.rawValue) }

    /**
     * 데스크톱(Windows)에 보이는 게임 — 폰에 길건너가 열린 뒤로 폰 노출과 같은 목록이다(W-9 #6 의 데스크톱 전용 넓힘은 이제 일이 없다).
     * 증거 규칙은 같다(증거 골든이 비면 빠진다). 순서는 `MiniGameKind.entries`. 조립([GamesMiniGameHub.visibleKinds])은 이 이름을 그대로 읽는다.
     *
     * **Windows v1 동결에서 빠지는 게임**([desktopFrozenOut]): 언덕 드라이브(2026-12-06)는 폰 페달 판만 만들었다 — Windows 키보드 판은 따로 정하기
     * 전까지 열지 않는다(설계서 §6.4 · 메모 windows-v1-feature-freeze). 안 빼면 동결된 Windows 창에 조작 없는 게임이 뜬다.
     */
    fun desktopVisibleKinds(evidence: Map<MiniGameKind, List<String>> = evidenceGoldens): List<MiniGameKind> =
        MiniGameKind.entries.filter { it in MiniGameKind.phoneCases && it !in desktopFrozenOut && !evidence[it].isNullOrEmpty() }

    /** Windows v1 동결 때문에 데스크톱에서 빼는 게임(폰에는 보인다). */
    val desktopFrozenOut: Set<MiniGameKind> = setOf(MiniGameKind.hill)

    /** 데스크톱 조립이 허브([GamesMiniGameHub.visibleKinds])에 건네는 목록. */
    val desktopVisible: List<MiniGameKind> = desktopVisibleKinds()
}
