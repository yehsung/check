// 계약: server-contract.md §1-10(판돈 CHECK 0,3,5,10 · 0 = 판돈 없음) · §3-9(대결 · 빠른 문구 · 순위 범위) · §13-6 A·G · §13-1 #17
//       · 결정 DU-04 · DU-06 · WBS WP-05 · 맥 restructure/duel-1126 DuelGroup.swift(문구 · 판돈 꼴 · 상태 한 덩어리)
package com.yehsung.aingcheck.core.stores.games

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.duelQuickPhrases
import com.yehsung.aingcheck.core.rules.duel.DuelFee
import com.yehsung.aingcheck.core.session.context.SessionHost
import com.yehsung.aingcheck.core.stores.gomoku.GomokuQuickPhrase
import com.yehsung.aingcheck.core.wire.games.DuelQuickPhrase
import com.yehsung.aingcheck.core.wire.games.DuelQuickPhrasesResponse
import com.yehsung.aingcheck.core.wire.games.DuelRankQuery
import com.yehsung.aingcheck.core.wire.games.DuelRankScope
import kotlinx.coroutines.CancellationException

// 게임 8종이 함께 쓰는 대결 묶음 몫(그룹 개편). 두 모드를 다 견딘다:
//  · 판돈 없이(0) — 서버 로비 `stakes` 에 0 이 있고 **그리고** `features.stake_free` 가 켜졌을 때만 칩을 그린다(WBS §1-2 기능 문 표).
//    legacy 서버는 0 을 안 내리므로 지금 그대로 3·5·10. 0 은 열거에도 있다 — 받은 신청 · 대결 중 줄 · 다시 신청이 0 판을 버리지 않게.
//  · 빠른 문구만 — **group 모드 규칙**(계약 §13-1 #17 · WBS 덧붙임 5 — A-16 '두 모드'를 바꿈). legacy 는 판 9 그대로 오목 · 알까기 자유 글.
//    group 모드 목록은 서버 `duel_quick_phrases()` 순서, 실패 · 함수 없음이면 오목 여덟, 서버가 빈 목록을 주면 알약 없음.
//  · 순위 범위 — 기본은 legacy 질의(새 키 없음 = 지금 본문). 그룹/전체 스위치 한 쌍은 WP-10 이 [DuelGroupState.setRankQuery] 로 바꾼다.
//    〔WP-10 검토〕 순위 적재 8종의 공통 두 규칙: ① [전체] 인데 내 대결 '전체 순위 공개'가 꺼졌다고 알면 묻지 않는다([DuelGroupState.rankNeedsOptIn] —
//    서버는 빈 배열만 준다, §13-6 H) ② 떠날 때 질의를 찍고, 도착했을 때 범위가 바뀌었으면 버린다([DuelGroupState.isCurrentRankQuery]) — '도는 중이면
//    버림' 가드가 새 범위의 조회를 삼켰으면 그 자리에서 지금 질의로 한 번 더 묻는다.
//  · 정지 — 게임마다 status 열거에 `suspended` 를 두고 [DuelGroupText.suspended] 한 줄로 말한다.
// 문구는 0 일 때 '+0 루비' · '−0' · '0 걸고' · '판돈 0' 을 만들지 않는다(맥 V0400DuelGroupClientFixTests 와 같은 규칙).

/** 대결 묶음 문구(게임마다 다른 말은 각 *Text 에 남고, 판돈 0 · 그룹 몫만 여기). 도박 낱말은 쓰지 않는다. */
object DuelGroupText {
    /** 판돈 0 칩 · 줄의 이름. */
    const val stakeFree: String = "판돈 없이"

    /** 판돈 0 칩 아래 줄. */
    const val stakeFreeSub: String = "전적만 남아요"

    /** 판돈 0 으로 신청하는 단추(오목 · 체스 · 뒤집기 · 알까기). */
    const val challengeFree: String = "판돈 없이 도전하기"

