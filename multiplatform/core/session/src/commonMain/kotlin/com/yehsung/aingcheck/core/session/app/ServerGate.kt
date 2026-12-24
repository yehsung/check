// 계약: server-contract.md §0-2·§3-1·§7-2·§13-2(◇33·◇41·◇42) · checkcore-group-layer.md §1-2·§1-3·§2-3 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
package com.yehsung.aingcheck.core.session.app

import com.yehsung.aingcheck.core.foundation.identity.ClientPlatform
import com.yehsung.aingcheck.core.foundation.platform.KeyValueStore
import com.yehsung.aingcheck.core.net.UpdateRequiredLatch
import com.yehsung.aingcheck.core.wire.json.SwiftJson
import com.yehsung.aingcheck.core.wire.json.swiftTry
import com.yehsung.aingcheck.core.wire.models.AppBootstrap
import com.yehsung.aingcheck.core.wire.models.ClientReleaseResponse
import com.yehsung.aingcheck.core.wire.models.GateMode
import com.yehsung.aingcheck.core.wire.models.RPCStatus
import com.yehsung.aingcheck.core.wire.models.ServerMode
import com.yehsung.aingcheck.core.wire.models.Suspension
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

/**
 * 화면 문 판정 한 곳(Swift `GroupGates` — checkcore-group-layer.md §1-2). **모르는 모드 = legacy, features 의 없는 키 = 꺼짐.**
 * features 밖의 group 전용 동작(빠른 문구만 · 확성기 그룹 고르기 · 순위 범위 인자 · 팀 없는 개인 근무)은 Q13 답 전까지 [isGroupMode] 로 가른다.
 */
data class GroupGates(
    /** 정규화한 모드(`legacy`|`group`). */
    val mode: String,
    val groupsUI: Boolean,
    val teamChat: Boolean,
    val globalRank: Boolean,
    val socialLogin: Boolean,
    val stakeFree: Boolean,
    /** 사람 키 근무 쓰기(`features.person_work` — ◇41, server_bundle ≥ 2). 칸이 없으면 group 모드일 때만(맥 공용 층 규칙). */
    val personWorkKeys: Boolean,
    /** 아바타 `<uid>/<무작위>.jpg` 경로(`features.avatar_folder` — ◇41, server_bundle ≥ 6). 없으면 꺼짐 = 지금 `<uid>.jpg`. */
    val avatarFolder: Boolean = false,
    /** 〔판 13 · 그룹 사진 CONTRACT §2-5〕 `features.team_photo`. 없는 키 = 꺼짐. 바꾸기 입구 · 사진 신고 고르기만 연다(보기에는 문이 없다). */
    val teamPhoto: Boolean = false,
) {
    val isGroupMode: Boolean get() = ServerMode.isGroup(mode)

    companion object {
        fun from(mode: String?, features: AppBootstrap.Features?, socialLoginFallback: Boolean? = null): GroupGates {
            val normalized = ServerMode.resolve(mode)
            return GroupGates(
                mode = normalized,
                groupsUI = features?.groupsUi == true,
                teamChat = features?.teamChat == true,
                globalRank = features?.globalRank == true,
                socialLogin = (features?.socialLogin ?: socialLoginFallback) == true,
                stakeFree = features?.stakeFree == true,
                personWorkKeys = features?.personWork ?: ServerMode.isGroup(normalized),
                avatarFolder = features?.avatarFolder == true,
                teamPhoto = features?.teamPhoto == true,
            )
        }

        /** 받은 적 없음 · 함수 없는 서버(§1-3 `legacyFallback`). */
        val legacyFallback: GroupGates = from(null, null)
    }
}

/**
 * 서버 문 상태 한 벌(`client_release` 마지막 성공값 + 이 계정의 `app_bootstrap` 마지막 성공값). 판정 값은 여기서 끌어낸다 —
 * 화면·스토어가 응답을 다시 해석하지 않는다(WBS §1-2 기능 문 표).
 */
