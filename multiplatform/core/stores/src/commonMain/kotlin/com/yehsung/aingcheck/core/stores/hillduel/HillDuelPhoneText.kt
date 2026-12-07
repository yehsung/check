// 원본: Sources/CheckMobileKit/Games/GamesHillDuelText.swift @ cb7860b4(아이폰 1:1 언덕 드라이브 폰 글자) — Android
//
// 아잉 언덕 드라이브 1:1 — **폰에만 있는 줄**(아이폰 글 그대로 · 12-07 세 기기 대조 글 맞춤): 게임 탭 카드 부제 · 로비 안내 · 사람 목록 불러옴 ·
// 사람 줄 꼬리 '신청할 수 있어요' · 전적 없음 · 순위 승점 · 판 중 앱 나가기 경고 · 기권 확인.
// 게임 이름 · 판 문구 · 결과 문구 · 신청 줄은 코어 [HillDuelNoticeText] 한 곳(맥 · 아이폰과 같은 출처). 판돈 고르는 방식 · 대기방 숨김 ·
// '판돈 없이' 칩 · 지켜보기 페달 · 게임 탭 칩은 안드로이드 그대로다(12-07 결정 — 글 맞춤 범위 밖).
package com.yehsung.aingcheck.core.stores.hillduel

import com.yehsung.aingcheck.core.wire.games.HillDuelUserRow

object HillDuelPhoneText {
    /** 게임 탭 카드 부제(아이폰 `cardSubtitle`). */
    const val cardSubtitle = "같은 길 동시 출발 · 1,000 m 먼저 닿으면 이겨요"

    /** 로비 맨 위 한 줄(아이폰 `lobbyCaption` — 다른 1:1 폰 로비와 같은 말). */
    const val lobbyCaption = "근무 중이 아니어도 신청하고 받을 수 있어요"

    /** 사람 목록을 처음 불러오는 동안(아이폰 `loadingUsers`). */
    const val loadingUsers = "상대 목록을 불러오고 있어요"

    /** 사람 줄 꼬리 — 막힘 사유가 없으면(아이폰 `userStatus` 끝 갈래). */
    const val canChallenge = "신청할 수 있어요"

    /** 전적을 아직 모르면(아이폰 `record` — 승 수가 없을 때). */
    const val noRecord = "아직 기록이 없어요"

    /** 순위 머리 오른쪽(아이폰 `rankHelp`). */
    const val rankHelp = "승점 = 승 − 패"

    /** 순위를 처음 불러오는 동안(아이폰 `rankLoading`). */
    const val rankLoading = "순위를 불러오고 있어요"

    /** 판 중 화면 아래 한 줄 — 폰은 앱을 나가면 판 루프가 멎어 보고가 끊기고 15초 침묵으로 **진다**(아이폰 `leaveWarning` · 계약 §6). */
    const val leaveWarning = "판 중에 앱을 나가면 판이 멈춰서 15초 뒤에 져요. 대결이 끝날 때까지 앱을 켜 두세요."

    /** 기권 확인 단추 둘(아이폰 `confirmResign` · `keepPlaying`). */
    const val confirmResign = "기권하기"
    const val keepPlaying = "계속하기"

    /** 사람 줄 아래 한 줄(맥 로비 `tag(for:)` 와 같은 차례 — 옛 앱 · 대결 중 · 집중 · 근무 · 신청 가능). */
    fun userStatus(user: HillDuelUserRow): String = when {
        // 〔판 14 · CONTRACT-GGL §6-1〕 그 사람 그룹이 언덕을 막았다 — 다른 사유보다 앞선다(1:1 길건너 · 줄다리기와 같은 자리).
        user.gameBlocked == true -> com.yehsung.aingcheck.core.rules.groupgames.GameBlockText.lobbyUserBlocked
        user.capable != true -> HillDuelNoticeText.outdated
        user.inMatch == true -> HillDuelNoticeText.inMatch
        user.focusMode == true -> HillDuelNoticeText.focused
        user.isWorking == true -> HillDuelNoticeText.working
        else -> canChallenge
    }

    /** 내 전적 '3승 1패 0무 · 12등' — 승 수를 모르면 '아직 기록이 없어요'(아이폰 `record`). */
    fun record(wins: Long?, losses: Long?, draws: Long?, rank: Long?): String {
        if (wins == null) return noRecord
        return HillDuelNoticeText.record(wins, losses ?: 0, draws ?: 0) + (rank?.let { " · ${it}등" } ?: "")
    }

    /** 순위 줄 끝 '승점 +3' · '승점 0' · '승점 -2'(아이폰 `points`). */
    fun points(value: Long): String = "승점 ${if (value >= 0) "+" else ""}$value"

    /** 기권 확인 제목 — 판돈이 있으면 잃는 루비까지, 없거나 모르면 '기권하면 이 판은 져요'(아이폰 `resignWarning`). */
    fun resignWarning(stake: Long?): String =
        if (stake == null || stake <= 0) "기권하면 이 판은 져요" else "기권하면 이 판은 지고 판돈 ${stake}루비를 잃어요"
}