    /** 판돈 0 으로 신청하는 단추(테트리스 · 길건너 — 그 게임은 '신청하기'). */
    const val requestFree: String = "판돈 없이 신청하기"

    /** 판돈 0 판의 결과 · 환불 자리 한 줄. */
    const val stakeFreeMatch: String = "판돈 없는 판이에요"

    /** 판돈 0 판 기권 확인(잃을 루비가 없다). */
    const val resignFree: String = "기권하면 이번 판은 져요"

    /** 신청 대상 없음(invalid)의 group 모드 문구. */
    const val challengeSameGroupOnly: String = "같은 그룹 사람에게만 신청할 수 있어요"

    /** 초대 대상 없음(invalid — 큐브 · 마작)의 group 모드 문구. */
    const val inviteSameGroupOnly: String = "같은 그룹 사람만 초대할 수 있어요"

    /** 자유 입력을 보내려 했다(group 모드 — 입력칸은 없지만 옛 길 · 시험). 맥 `DuelGroupText.quickPhrasesOnly` 와 같은 말. */
    const val quickPhrasesOnly: String = "대결 중에는 빠른 문구만 보낼 수 있어요"

    /** group 모드인데 서버 빠른 문구 목록이 비었다(운영자가 모두 껐다) — 알약 없이 이 한 줄. */
    const val quickPhrasesEmpty: String = "지금은 보낼 수 있는 빠른 문구가 없어요"

    /** 신청 결과가 '대상 없음'(invalid)일 때 — group 모드면 같은 그룹 안내, legacy 는 그 게임의 지금 문구(맥 `challengeInvalid`). */
    fun challengeInvalid(legacy: String, groupMode: Boolean): String = if (groupMode) challengeSameGroupOnly else legacy

    /** 초대 결과가 '대상 없음'(invalid)일 때(큐브 · 마작) — group 모드면 같은 그룹 안내(맥 `inviteInvalid`). */
    fun inviteInvalid(legacy: String, groupMode: Boolean): String = if (groupMode) inviteSameGroupOnly else legacy

    /** 정지된 계정(서버 status `suspended`). */
    const val suspended: String = "이용이 정지된 계정이라 지금은 대결할 수 없어요"

    /** group 모드 로비의 신청 상대 머리. */
    const val lobbyGroupTitle: String = "내 그룹 사람"

    /** group 모드 로비의 신청 상대가 비었다(미션 MI-04 와 같은 말). */
    const val lobbyGroupEmpty: String = "같은 그룹 사람이 없어요 · 기다리는 방에서 상대를 찾아 보세요"

    /** 로비 신청 상대 머리: group 모드면 "내 그룹 사람", 아니면 그 게임의 지금 글. */
    fun lobbyTitle(legacy: String, groupMode: Boolean): String = if (groupMode) lobbyGroupTitle else legacy

    /** 로비 신청 상대가 비었다: group 모드면 기다리는 방을 가리키는 한 줄, 아니면 그 게임의 지금 글. */
    fun lobbyEmpty(legacy: String, groupMode: Boolean): String = if (groupMode) lobbyGroupEmpty else legacy

    /**
     * 신고 하루 상한(서버 `rate_limit` — group 길 `report_target`). 〔WP-19〕 다른 신고(메시지 · 그룹 이름 · 확성기)와 같은 한 줄(`BlockReportText`) —
     * 같은 상한에 화면마다 다른 말을 하지 않는다. legacy 길(`report_content`)은 메시지 신고 판정을 그대로 탄다.
     */
    const val reportRateLimited: String = com.yehsung.aingcheck.core.rules.text.BlockReportText.reportRateLimited

    /** 판돈 짧은 이름: 0 → "판돈 없이", 그 밖 → "판돈 N". */
    fun stakeLabel(stake: Long): String = if (stake <= 0) stakeFree else "판돈 $stake"