data class ServerGateState(
    /** `client_release`(anon) 마지막 성공값. 실패하면 앞 값을 그대로 둔다. */
    val release: ClientReleaseResponse? = null,
    /** [accountID] 의 `app_bootstrap` 마지막 성공값(이번 실행에 받은 값 또는 지난 실행 저장본). 실패하면 앞 값을 그대로 둔다. */
    val bootstrap: AppBootstrap? = null,
    /** 로그인한 계정(null = 로그아웃 — 로그인 전 판정은 [release] 로만). */
    val accountID: String? = null,
    /** [bootstrap] 을 이번 실행에 서버에서 받았는가(false = 저장본 — 막기 판정 ④에는 쓰지 않는다: 지난 실행의 min_build 로 막지 않게). */
    val bootstrapIsFresh: Boolean = false,
    /**
     * 〔판 13 · 그룹 사진 — 아이폰 1.0.24 · 맥 0.4.4 `serverClosed` 맞춤〕 문이 열렸다고 읽었는데 서버가 사진 함수에 `not_enabled`(또는 함수 없음)로
     * 답했다 — 이번 로그인 동안 사진 입구(칸 · 큰 표지 누르기 · 사진 신고)를 닫는다. 그룹장이 같은 실패를 거듭 보지 않게(#d_7oTkpPLM8cQ6).
     * 새 부트스트랩으로는 풀지 않고 로그아웃 · 다른 계정만 푼다.
     */
    val teamPhotoServerClosed: Boolean = false,
) {
    /** 로그인했고 이 계정의 app_bootstrap 을 쥐고 있다 — 그 값이 client_release 를 이긴다(◇42). */
    private val boot: AppBootstrap? get() = if (accountID != null) bootstrap else null

    /** 모드: 로그인 뒤에는 `app_bootstrap.mode` 가 이긴다(사람마다 다르다 — 숨김 계정은 먼저 group). 없으면 `client_release.mode`(일반 쪽). 모르면 legacy. */
    val mode: String get() = ServerMode.resolve(boot?.mode ?: release?.mode)

    val isGroupMode: Boolean get() = ServerMode.isGroup(mode)

    /** 문지기 `off`|`block`(`probe` = off — ◇42. 표시·진단용 — 막기 판정은 [UpdateGate.decide]). */
    val gate: String get() = GateMode.normalized(boot?.gate ?: release?.gate)

    /** 계약 판(모르면 null). */
    val contract: Long? get() = boot?.contract ?: release?.contract

    /** 서버 묶음 표시(◇41 — 모르면 null). */
    val serverBundle: Long? get() = boot?.serverBundle ?: release?.serverBundle

    /**
     * 기능 문(◇42): 로그인 뒤에는 이 계정의 `app_bootstrap.features`, 그것을 아직 못 받았으면 `client_release.features`(로그인 전 문 — 일반 쪽 모드
     * 기준), 둘 다 없으면 null = 모두 꺼짐.
     */
    val features: AppBootstrap.Features? get() = boot?.features ?: release?.features

    val me: AppBootstrap.Me? get() = boot?.me

    val gates: GroupGates get() = GroupGates.from(mode, features, socialLoginFallback = release?.socialLogin)

    /** 그룹 화면(목록 · 전환 · 만들기 · 찾기 · 코드 · 설정 · 지금 탭 그룹 고르기 · 사람별 순위 · 링크 들어가기). */
    val groupsOpen: Boolean get() = gates.isGroupMode && gates.groupsUI

    /**
     * 〔판 10 · WP-19〕 화면 글자를 '그룹' 낱말로 읽을까(대표 DV-09 #d_rqHKpxTJvoil — 맥 `showsGroupScreens` · 아이폰 1.0.20 과 같은 규칙).
     * 그룹 화면 문([groupsOpen])이 열렸을 때만 참 — 닫힌 동안(legacy)은 판 9 글자('팀')를 한 글자도 바꾸지 않는다. 위젯도 이 값을 따른다.
     */
    val groupWording: Boolean get() = groupsOpen

    /** 대화방(입구 · 안 읽은 수 · 대화방 푸시 토글). */
    val chatOpen: Boolean get() = groupsOpen && gates.teamChat

    /**
     * 〔판 13 · 그룹 사진 CONTRACT §2-5〕 그룹 사진 바꾸기 입구 · 사진 신고 고르기를 열까. 그룹 화면 문이 열렸고 `features.team_photo` 가 참일 때만.
     * 꺼져 있으면 입구가 아예 없다 — 서버에 부르지 않으니 `not_enabled` 글자도 볼 일이 없다(대표 #d_7oTkpPLM8cQ6). 보기(표지)는 이 값을 보지 않는다.
     */
    val teamPhotoOpen: Boolean get() = groupsOpen && gates.teamPhoto && !teamPhotoServerClosed

    /** 전체 순위 칸 · '전체 순위 공개' 스위치. */
    val globalRankOpen: Boolean get() = groupsOpen && gates.globalRank

    /** '판돈 없이' 칩의 서버 쪽 문(로비 `stakes` 에 0 이 있는지는 부르는 쪽이 함께 본다). */
    val stakeFreeOpen: Boolean get() = gates.stakeFree

    /** 구글·애플 단추(로그인 전엔 client_release 쪽 칸). */
    val socialLoginOpen: Boolean get() = gates.socialLogin

    /**
     * 〔판 20 · 대표 #d_uDZi9Cee5swo〕 서버가 구글·애플 로그인을 **닫혔다고 분명히 답했는가**. 폰 첫 화면은 이때만 두 단추를 숨긴다 —
     * 답을 모르면(늦음 · 실패 · 칸 없음) 보인다([socialLoginOpen] 은 모르면 꺼짐이라, 인터넷이 느린 날 처음 온 사람이 가입할 길을 못 봤다).
     */
    val socialLoginClosed: Boolean
        get() = (boot?.features?.socialLogin ?: release?.features?.socialLogin ?: release?.socialLogin) == false

    /** 정지(null = 정지 아님). 정지면 그룹 입구 · 보내기 입구를 끄고 개인 기능 · 제보 탭만. */
    val suspended: Suspension? get() = me?.suspended

    /** 〔WP-04〕 정지 중인가(`me.suspended != null` — 모드와 무관, 계약 §3 공통 `suspended` 는 group·legacy 모두). */
    val isSuspended: Boolean get() = suspended != null

    /**
     * 〔WP-04〕 그룹 **입구**(만들기 · 찾기 · 코드로 들어가기 · 초대 · 확성기 그룹 고르기 · 대결 신청)를 열어 둘까 — 그룹 화면 문([groupsOpen])이 열렸고
     * 정지가 아닐 때. 그룹 화면을 **보는 것**은 [groupsOpen] 그대로다(정지돼도 내 그룹 현황은 본다). 뒤 WP(07·08·12·14·05)가 입구 단추에 이 값을 쓴다.
     */
    val groupEntriesOpen: Boolean get() = groupsOpen && !isSuspended

    /**
     * 〔WP-04〕 **보내기** 입구(1:1 메시지 · 대화방 글 · 사진 · 확성기 · 찌르기 · 대결 신청)를 열어 둘까 — 정지가 아닐 때. 제보(피드백) 탭은 이 값을 보지
     * 않는다(정지돼도 제보는 연다 — WBS §1-2 정지 줄). 서버도 같은 일을 `suspended` 로 거절하므로 이 값은 입구를 미리 끄는 화면 몫이다.
     */
    val sendEntriesOpen: Boolean get() = !isSuspended

    /** 막기 판정 ④에 넣을 값(이번 실행에 받은 것만). */
    val freshBootstrap: AppBootstrap? get() = if (bootstrapIsFresh) bootstrap else null

    /**
     * 〔판 13 · 대표 #d_CJxxRfAyalfw "세 기기 새 판이 다 나온 날 한꺼번에 켜기" · 계약 MARKDOWN-SWITCH §2〕 그룹 대화방 말풍선에 굵게 · 제목을 그릴까.
     * **이번 실행에 받은 이 계정의 app_bootstrap**([freshBootstrap])이 group 모드이고 `features.chat_group_format` 이 참일 때만. 지난 실행 저장본 ·
     * client_release · 못 받음 · 키 없음 · boolean 아님은 모두 꺼짐. 뒤 읽기가 실패하면 상태를 바꾸지 않으므로 앞서 받은 값이 남는다(§2-2).
     * 글 고르기 · 복사 · 링크 · 1:1 서식은 이 값을 보지 않는다.
     */
    val chatGroupFormatOn: Boolean get() {
        val boot = freshBootstrap ?: return false
        if (accountID == null) return false
        return ServerMode.isGroup(ServerMode.resolve(boot.mode)) && boot.features?.chatGroupFormat == true
    }

    /**
     * 〔판 13 · 반응 · 대표 #d_3wiDGkXmO7pY · REACTIONS-HIDE-contract §0〕 반응 칩 누르기 · [반응 달기]를 세울까(그룹 대화방 · 1:1 같은 값).
     * [chatGroupFormatOn] 과 같은 규칙 — 이번 실행에 받은 이 계정의 app_bootstrap 이 group 모드이고 `features.chat_reactions` 가 참일 때만.
     * 꺼져 있어도 이미 받은 반응 칩은 그린다(계약 §0 — 누르기만 막는다).
     */
    val chatReactionsOn: Boolean get() {
        val boot = freshBootstrap ?: return false
        if (accountID == null) return false
        return ServerMode.isGroup(ServerMode.resolve(boot.mode)) && boot.features?.chatReactions == true
    }

    /** 〔판 16 다음 · A06〕 내 글 [지우기] 문(같은 규칙 — `features.chat_unsend`). 꺼져 있어도 이미 지운 글은 자리표로 그린다(본문 판정). */
    val chatUnsendOn: Boolean get() {
        val boot = freshBootstrap ?: return false
        if (accountID == null) return false
        return ServerMode.isGroup(ServerMode.resolve(boot.mode)) && boot.features?.chatUnsend == true
    }

    /** 〔판 16 다음 · 답장〕 [답장] 메뉴 · 입력칸 띠 문(같은 규칙 — `features.chat_reply`). 꺼져 있어도 받은 답장(`reply_to`)은 그린다. */
    val chatReplyOn: Boolean get() {
        val boot = freshBootstrap ?: return false
        if (accountID == null) return false
        return ServerMode.isGroup(ServerMode.resolve(boot.mode)) && boot.features?.chatReply == true
    }

    /** 〔판 13 · A46〕 그룹장 · 부그룹장 [가리기] 메뉴 문(같은 규칙 — `features.team_chat_hide`). */
    val teamChatHideOn: Boolean get() {
        val boot = freshBootstrap ?: return false
        if (accountID == null) return false
        return ServerMode.isGroup(ServerMode.resolve(boot.mode)) && boot.features?.teamChatHide == true
    }

    /**
     * 〔판 14 · 그룹 게임 잠그기 · 대표 #d_kB9uzStygEhX · CONTRACT-GGL §1〕 '막은 게임' 칸 · 게임 입구 자물쇠 · 미션 자물쇠 문(같은 규칙 —
     * `features.team_game_blocks`). 꺼져 있으면 서버가 새 칸을 싣지 않고 거절도 없다 — 앱은 지금과 같게 돈다.
     */
    val teamGameBlocksOn: Boolean get() {
        val boot = freshBootstrap ?: return false
        if (accountID == null) return false
        return ServerMode.isGroup(ServerMode.resolve(boot.mode)) && boot.features?.teamGameBlocks == true
    }
}

