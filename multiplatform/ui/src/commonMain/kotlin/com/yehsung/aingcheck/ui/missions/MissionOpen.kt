// 〔판 16 · 12-18 기능 조사 17번 · 대표 #d_wqMeLLwyqyGx "지금 하기"〕 미션 줄 → 그 게임 · 할 일로 바로 가기.
// 가는 곳 고르기는 스토어(MissionDestinations — 맥 0.4.8 MissionDestination 표), 실제로 여는 것은 조립(안드로이드 NavGraph)이 [LocalMissionOpener] 로 넣는다.
// 넣지 않은 조립(Windows 창 · 시험)은 줄을 누를 수 없는 그대로다.
package com.yehsung.aingcheck.ui.missions

import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MissionDestination
import com.yehsung.aingcheck.core.stores.me.MissionDestinations

/**
 * 미션 줄을 여는 손잡이 — [isOpen] = 그 스위치 키의 게임을 지금 열 수 있는가(꺼짐 · 입구 없음이면 거짓), [open] = 목적지를 연다.
 * [openSantaBoss] 〔12-21〕 = 산타 보스전 판 화면을 연다(안드로이드 조립만 — 없으면 산타 줄의 [도전]이 아무것도 안 한다).
 */
class MissionOpener(
    val isOpen: (switchKey: String) -> Boolean,
    val open: (MissionDestination) -> Unit,
    val openSantaBoss: (() -> Unit)? = null,
)

val LocalMissionOpener = compositionLocalOf<MissionOpener?> { null }

object MissionOpenText {
    /** 톡백 '두 번 탭하여 하러 가기'(보이는 글자는 없다 — 새 표시 없음). */
    const val clickLabel = "하러 가기"
}

/** [resolve] 가 가는 곳을 주면 그곳을 여는 동작, 아니면 null(누를 수 없는 줄). */
@Composable
internal fun missionOpenAction(resolve: ((isOpen: (String) -> Boolean) -> MissionDestination?)?, store: MeStore): (() -> Unit)? {
    val opener = LocalMissionOpener.current ?: return null
    resolve ?: return null
    // 이 빌드에 입구가 없는 1:1(나 탭 연결의 '할 수 있다' 깃발이 꺼진 게임)은 조립이 열 수 있다고 해도 열지 않는다.
    val destination = resolve { key -> opener.isOpen(key) && MissionDestinations.hasDoor(key, store.context.meLinks) } ?: return null
    return { opener.open(destination) }
}