    /**
     * 돌려받기가 들어간 사유 문장(무효 · 시작 못 함 · 시간 초과 · 판이 가득 참). 판돈 없는 판(0)이면 [free] — **돌려받기 말을 아예 하지 않는다**
     * (돌려받을 루비가 없다). 판돈이 있거나 모르면(null — 옛 판) [paid] 그대로(지금 글자).
     */
    fun refundReason(stake: Long?, paid: String, free: String): String = if (stake != null && stake <= 0) free else paid

    /** 판돈 한 줄: 0 → "판돈 없이", 그 밖 → "N · 이기면 +N"(순이익 — [DuelFee.winnerNet]). */
    fun stakeLine(stake: Long): String = if (stake <= 0) stakeFree else "$stake · 이기면 +${DuelFee.winnerNet(stake.toInt())}"

    /** 판돈 칩 아래 줄: 0 → "전적만 남아요", 그 밖 → "이기면 +N". */
    fun stakeGain(stake: Long): String = if (stake <= 0) stakeFreeSub else "이기면 +${DuelFee.winnerNet(stake.toInt())}"

    /** 줄 꼬리: 0 → ""(꼬리 없음), 그 밖 → " · 이기면 +N". */
    fun stakeGainSuffix(stake: Long): String = if (stake <= 0) "" else " · 이기면 +${DuelFee.winnerNet(stake.toInt())}"

    /** 판돈 칩 접근성 이름: 0 → "판돈 없이", 그 밖 → "판돈 루비 N". */
    fun stakeAccessibility(stake: Long): String = if (stake <= 0) stakeFree else "판돈 루비 $stake"

    /** 신청 단추: 0 → [challengeFree](또는 [requestFree]), 그 밖 → "N 걸고 도전하기"(또는 "신청하기"). */
    fun challengeWithStake(stake: Long, verb: String = "도전하기"): String =
        if (stake <= 0) (if (verb == "신청하기") requestFree else challengeFree) else "$stake 걸고 $verb"
}

/** 판돈 판정(열거 · 정수 둘 다). 0 = 판돈 없음(서버 §11-1 ◇5 — null 은 알까기 옛 판 뜻이라 쓰지 않는다). */
object DuelStakes {
    /** 서버가 목록을 안 줄 때의 판돈(지금 3 · 5 · 10). */
    val paidDefaults: List<Long> = listOf(3L, 5L, 10L)

    fun isFree(stake: Long?): Boolean = stake != null && stake <= 0

    /** '판돈 없이' 칩을 그리는가 — 서버 `stakes` 에 0 이 있고 **그리고** 기능 문 `stake_free` 가 켜졌다. */
    fun offersFree(serverStakes: List<Long>?, stakeFreeOpen: Boolean): Boolean = stakeFreeOpen && serverStakes?.contains(0L) == true

    /** 이 잔액으로 걸 수 있는가. 판돈 없음은 언제나 참, 잔액을 모르면(null) 막지 않는다(맥 0.3.29). */
    fun affordable(stake: Long, balance: Long?): Boolean = stake <= 0 || balance == null || balance >= stake

    /**
     * 화면이 그릴 판돈(정수 — 대기방 · 큐브 · 마작). 서버가 안 주면 [paidDefaults]. 0 은 [offersFree] 일 때만 **맨 앞**에.
     * 서버가 준 양수만 남기고(겹침 제거 · 서버 순서) 0 이 아닌 음수는 버린다.
     */
    fun offered(serverStakes: List<Long>?, stakeFreeOpen: Boolean): List<Long> {
        val paid = serverStakes?.filter { it > 0 }?.distinct()?.takeIf { it.isNotEmpty() } ?: paidDefaults
        return if (offersFree(serverStakes, stakeFreeOpen)) listOf(0L) + paid else paid
    }