/**
 * 서버 문 상태의 주인(세션 스토어가 하나 쥔다). **계정별 마지막 성공값**을 남긴다 — 일시 실패(오프라인 · 5xx · 시간 넘김)로 group→legacy 가
 * 깜박이지 않게 실패는 아무것도 바꾸지 않고, 모드가 바뀌는 것은 다음 **성공**에서다(되돌리기 `switch_off` 포함). 저장본은 한 칸이고 그 계정일 때만
 * 쓴다(숨김 계정의 group 이 다음 계정에 새지 않게) — 로그아웃·만료 때 세션이 지운다(`SessionPrefsKeys.userScopedKeys`).
 */
class ServerGate(private val prefs: KeyValueStore) {
    private val _state = MutableStateFlow(ServerGateState())

    val stateFlow: StateFlow<ServerGateState> = _state.asStateFlow()
    val state: ServerGateState get() = _state.value

    val mode: String get() = state.mode
    val groupsOpen: Boolean get() = state.groupsOpen

    /** 〔WP-19〕 '그룹' 낱말(뜻은 [ServerGateState.groupWording]). */
    val groupWording: Boolean get() = state.groupWording
    val chatOpen: Boolean get() = state.chatOpen
    val teamPhotoOpen: Boolean get() = state.teamPhotoOpen
    val globalRankOpen: Boolean get() = state.globalRankOpen
    val stakeFreeOpen: Boolean get() = state.stakeFreeOpen

