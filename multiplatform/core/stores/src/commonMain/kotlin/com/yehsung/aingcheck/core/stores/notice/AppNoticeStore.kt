// 계약: server-contract.md §3-12 · §13-6 A(legacy 에서도 ok) · §13-7(`app_notice_feed(p_platform)` 모양 고정 — 2026-11-26) · NT-03
//       · checkcore-group-layer.md §3-2 · §4-1 · §8(AppNoticeFeed · AppNoticeItem) · WBS WP-17 '공지 카드' · 가정 A-09 · layout-B.md(칩 아래 공지 한 장 · 닫기 ×)
//
// 〔판 10 · WP-17〕 운영자 공지 카드(지금 탭 맨 위). 판 9 폰에는 공지를 읽는 길이 없었다(맥 `app_current_notice` 는 로그인 없이 읽어 그룹을 모른다).
//  · 읽기: `app_notice_feed(p_platform:'android')` — **로그인 토큰으로**(서버가 내 그룹과 겹치는 공지만 준다). 두 모드 모두 같은 모양(§13-6 A).
//  · 때: 로그인 직후(로그인 뒤 첫 활성화 — 로그아웃이 시각을 비운다) · 앱이 앞으로 올 때(5분 스로틀) · 운영자 방송 `app_config`(스로틀 없이).
//  · 실패 · 모양 오류(status 가 ok 아님 · 칸 빠짐 · JSON 아님) · 함수 없는 서버 → 카드 없음(지어내지 않는다).
//  · 닫은 id 는 **계정별**로 기억한다(기기 저장 — 로그아웃해도 남는다). 같은 id 는 다시 안 뜨고 새 id 가 오면 다시 뜬다(맥 `noticeDismissedKey` 와 같은 규칙 —
//    맥은 기기별 · 계정 무관이고 폰은 계정별이다: 그룹 대상 공지는 사람에게 가는 것이라서).
//  · `team_ids` 가 비어 있지 않으면 내 그룹(세션 프로필)과 겹칠 때만 그린다(서버가 이미 거른 것을 한 번 더 — 방금 나간 그룹의 공지가 남지 않게).
//    내 그룹을 아직 모르면 그룹 공지는 그리지 않는다(소속을 받으면 화면이 다시 판정한다).
package com.yehsung.aingcheck.core.stores.notice

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.yehsung.aingcheck.core.net.AuthErrorDisposition
import com.yehsung.aingcheck.core.net.AuthErrorRules
import com.yehsung.aingcheck.core.net.fetchAppNoticeFeed
import com.yehsung.aingcheck.core.rules.text.ChatMarkdown
import com.yehsung.aingcheck.core.session.context.SessionContext
import com.yehsung.aingcheck.core.wire.SwiftDate
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.json.swiftTry
import com.yehsung.aingcheck.core.wire.models.AppNoticeFeed
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.swiftTrim
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonPrimitive

/** 카드 한 장에 그릴 값(검사를 지난 공지). [teamIDs] 가 비면 모두에게. */
data class AppNoticeCard(
    val id: String,
    val title: String,
    val body: String,
    val linkURL: String?,
    val linkLabel: String?,
    val teamIDs: List<String>,
)

/** 공지 카드 글자. */
object AppNoticeText {
    /** 링크는 있는데 서버가 단추 글자를 안 줬을 때. */
    const val defaultLinkTitle = "자세히 보기"
    const val dismiss = "공지 닫기"
    /** TalkBack 머리(카드 전체를 한 덩어리로 읽힌다). */
    const val accessibilityHeading = "운영자 공지"
}

/** 공지 판정(순수 — 시험이 값으로 잰다). */
object AppNoticeRules {
    /** 기억해 둘 닫은 id 상한(오래된 것부터 버린다 — 공지 id 는 운영자가 손으로 지어 하루에 몇 개도 안 된다). */
    const val dismissedLimit = 50