    /**
     * 화면이 그릴 판돈(열거 — 오목 · 체스 · 테트리스 · 뒤집기 · 길건너 · 알까기 · 마작). 서버가 안 주면 열거의 양수 전부. 서버가 주면 그 안의 값만
     * (하나도 안 겹치면 양수 전부 — 모르는 값은 보낼 수 없다). 0 칸은 [offersFree] 일 때만 맨 앞에.
     */
    fun <E> offered(entries: List<E>, raw: (E) -> Long, serverStakes: List<Long>?, stakeFreeOpen: Boolean): List<E> {
        val paid = entries.filter { raw(it) > 0 }
        val base = if (serverStakes.isNullOrEmpty()) paid else paid.filter { raw(it) in serverStakes }.ifEmpty { paid }
        val zero = entries.firstOrNull { raw(it) <= 0 }
        return if (zero != null && offersFree(serverStakes, stakeFreeOpen)) listOf(zero) + base else base
    }

    /** 고른 값이 그릴 목록에서 빠졌으면(문이 닫힘 등) 첫 양수로 — 다시 신청 · 기본 칸이 보이지 않는 0 을 들고 있지 않게. */
    fun <E> keepVisible(selected: E, offered: List<E>, raw: (E) -> Long): E =
        if (selected in offered) selected else offered.firstOrNull { raw(it) > 0 } ?: selected
}

/** 판 안 빠른 문구(서버 목록 · 대체 목록 · 조회 결과 판정). */
object DuelQuickPhrases {
    /** 서버 목록이 없을 때 — 지금 오목 여덟(코드 · 글 그대로). */
    val fallback: List<DuelQuickPhrase> = GomokuQuickPhrase.entries.map { DuelQuickPhrase(it.rawValue, it.text) }

    /**
     * 조회 결과 → (쓸 목록, 이 세션에서 다시 묻지 않아도 되는가).
     *  · ok → 서버 목록 그대로 · 다시 안 물음. **빈 목록도 그대로**(운영자가 모두 껐다 — 오목 여덟으로 대신하면 group 서버가 `invalid` 로 막는다).
     *  · 함수 없음(응답 null — PGRST202 · 404) → 오목 여덟 · 다시 안 물음.
     *  · 그 밖(unauthorized · 연결 실패) → 들고 있던 목록 그대로 · 다음 계기에 다시 물음.
     */
    fun resolve(result: Result<DuelQuickPhrasesResponse?>, current: List<DuelQuickPhrase>): Pair<List<DuelQuickPhrase>, Boolean> {
        val response = result.getOrElse { return current to false } ?: return fallback to true
        if (response.status != "ok") return current to false
        return response.items to true
    }
}

/**
 * 게임 스토어마다 하나씩 드는 대결 묶음 상태(서버 판돈 목록 · 빠른 문구 · 순위 범위). 스토어 본체에 칸을 여럿 더하지 않으려고 한 덩어리로 둔다.
 * Compose 상태라 화면은 `store.duelGroup.x` 를 그대로 읽는다.
 */
class DuelGroupState {
    /** 로비가 내려준 판돈 목록(null = 아직 모름 · 옛 서버). */
    var serverStakes: List<Long>? by mutableStateOf(null)
        private set

    /** 판 안 빠른 문구(서버 정본 · 없으면 오목 여덟). */
    var quickPhrases: List<DuelQuickPhrase> by mutableStateOf(DuelQuickPhrases.fallback)
        private set

    /** 빠른 문구를 이 세션에서 다시 묻지 않아도 되는가(받았거나 함수가 없다고 들었다). */
    var quickPhrasesLoaded: Boolean by mutableStateOf(false)
        private set

    /** 순위 범위(기본 legacy — 지금 본문). */
    var rankQuery: DuelRankQuery by mutableStateOf(DuelRankQuery.legacy)
        private set

    /**
     * 〔판 10 · WP-10 검토〕 내 대결 '전체 순위 공개'가 꺼졌다고 **아는가**(조립이 순위 스위치 한 벌 + 전체 순위 문을 잇는다 — 폰만). null(Windows · 시험
     * 조립) = 모른다 — 지금처럼 늘 묻는다. 문이 닫혔으면(legacy) 조립 쪽이 false 를 준다.
     */
    var globalRankOffKnown: (() -> Boolean)? = null