    /** 〔WP-04〕 정지 깃발 셋(뜻은 [ServerGateState] 의 같은 이름). */
    val isSuspended: Boolean get() = state.isSuspended
    val groupEntriesOpen: Boolean get() = state.groupEntriesOpen
    val sendEntriesOpen: Boolean get() = state.sendEntriesOpen

    /** `client_release` 응답을 받았다(상태값과 무관하게 서버의 답이다 — `unknown_platform` 이면 새 칸이 비어 legacy 로 읽힌다). */
    fun applyRelease(release: ClientReleaseResponse) {
        _state.value = _state.value.copy(release = release)
    }

    /** 이 계정으로 들어왔다(로그인 · 복원 · 다른 계정으로 바꿔 탐). 같은 계정이면 그대로, 다르면 그 계정 저장본(없으면 모름 = legacy). */
    fun useAccount(userID: String) {
        val current = _state.value
        if (current.accountID == userID) return
        _state.value = current.copy(accountID = userID, bootstrap = loadCached(userID), bootstrapIsFresh = false, teamPhotoServerClosed = false)
    }

    /** 이 계정의 `app_bootstrap` 이 2xx 로 왔다 — 마지막 성공값으로 쥐고 저장한다. */
    fun applyBootstrap(userID: String, bootstrap: AppBootstrap) {
        _state.value = _state.value.copy(accountID = userID, bootstrap = bootstrap, bootstrapIsFresh = true)
        val record = JsonObject(mapOf("user_id" to JsonPrimitive(userID), "bootstrap" to bootstrap.toJson()))
        prefs.putString(STORE_KEY, record.toString())
    }

