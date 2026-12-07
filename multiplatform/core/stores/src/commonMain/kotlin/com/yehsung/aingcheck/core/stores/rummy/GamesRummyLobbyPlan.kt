// 원본: Sources/check/RummyPanelLobby.swift:128 (RummyLobbyView.joinables) · :220 (RummyPeopleColumn) · :348 (RummyPersonRow) · :401 (RummyRankList) · :516 (RummyTableCard) · :776 (RummyJoinRow) @ 1a5eeca6 · 폰 배치는 ios-1017 설계서 §5
//
// 아잉 큐브 **로비·방·순위 판단** — 화면은 받아 그리기만 한다(GamesTetrisLobby.kt 와 같은 자리). 맥 뷰 안의 계산을 값으로 빼서 시험이 표로 잰다.
// 버튼을 끄는 판단은 "서버가 어차피 거절할 것"만 본다(구버전 · 게임 중 · 집중 · 가득 참 · 루비 부족). 나머지 거절은 서버 문구(`notice`)가 말한다.
package com.yehsung.aingcheck.core.stores.rummy

import com.yehsung.aingcheck.core.rules.groupgames.GameBlockText
import com.yehsung.aingcheck.core.rules.rummy.RummyCanvasRect
import com.yehsung.aingcheck.core.rules.rummy.RummyCloseDecision
import com.yehsung.aingcheck.core.stores.games.GamesBusyGame
import com.yehsung.aingcheck.core.wire.SwiftUUID
import com.yehsung.aingcheck.core.wire.games.RummyLobby
import com.yehsung.aingcheck.core.wire.games.RummyLobbyUser
import com.yehsung.aingcheck.core.wire.games.RummyRanking
import com.yehsung.aingcheck.core.wire.games.RummyRankingMe
import com.yehsung.aingcheck.core.wire.games.RummyRoom
import com.yehsung.aingcheck.core.wire.games.RummyRoomSeat
import com.yehsung.aingcheck.core.wire.games.RummySeatState
import kotlin.math.ceil

/** 로비 탭(맥 `RummyLobbyTab`). */
enum class GamesRummyLobbyTab {
    people, ranking;

    val title: String
        get() = when (this) {
            people -> RummyPhoneText.usersTab
            ranking -> RummyPhoneText.rankTab
        }
}

/** 받은 초대 또는 공개 방 한 장(맥 `RummyJoinable`). */
data class RummyJoinable(val room: RummyRoom, val isInvite: Boolean) {
    val id: SwiftUUID get() = room.id
}

/** 사람 줄의 상태 칩. 서열은 [GamesRummyLobbyPlan.status] 한 곳. */
enum class GamesRummyPersonStatus {
    /** 〔판 14 · CONTRACT-GGL §6-1〕 이 사람은 큐브를 못 한다(그 사람 그룹이 막음 — 이름 · 까닭 없음). */
    gameBlocked,
    outdated, inMatch, focus, working, resting;

    val text: String
        get() = when (this) {
            gameBlocked -> GameBlockText.lobbyUserBlocked
            outdated -> RummyLobbyPhoneText.statusOutdated
            inMatch -> RummyLobbyPhoneText.statusInMatch
            focus -> RummyLobbyPhoneText.statusFocus
            working -> RummyLobbyPhoneText.statusWorking
            resting -> RummyLobbyPhoneText.statusResting
        }
}

/** 사람 줄 오른쪽(맥 `RummyPersonRow.Action`). */
sealed interface GamesRummyPersonAction {
    data object Hidden : GamesRummyPersonAction

    data class Invite(val enabled: Boolean) : GamesRummyPersonAction

    data class Tag(val text: String) : GamesRummyPersonAction
}

/** 로비 문구 표에 없는 글자(맥 `RummyPersonRow.status`·`RummyRankList`, 폰 관례). */
object RummyLobbyPhoneText {
    const val startBlockedShort: String = "루비가 모자라 시작할 수 없어요"
    const val statusOutdated: String = "업데이트 필요"
    const val statusInMatch: String = "게임 중"
    const val statusFocus: String = "집중"
    const val statusWorking: String = "근무 중"
    const val statusResting: String = "쉬는 중"
    const val joinHeader: String = "받은 초대 · 공개 탁자"
    const val roomFullShort: String = "가득 찼어요"
    const val inviteSheetTitle: String = "새 탁자"
    const val myRubyTitle: String = "내 루비"
    const val unknownNumber: String = "—"
    const val rankingLoading: String = "순위를 불러오는 중…"
    const val rankingFailed: String = "순위를 불러오지 못했어요"
    const val usersLoadFailed: String = "사람 목록을 불러오지 못했어요"