    /** [전체] 인데 내가 켜지 않았다고 안다 — 서버는 빈 배열을 줄 뿐이라(§13-6 H) 순위 적재가 묻지 않고, 화면은 켜기 안내만 그린다. */
    val rankNeedsOptIn: Boolean get() = rankQuery.scope == DuelRankScope.global && globalRankOffKnown?.invoke() == true

    /**
     * 늦은 응답 가드: 순위 조회를 떠나보낼 때 찍은 질의가 아직 지금 질의인가. 아니면 그 응답(성공 · 실패 모두)을 화면에 옮기지 않는다 — 범위를 빨리
     * 바꾼 사이 옛 범위 줄이 새 범위 칸 아래 남지 않게.
     */
    fun isCurrentRankQuery(query: DuelRankQuery): Boolean = query == rankQuery

    private var quickPhrasesInFlight = false

    /** 로비 응답의 `stakes`. 비었거나 없으면 들고 있던 값을 둔다(가벼운 로비 · 옛 서버). */
    fun noteServerStakes(stakes: List<Long>?) {
        if (stakes.isNullOrEmpty() || stakes == serverStakes) return
        serverStakes = stakes
    }

    /** 순위 범위를 바꾼다. 바뀌었으면 true(부른 쪽이 순위를 다시 읽는다). */
    fun setRankQuery(query: DuelRankQuery): Boolean {
        if (rankQuery == query) return false
        rankQuery = query
        return true
    }

    fun applyQuickPhrases(phrases: List<DuelQuickPhrase>, loaded: Boolean) {
        if (quickPhrases != phrases) quickPhrases = phrases
        if (loaded && !quickPhrasesLoaded) quickPhrasesLoaded = true
    }

    /** 코드 → 화면 글(서버 목록 먼저, 없으면 오목 여덟). 모르는 코드는 null. */
    fun quickText(id: String): String? =
        quickPhrases.firstOrNull { it.id == id }?.text ?: GomokuQuickPhrase.fromRawValue(id)?.text

    /** 이 본문이 목록의 빠른 문구 글인가(알까기 — 본문이 글 그대로다). 비교는 글자 그대로(앞뒤 공백은 부르는 쪽이 다듬는다). */
    fun isQuickPhraseText(body: String): Boolean = quickPhrases.any { it.text == body }

    /**
     * 빠른 문구를 서버에서 한 번 받는다(세션마다 한 번 — 받았거나 함수가 없다고 들었으면 다시 안 부른다). 세션이 없거나 세대가 밀렸으면
     * 아무것도 바꾸지 않는다. 판 화면이 보일 때 부른다(실패해도 대체 목록이 이미 그려져 있다).
     */
    suspend fun refreshQuickPhrases(host: SessionHost?) {
        if (quickPhrasesLoaded || quickPhrasesInFlight || host == null) return
        val userID = host.session?.userID ?: return
        val generation = host.sessionGeneration
        quickPhrasesInFlight = true
        try {
            val result = try {
                Result.success(host.withSessionRetry { session -> host.service.duelQuickPhrases(session.accessToken) })
            } catch (e: CancellationException) {
                throw e
            } catch (e: Throwable) {
                Result.failure(e)
            }
            if (host.sessionGeneration != generation || host.session?.userID != userID) return
            val (phrases, loaded) = DuelQuickPhrases.resolve(result, quickPhrases)
            applyQuickPhrases(phrases, loaded)
        } finally {
            quickPhrasesInFlight = false
        }
    }

    /** 로그아웃 · 계정 바뀜 — 서버 값을 버리고 처음으로. */
    fun reset() {
        serverStakes = null
        quickPhrases = DuelQuickPhrases.fallback
        quickPhrasesLoaded = false
        rankQuery = DuelRankQuery.legacy
    }
}