    /** 로그아웃·만료 — 계정 값만 비운다(`client_release` 는 anon 이라 남긴다). 저장 칸은 세션이 사용자 칸과 함께 지운다. */
    fun signedOut() {
        _state.value = _state.value.copy(accountID = null, bootstrap = null, bootstrapIsFresh = false, teamPhotoServerClosed = false)
    }

    /** 〔판 13 · 그룹 사진〕 서버가 사진 함수를 닫았다(`not_enabled` · 함수 없음) — 이번 로그인 동안 입구를 닫는다([ServerGateState.teamPhotoServerClosed]). */
    fun closeTeamPhoto() {
        _state.value = _state.value.copy(teamPhotoServerClosed = true)
    }

    private fun loadCached(userID: String): AppBootstrap? {
        val text = prefs.getString(STORE_KEY) ?: return null
        val record = swiftTry { SwiftJson.parse(text) as? JsonObject } ?: return null
        val owner = (record["user_id"] as? JsonPrimitive)?.takeIf { it.isString }?.content
        if (owner != userID) return null
        val body = record["bootstrap"] ?: return null
        return swiftTry { SwiftJson.decode(AppBootstrap.serializer(), body) }
    }

    companion object {
        /** 저장 칸(`SessionPrefsKeys.serverGateBootstrap` 과 같은 글자 — 세션 칸 표가 정본). */
        const val STORE_KEY: String = "aingcheck.serverGate.bootstrap"
    }
}