    fun people(count: Int): String = "${count}명"

    fun places(count: Int): String = "${count}곳"

    fun peopleTabWithInvites(count: Int): String = "${GamesRummyLobbyTab.people.title} · 초대 $count"

    fun inviteSheetPrompt(name: String): String = "${name}님을 부를 탁자를 열어요"

    fun openAndCall(stake: Long): String = if (stake <= 0) "${com.yehsung.aingcheck.core.stores.games.DuelGroupText.stakeFree} 탁자 열고 부르기" else "판돈 $stake 탁자 열고 부르기"

    /** 고른 판돈이 잔액을 넘었다 — 왜 막혔는지 + 무엇을 하면 풀리는지. */
    fun stakeShort(stake: Long, balance: Long): String = "판돈 ${stake}에 루비가 모자라요(내 루비 $balance). 판돈을 낮춰 보세요."

    fun myRank(me: RummyRankingMe): String = "내 순위 ${RummyPhoneText.ladderRank(me.rank)} · ${RummyPhoneText.record(me.games, me.wins)}"

    fun rankRowAccessibility(rank: Long?, name: String, games: Long?, wins: Long?, isMe: Boolean): String =
        (if (isMe) "나, " else "") + "${RummyPhoneText.ladderRank(rank)}, $name, ${RummyPhoneText.record(games, wins)}"
}

/**
 * 입구 판단의 재료. 화면이 지금 값을 모아 넘긴다.
 * @param block 다른 게임 판이 흐른다(`GamesStore.rummyEntryBlock`). 방 화면은 이미 앉아 있어 null 이다.
 * @param balance 루비 잔액. null = 모른다(막지 않는다 — 맥 0.3.29 규칙).
 */
data class GamesRummyEntry(
    val availability: RummyAvailability,
    val duelsLocked: Boolean,
    val block: GamesBusyGame?,
    val isWorking: Boolean,
    val balance: Long?,
) {
    /** 입구가 열려 있다(요청이 도는 중인지는 따로 본다). */
    val isOpen: Boolean get() = availability == RummyAvailability.available && !duelsLocked && block == null

    fun affordable(stake: Long?): Boolean = balance == null || stake == null || stake <= balance

    /** [탁자 열기]. */
    fun canOpenTable(stake: Long): Boolean = isOpen && !isWorking && affordable(stake)
}

object GamesRummyLobbyPlan {
    /** 사람 탭의 세 무리. 서버 정렬을 그대로 지키며 나눈다 — 무리 안에서 다시 줄 세우지 않는다. */
    data class People(val ready: List<RummyLobbyUser>, val busy: List<RummyLobbyUser>, val outdated: List<RummyLobbyUser>)

    /** 판돈 기본값(로비 응답이 오기 전). */
    val defaultStakes: List<Long> = listOf(3L, 5L, 10L)

    fun people(users: List<RummyLobbyUser>): People = People(
        ready = users.filter { it.capable != false && it.inMatch != true && it.focusMode != true && it.gameBlocked != true },
        busy = users.filter { it.capable != false && (it.inMatch == true || it.focusMode == true || it.gameBlocked == true) },
        outdated = users.filter { it.capable == false },
    )

    /** 상태 칩: 구버전 > 게임 중 > 집중 > 근무 중 > 쉬는 중. */
    fun status(user: RummyLobbyUser): GamesRummyPersonStatus = when {
        user.gameBlocked == true -> GamesRummyPersonStatus.gameBlocked
        user.capable == false -> GamesRummyPersonStatus.outdated
        user.inMatch == true -> GamesRummyPersonStatus.inMatch
        user.focusMode == true -> GamesRummyPersonStatus.focus
        user.isWorking == true -> GamesRummyPersonStatus.working
        else -> GamesRummyPersonStatus.resting
    }