    /**
     * 응답 → 그릴 수 있는 카드들(서버 순서 그대로). status 가 `ok` 가 아니면(모르는 낱말 · 칸 없음) **하나도 없다**.
     * 한 장마다 id · 제목 · 본문을 앞뒤 공백을 걷어 비면 버린다(맥 `AppNotice` 디코드와 같은 규칙). 링크는 http(s) 일 때만, 단추 글자는 비면 null.
     */
    fun cards(feed: AppNoticeFeed?): List<AppNoticeCard> {
        if (feed == null || feed.status != RPCStatus.ok) return emptyList()
        return feed.items.orEmpty().mapNotNull { item ->
            val id = item.id?.let(::swiftTrim)?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val title = item.title?.let(::swiftTrim)?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val body = item.body?.let(::swiftTrim)?.takeIf { it.isNotEmpty() } ?: return@mapNotNull null
            val link = item.linkUrl?.let(::swiftTrim)?.let { ChatMarkdown.openableLink(it)?.absoluteString }
            AppNoticeCard(
                id = id,
                title = title,
                body = body,
                linkURL = link,
                linkLabel = if (link == null) null else item.linkLabel?.let(::swiftTrim)?.takeIf { it.isNotEmpty() },
                teamIDs = item.teamIds.orEmpty().filter { it.isNotEmpty() },
            )
        }
    }

    /**
     * 브라우저로 열어도 되는 주소 — 채팅 링크와 **같은 문**([ChatMarkdown.openableLink]: http · https 만 · 호스트가 있고 · 사용자 정보(`…@`) ·
     * 호스트 `%` · 공백 · 제어 · 비ASCII 없음). 〔WP-17 검토〕 앞 판의 접두어 검사는 `https://you@evil.example` · `https://n%D0%B0ver.com` 을 지나보냈다.
     * 여는 자리(AppNoticeCardView)도 `ChatBubbleMarkdown.follow` 로 한 번 더 본다(두 겹).
     */
    fun isWebLink(url: String): Boolean = ChatMarkdown.isOpenable(url)

    /**
     * 지금 그릴 한 장(공지 한 장 — B안): 닫지 않았고 · 대상이 모두이거나 내 그룹과 겹치는 첫 카드. [myGroupIDs] null = 소속을 아직 모름(그룹 공지는 그리지 않는다).
     */
    fun pick(cards: List<AppNoticeCard>, dismissed: Set<String>, myGroupIDs: Set<String>?): AppNoticeCard? = cards.firstOrNull { card ->
        card.id !in dismissed && (card.teamIDs.isEmpty() || (myGroupIDs != null && card.teamIDs.any { it in myGroupIDs }))
    }

    /** [링크] 단추 글자. */
    fun linkTitle(card: AppNoticeCard): String = card.linkLabel ?: AppNoticeText.defaultLinkTitle

    /** 닫은 id 저장 칸(계정별 — 로그아웃 정리 칸 표에 넣지 않는다: 다시 로그인해도 닫은 공지는 다시 안 뜬다). */
    fun dismissedKey(userID: String): String = "aingcheck.notice.dismissed.$userID"

    fun encodeDismissed(ids: List<String>): String = JsonArray(ids.takeLast(dismissedLimit).map(::JsonPrimitive)).toString()

    /** 저장본 → 닫은 id(순서 그대로). 모양이 틀리면 빈 목록(지난 기억을 못 읽으면 공지가 한 번 더 뜰 뿐이다). */
    fun decodeDismissed(text: String?): List<String> {
        if (text == null) return emptyList()
        val array = swiftTry { SwiftJson.parse(text) as? JsonArray } ?: return emptyList()
        return array.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content }
    }
}

/**
 * 공지 카드 스토어(폰 조립 — `NowStore(noticePlatform = 'android')` 가 만든다 · 화면은 지금 탭 맨 위 한 장).
 * 자리 API: [appDidBecomeActive](스로틀) · [serverConfigDidChange](`app_config` — 스로틀 없음) · [refresh] · [dismiss] · [reset](로그아웃).
 * 화면은 [visibleNotice] 하나만 읽는다.
 */