/** 막기 이유(Swift `UpdateBlock.Reason`). */
@Suppress("EnumEntryName")
enum class UpdateBlockReason {
    /** 어떤 요청이 426 · `AING_UPDATE_REQUIRED` 를 받았다(서버가 실제로 거절 중). */
    serverRefused,

    /** `min_build` > 이 빌드. */
    belowMinimumBuild,
}

/** 막기 한 건. [minBuild] 를 모르면(거절만 받음) null — 화면은 '필요한 빌드' 줄을 숨긴다. [serverMessage] 는 거절 본문 문구. */
data class UpdateBlock(val reason: UpdateBlockReason, val minBuild: Long?, val serverMessage: String? = null)

sealed interface UpdateGateDecision {
    data object Open : UpdateGateDecision
    data class Blocked(val block: UpdateBlock) : UpdateGateDecision
}

/**
 * 막기 판정 순수 함수(Swift `UpdateGate` — checkcore-group-layer.md §2-3, 세 기기 같은 규칙).
 *
 * | 차례 | 조건 | 결과 |
 * |---|---|---|
 * | ① | 걸쇠가 서 있다(어떤 요청이 426 을 받음) | 막음 serverRefused — 빌드를 몰라도 막는다 |
 * | ② | 내 빌드를 모른다 | 판 비교로는 막지 않음 |
 * | ③ | `client_release.status == "ok"` ∧ `min_build > 내 build` | 막음 belowMinimumBuild |
 * | ④ | `app_bootstrap.release.min_build > 내 build` | 막음 belowMinimumBuild |
 * | — | 응답 없음 · 함수 없음 · `unknown_platform` · 시간 넘김 | 막지 않음 |
 */
object UpdateGate {
    /** 이 클라가 아는 계약 판(server-contract.md §0-3). */
    const val knownContract: Long = 1

    fun decide(
        myBuild: Long?,
        release: ClientReleaseResponse?,
        bootstrap: AppBootstrap?,
        refusal: UpdateRequiredLatch.Snapshot?,
    ): UpdateGateDecision {
        val releaseMin = release?.takeIf { RPCStatus.isOK(it.status) }?.minBuild
        val bootstrapMin = bootstrap?.release?.minBuild
        if (refusal != null) {
            val known = if (myBuild == null) null else listOfNotNull(releaseMin, bootstrapMin).filter { it > myBuild }.maxOrNull()
            return UpdateGateDecision.Blocked(UpdateBlock(UpdateBlockReason.serverRefused, known, refusal.message))
        }
        if (myBuild == null) return UpdateGateDecision.Open
        if (releaseMin != null && myBuild < releaseMin) return UpdateGateDecision.Blocked(UpdateBlock(UpdateBlockReason.belowMinimumBuild, releaseMin))
        if (bootstrapMin != null && myBuild < bootstrapMin) {
            return UpdateGateDecision.Blocked(UpdateBlock(UpdateBlockReason.belowMinimumBuild, bootstrapMin))
        }
        return UpdateGateDecision.Open
    }

    /** 서버 계약 판이 이 클라보다 앞선다 → '새 버전이 있어요'만(막지 않는다). */
    fun contractAhead(release: ClientReleaseResponse?, bootstrap: AppBootstrap?): Boolean {
        val contract = bootstrap?.contract ?: release?.contract ?: return false
        return contract > knownContract
    }

    /**
     * 거절 본문에 문구가 없을 때 막기 화면 본문(영어 낱말 없이). 서버 문구가 먼저다 — 고정 판 1(◇33)의 안드로이드 서버 문구는
     * "플레이 스토어에서 새 버전으로 업데이트해 주세요." 이고 이 글은 본문이 비거나 게이트웨이가 바꿨을 때만 보인다.
     */
    fun defaultMessage(platform: ClientPlatform): String = when (platform) {
        ClientPlatform.ANDROID -> "새 버전으로 업데이트해야 쓸 수 있어요. Play 스토어에서 업데이트해 주세요."
        ClientPlatform.WINDOWS -> "새 버전으로 업데이트해야 쓸 수 있어요. 최신 버전을 설치해 주세요."
    }
}