    /**
     * 받은 초대 + 공개 방 한 목록(초대 먼저 · 서버 순서 · 같은 방은 한 번 · 지금 앉은 방은 뺀다).
     * 폴링이 30초라 수명이 지난 방이 남아 있을 수 있어 [isExpired] 로 거른다(없는 방에 [참가]를 세우지 않게).
     * 잠긴 빌드는 앉을 수 없으니 공개 방을 세우지 않는다 — 받은 초대는 [거절]을 위해 남긴다.
     */
    fun joinables(lobby: RummyLobby?, myRoomId: SwiftUUID?, duelsLocked: Boolean = false, isExpired: (RummyRoom) -> Boolean = { false }): List<RummyJoinable> {
        val invites = (lobby?.invites ?: emptyList()).filter { it.id != myRoomId && !isExpired(it) }
        val invited = invites.map { it.id }.toSet()
        val rooms = if (duelsLocked) {
            emptyList()
        } else {
            (lobby?.publicRooms ?: emptyList()).filter { it.id != myRoomId && it.id !in invited && !isExpired(it) }
        }
        return invites.map { RummyJoinable(it, isInvite = true) } + rooms.map { RummyJoinable(it, isInvite = false) }
    }

    fun joinedSeats(room: RummyRoom?): List<RummyRoomSeat> = (room?.seats ?: emptyList()).filter { it.state == RummySeatState.joined }

    fun maxSeats(room: RummyRoom): Int = (room.maxSeats ?: 4L).toInt()

    fun isFull(room: RummyRoom): Boolean = joinedSeats(room).size >= maxSeats(room)

    /** 카드 둘째 칩 — 초대는 앉은 수, 공개 방은 빈자리. */
    fun joinSeatChip(item: RummyJoinable): String {
        val joined = joinedSeats(item.room).size
        val max = maxSeats(item.room)
        return if (item.isInvite) RummyPhoneText.seats(joined, max) else RummyPhoneText.freeSeats(maxOf(0, max - joined))
    }

    /** [참가]·[앉기]. 이미 방에 앉았으면 못 앉는다(서버 `already_in_room`). */
    fun canJoin(item: RummyJoinable, myRoom: RummyRoom?, entry: GamesRummyEntry): Boolean =
        myRoom == null && entry.isOpen && !entry.isWorking && !isFull(item.room) && entry.affordable(item.room.stake)

    /** [참가]·[앉기]가 막힌 까닭 중 줄에 글자로 말할 것. 다른 게임 · 잠금은 로비 위 안내가, 내 방 · 비행 중은 말할 것이 없다. */
    fun joinBlockText(item: RummyJoinable, myRoom: RummyRoom?, entry: GamesRummyEntry): String? = when {
        myRoom != null || !entry.isOpen || entry.isWorking -> null
        isFull(item.room) -> RummyLobbyPhoneText.roomFullShort
        !entry.affordable(item.room.stake) -> RummyPhoneText.insufficient
        else -> null
    }

    /** 탭 글자. 받은 초대는 [사람] 탭 안에 있어서, 순위를 보는 동안 온 초대가 묻히지 않게 탭 글자가 말한다. */
    fun tabTitle(tab: GamesRummyLobbyTab, inviteCount: Int): String =
        if (tab == GamesRummyLobbyTab.people && inviteCount > 0) RummyLobbyPhoneText.peopleTabWithInvites(inviteCount) else tab.title

    /**
     * 사람 줄 오른쪽. 방이 없으면 [초대](= 판돈 시트 → 탁자 열고 부르기), 내 방(방장)이면 [초대]·'초대함'·'참가함', 남의 방이면 없음.
     * 잠긴 빌드는 초대 진입을 세우지 않는다. 잔액은 안 본다 — 판돈은 시트에서 고른다(모자라면 시트가 말한다).
     */
    fun personAction(user: RummyLobbyUser, room: RummyRoom?, amHost: Boolean, calling: List<SwiftUUID>, entry: GamesRummyEntry): GamesRummyPersonAction {
        if (user.id in calling) return GamesRummyPersonAction.Tag(RummyPhoneText.calling)
        if (entry.duelsLocked) return GamesRummyPersonAction.Hidden
        val free = user.capable != false && user.inMatch != true && user.focusMode != true && user.gameBlocked != true && !entry.isWorking && entry.block == null
        if (room == null) {
            if (entry.availability != RummyAvailability.available || user.capable == false) return GamesRummyPersonAction.Hidden
            return GamesRummyPersonAction.Invite(free)
        }
        if (!amHost) return GamesRummyPersonAction.Hidden
        when (room.seats?.firstOrNull { it.userId == user.id }?.state) {
            RummySeatState.joined -> return GamesRummyPersonAction.Tag(RummyPhoneText.joined)
            RummySeatState.invited -> return GamesRummyPersonAction.Tag(RummyPhoneText.invited)
            else -> Unit
        }
        return GamesRummyPersonAction.Invite(free && !isFull(room))
    }