class AppNoticeStore(
    val context: SessionContext,
    parentScope: CoroutineScope,
    /** `app_notice_feed` 의 `p_platform`(§13-7 — `macos` · `ios` · `android`). */
    val platform: String,
    /** 앞으로 올 때 다시 묻는 최소 간격(초 — 맥 공지 감시와 같은 5분). */
    var foregroundThrottleSeconds: Double = 300.0,
) {
    val scope: CoroutineScope = CoroutineScope(parentScope.coroutineContext + SupervisorJob(parentScope.coroutineContext[Job]))

    /** 마지막으로 받은(검사를 지난) 카드들 — 실패 · 모양 오류 · 함수 없음이면 빈 목록. */
    var cards: List<AppNoticeCard> by mutableStateOf(emptyList())
        private set

    /** 이 계정이 닫은 id(저장본 — [dismissedOwner] 의 것). */
    var dismissedIDs: Set<String> by mutableStateOf(emptySet())
        private set

    /** 〔판 22〕 이 세대에서 서버에 한 번이라도 물어 끝났다(실패 · 함수 없음 포함) — 그 전에는 지금 탭이 마지막에 보이던 공지로 자리를 지킨다. */
    var hasAnswered: Boolean by mutableStateOf(false)
        private set

    private var dismissedOrder: List<String> = emptyList()
    private var dismissedOwner: String? = null
    private var lastAttemptAt: SwiftDate? = null
    private var inFlight: Job? = null

    /** 날아가는 중에 온 다시 묻기(`app_config`) — 끝나면 한 번 더 묻는다(그 답은 방송 앞 상태일 수 있다). */
    private var rerunQueued = false

    /** 묻는 중인가(시험 · 진단). */
    val isRefreshing: Boolean get() = inFlight?.isActive == true

    /** 지금 그릴 한 장(없으면 null). [myGroupIDs] 는 세션 프로필의 내 그룹(소속을 아직 모르면 null). */
    fun visibleNotice(myGroupIDs: Set<String>?): AppNoticeCard? {
        if (!context.sessionStore.isSignedIn || dismissedOwner != context.sessionStore.userID) return null
        return AppNoticeRules.pick(cards, dismissedIDs, myGroupIDs)
    }

    /** 앱이 앞으로 왔다(로그인 직후 첫 활성화 포함) — 마지막으로 물은 지 [foregroundThrottleSeconds] 가 지났을 때만. */
    fun appDidBecomeActive() {
        val last = lastAttemptAt
        if (last != null && context.clock.now().timeIntervalSince(last) < foregroundThrottleSeconds) return
        refresh()
    }

    /** 운영자 방송 `app_config`(켜는 날 · 되돌리는 날 — 그때 공지가 바뀐다) — 스로틀 없이 묻는다. */
    fun serverConfigDidChange() {
        refresh()
    }

    /** 한 번 묻는다(날아가는 중이면 겹쳐 띄우지 않고 끝난 뒤 한 번 더). 로그인 상태에서만. */
    fun refresh() {
        val userID = context.sessionStore.userID
        if (!context.sessionStore.isSignedIn || userID == null) return
        if (inFlight?.isActive == true) {
            rerunQueued = true
            return
        }
        rerunQueued = false
        loadDismissed(userID)
        lastAttemptAt = context.clock.now()
        val generation = context.generation
        val service = context.service
        inFlight = scope.launch {
            val fetched: Result<AppNoticeFeed?> = try {
                Result.success(context.withSessionRetry { session -> service.fetchAppNoticeFeed(session.accessToken, platform) })
            } catch (error: Throwable) {
                if (AuthErrorRules.classify(error) == AuthErrorDisposition.cancelled) return@launch
                Result.failure(error)
            }
            if (generation != context.generation || userID != context.sessionStore.userID) return@launch
            // 실패 · 함수 없음(null) · 모양 오류(디코드 실패는 위 실패로 온다) → 카드 없음.
            val next = AppNoticeRules.cards(fetched.getOrNull())
            if (cards != next) cards = next
            hasAnswered = true
            inFlight = null
            if (rerunQueued) refresh()
        }
    }

    /** [닫기] — 이 계정에 그 id 를 남기고 카드를 내린다. 같은 id 는 다시 안 뜬다(새 id 는 뜬다). */
    fun dismiss(id: String) {
        val userID = context.sessionStore.userID ?: return
        if (id.isEmpty()) return
        loadDismissed(userID)
        if (id in dismissedIDs) return
        val order = (dismissedOrder + id).takeLast(AppNoticeRules.dismissedLimit)
        dismissedOrder = order
        dismissedIDs = order.toSet()
        context.keyValueStore.putString(AppNoticeRules.dismissedKey(userID), AppNoticeRules.encodeDismissed(order))
    }

    /** 로그아웃(세대 바뀜) — 받은 카드 · 시각을 비운다(다음 로그인 첫 활성화가 곧바로 묻는다). 닫은 id 저장본은 계정별이라 그대로 둔다. */
    fun reset() {
        inFlight?.cancel()
        inFlight = null
        rerunQueued = false
        lastAttemptAt = null
        cards = emptyList()
        hasAnswered = false
        dismissedOwner = null
        dismissedOrder = emptyList()
        dismissedIDs = emptySet()
    }

    private fun loadDismissed(userID: String) {
        if (dismissedOwner == userID) return
        val order = AppNoticeRules.decodeDismissed(context.keyValueStore.getString(AppNoticeRules.dismissedKey(userID)))
        dismissedOwner = userID
        dismissedOrder = order
        dismissedIDs = order.toSet()
    }
}