    /** 입구를 막는 안내(칸마다 한 줄). 받은 초대를 접는 한 줄(`incomingFoldedNotice`)도 같은 글자라 잠금 한 줄로 합친다. */
    fun entryWarnings(blockNotice: String?, duelsLocked: Boolean): List<String> =
        listOfNotNull(blockNotice, if (duelsLocked) RummyNoticeText.updateRequired else null)

    /** 스토어 안내줄 — 입구 안내와 같은 글자면 두 번 세우지 않는다. */
    fun storeNotice(notice: String?, warnings: List<String>): String? = notice?.takeIf { it !in warnings }
}

object GamesRummyRoomPlan {
    /** [나가기] 아래 한 줄 — 탭 막대가 방을 떠나는 길이라는 것을 미리 말한다. 놀던 기기는 탭을 옮겨도 아무 일이 없어 말하지 않는다. */
    fun tabExitHint(decision: RummyCloseDecision): String? = when (decision) {
        RummyCloseDecision.leaveRoom -> RummyPhoneText.tabExitHintGuest
        RummyCloseDecision.confirmCloseRoom -> RummyPhoneText.tabExitHintHost
        RummyCloseDecision.close, RummyCloseDecision.confirmForfeit -> null
    }

    /** [시작] 은 방장 · 2명 이상 · 도는 요청 없음 · 입구 열림 · 내 판돈 있음(판돈이 움직이는 순간이다 — 서버가 어차피 거절할 것만 막는다). */
    fun canStart(room: RummyRoom?, amHost: Boolean, entry: GamesRummyEntry): Boolean =
        amHost && GamesRummyLobbyPlan.joinedSeats(room).size >= 2 && entry.isOpen && !entry.isWorking && entry.affordable(room?.stake)

    fun startTitle(room: RummyRoom?): String {
        val joined = GamesRummyLobbyPlan.joinedSeats(room).size
        return if (joined >= 2) RummyPhoneText.startWith(joined) else RummyPhoneText.start
    }

    /** 상금·분배 표시의 인원 — 혼자 앉아 있어도 2명 기준을 보인다(맥과 같다). */
    fun players(room: RummyRoom?): Int = maxOf(GamesRummyLobbyPlan.joinedSeats(room).size, 2)

    /** 탁자 가운데의 상금(판돈 × 인원). */
    fun potTotal(room: RummyRoom?): Long = (room?.stake ?: 0L) * players(room)

    /** 〔판 10〕 판돈 없는 탁자(0)는 곱셈 대신 "판돈 없는 판이에요"('판돈 없이 × 2명' · 루비 0 을 만들지 않는다). */
    fun potFormula(room: RummyRoom?): String =
        if (isStakeFree(room)) com.yehsung.aingcheck.core.stores.games.DuelGroupText.stakeFreeMatch
        else "${RummyPhoneText.stake(room?.stake)} × ${players(room)}명"

    /** 판돈 없는 탁자인가(서버 stake 0 — group 모드에서만 생긴다). 판돈을 모르면(null) 아니다. */
    fun isStakeFree(room: RummyRoom?): Boolean = room?.stake?.let { it <= 0 } == true

    /** 등수 분배 — **순수익**이다(2명 +N/−N · 3명 +N/0/−N · 4명 +2N/0/−N/−N). 안내 글자 전용이고 실제 분배는 서버 값(`payout`)만 쓴다. 4명의 3·4등은 같은 값이라 한 줄로 합친다. */
    fun splitLines(room: RummyRoom?): List<String> {
        // 〔판 10〕 판돈 없는 탁자는 나눌 루비가 없다('1등 0 · 2등 0' 을 내지 않는다).
        if (isStakeFree(room)) return emptyList()
        val stake = room?.stake ?: 0L
        return when (players(room)) {
            2 -> listOf("1등 ${RummyPhoneText.net(stake)}", "2등 ${RummyPhoneText.net(-stake)}")
            3 -> listOf("1등 ${RummyPhoneText.net(stake)}", "2등 ${RummyPhoneText.net(0)}", "3등 ${RummyPhoneText.net(-stake)}")
            else -> listOf("1등 ${RummyPhoneText.net(stake * 2)}", "2등 ${RummyPhoneText.net(0)}", "3·4등 ${RummyPhoneText.net(-stake)}")
        }
    }

    /** 서버 말이 없을 때 방 아래 안내 한 줄: 내 판돈 → 기다리는 까닭 순서. 시작할 수 있으면 없다. */
    fun hint(amHost: Boolean, room: RummyRoom?, entry: GamesRummyEntry): String? = when {
        !entry.affordable(room?.stake) -> RummyLobbyPhoneText.startBlockedShort
        !amHost -> RummyPhoneText.startHintGuest
        GamesRummyLobbyPlan.joinedSeats(room).size >= 2 -> null
        else -> RummyPhoneText.startHintHost
    }

    /** 남은 초를 올림해 정수로(맥 `left.rounded(.up)`). */
    fun countdownSeconds(remaining: Double): Int = maxOf(0, ceil(remaining).toInt())

    /** 곧 닫힌다(맥 `urgentBelow: 60` — `seconds <= urgentBelow`). */
    fun isUrgent(seconds: Int): Boolean = seconds <= 60
}

/**
 * 방 탁자의 칸(값, dp). 폭만 받는다 — 높이는 고정이고 스크롤이 받는다. 의자는 탁자 네 변에 절반씩 걸터앉고 저마다 카드 바탕이 있다(절반은 펠트 · 절반은 화면 바탕 위라 바탕 없는 글자는 어느 테마든 한쪽이 안 읽힌다).
 * 의자 순서는 코어 `RummyTableSeating`(`[아래(나), 왼, 위, 오른]`) 그대로다.
 */
class GamesRummyRoomStageLayout(val width: Double) {
    val height: Double get() = CHAIR_HEIGHT * 2 + CENTER_HEIGHT + GAP * 2

    val table: RummyCanvasRect get() = RummyCanvasRect(CHAIR_WIDTH / 2, CHAIR_HEIGHT / 2, width - CHAIR_WIDTH, height - CHAIR_HEIGHT)

    /** 탁자 가운데 글자 칸 — 왼·오른 의자에 안 닿는 폭. */
    val center: RummyCanvasRect get() = RummyCanvasRect(CHAIR_WIDTH + GAP, CHAIR_HEIGHT + GAP, width - (CHAIR_WIDTH + GAP) * 2, CENTER_HEIGHT)

    fun chair(index: Int): RummyCanvasRect {
        val midX = (width - CHAIR_WIDTH) / 2
        val midY = (height - CHAIR_HEIGHT) / 2
        return when (index) {
            0 -> RummyCanvasRect(midX, height - CHAIR_HEIGHT, CHAIR_WIDTH, CHAIR_HEIGHT)
            1 -> RummyCanvasRect(0.0, midY, CHAIR_WIDTH, CHAIR_HEIGHT)
            2 -> RummyCanvasRect(midX, 0.0, CHAIR_WIDTH, CHAIR_HEIGHT)
            else -> RummyCanvasRect(width - CHAIR_WIDTH, midY, CHAIR_WIDTH, CHAIR_HEIGHT)
        }
    }

    companion object {
        const val CHAIR_WIDTH: Double = 88.0
        const val CHAIR_HEIGHT: Double = 98.0
        const val GAP: Double = 6.0
        const val CENTER_HEIGHT: Double = 118.0
    }
}

object GamesRummyRankingPlan {
    enum class Content { rows, empty, loading, failed }

    /** @param attempted 이 탭이 적재를 한 번 해 봤다. 응답이 없는데 해 봤으면 실패다(순위 스위치가 꺼진 조립도 여기로 온다 — 영영 도는 표시로 숨기지 않는다). */
    fun content(ranking: RummyRanking?, attempted: Boolean): Content = when {
        ranking == null -> if (attempted) Content.failed else Content.loading
        ranking.rows.isNullOrEmpty() -> Content.empty
        else -> Content.rows
    }

    fun isMe(rowId: SwiftUUID, myUserID: String?): Boolean = rowId.lowercased == myUserID?.lowercase()
}
