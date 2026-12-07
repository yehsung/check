// 계약: server-contract.md §3-2 · §13-2 ◇38·◇39 · §13-6 A·B · §13-7 (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조) · checkcore-group-layer.md §3-3 · §8
// 계약: server-contract.md §13-7 (team_preview team.id · team.is_member · team_rotate_code invite — 11-26 서버 안정화 더함, G04b)
package com.yehsung.aingcheck.core.wire.models

import com.yehsung.aingcheck.core.wire.json.SwiftDecodableSerializer
import com.yehsung.aingcheck.core.wire.json.SwiftDecoding
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.descriptors.buildClassSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// 내 그룹 목록·미리보기·찾기·만들기·들어가기·요청·관리. 서버 키는 team_id 그대로, 클라 이름은 Group*(checkcore P1).
// 응답 칸은 전부 lossy(칸 하나가 깨져도 그 칸만 null), 필수는 줄의 id 하나(없으면 그 줄을 버린다). 낱말 칸(role · visibility · join_policy ·
// mode · status)은 String — 접기는 ServerTypes 의 object 들이 한다. 요청 본문의 null 칸은 **키째 빠진다**(= 서버 기본값, checkcore P6):
// 이 파일의 RPC 는 기본값 없는 인자가 늘 값이 있어 JSON null 을 실을 일이 없다.

// ---------------------------------------------------------------- team_mine

/**
 * `team_mine()` 응답(= 맥 `work_tick_v2.teams`). legacy 에서도 같은 모양으로 지금 팀 한 줄(§13-6 B). `mode` 는 늘 `app_bootstrap.mode` 와 같다.
 * `requests_out` = 내가 낸 대기 중 가입 요청(§13-7 11-26 더함 — 앱을 다시 켜도 '승인 기다리는 중'·[요청 거두기]를 그림). legacy 에서는 `[]`.
 */
@Serializable(with = GroupList.Serializer::class)
data class GroupList(
    val status: String? = null,
    val mode: String? = null,
    val teams: List<GroupSummary>? = null,
    val requestsOut: List<GroupOutgoingRequest>? = null,
    /**
     * 〔판 14 · 그룹 게임 잠그기 CONTRACT-GGL §3-3〕 내게 걸린 막힘 합계(내가 든 그룹 가운데 하나라도 막은 게임 키마다 한 줄 — `all` 은 서버가 키마다 펼쳐 싣는다).
     * 서버 스위치가 켜졌을 때만 온다 — 없음 · null = 막힘 없음. 모든 게임 입구가 이 칸 하나를 같이 읽는다.
     */
    val blockedGames: List<GroupBlockedGame>? = null,
) {
    /** 처음 든 그룹 먼저(서버 순서 그대로). 상한(5)을 가정하지 않는다(Q25). */
    val groups: List<GroupSummary> get() = teams ?: emptyList()

    /** 내가 낸 대기 중 요청(없음·null = 빈 목록). */
    val outgoingRequests: List<GroupOutgoingRequest> get() = requestsOut ?: emptyList()

    /** 모르는 모드·없음 = legacy. */
    val resolvedMode: String get() = ServerMode.resolve(mode)

    object Serializer : SwiftDecodableSerializer<GroupList>("GroupList") {
        override fun deserialize(decoder: Decoder): GroupList {
            val c = SwiftDecoding.keyed(decoder)
            return GroupList(
                status = c.lossyString("status"),
                mode = c.lossyString("mode"),
                teams = c.lossyRows("teams", GroupSummary.serializer()),
                requestsOut = c.lossyRows("requests_out", GroupOutgoingRequest.serializer()),
                blockedGames = c.lossyRows("blocked_games", GroupBlockedGame.serializer()),
            )
        }
    }
}

/**
 * 〔판 14 · CONTRACT-GGL §3-3〕 `team_mine.blocked_games` 한 줄 `{key, team_ids, team_names}`. [key] 가 없는 줄은 버린다.
 * [teamNames] 의 null = 운영자가 이름을 가린 그룹(그 자리를 지키려고 글자가 아닌 칸도 null 로 남긴다 — [teamIds] 와 같은 차례).
 */
@Serializable(with = GroupBlockedGame.Serializer::class)
data class GroupBlockedGame(
    val key: String,
    val teamIds: List<String> = emptyList(),
    val teamNames: List<String?> = emptyList(),
) {
    object Serializer : SwiftDecodableSerializer<GroupBlockedGame>("GroupBlockedGame") {
        override fun deserialize(decoder: Decoder): GroupBlockedGame {
            val c = SwiftDecoding.keyed(decoder)
            val names = (c.raw("team_names") as? JsonArray)?.map { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content }
            return GroupBlockedGame(
                key = c.string("key"),
                teamIds = c.lossyStrings("team_ids").orEmpty(),
                teamNames = names.orEmpty(),
            )
        }
    }
}

/**
 * `team_mine.requests_out` 한 줄 `{request_id, team_id, name, created_at}`(§13-7). 거두기는 `team_request_cancel(p_team_id)` 라
 * **team_id 와 request_id 둘 다 필수**(없으면 그 줄만 버린다).
 */
@Serializable(with = GroupOutgoingRequest.Serializer::class)
data class GroupOutgoingRequest(
    val requestId: String,
    val teamId: String,
    val name: String? = null,
    val createdAt: String? = null,
    /** 〔판 13 · 그룹 사진 CONTRACT §2-4〕 없거나 가렸으면 null. */
    val photoPath: String? = null,
    /** 〔판 14 · CONTRACT-GGL §3-2〕 그 그룹이 막아 둔 게임 키(가입 요청 화면 한 줄). 스위치가 켜졌을 때만 온다 — 없음 = 막힘 없음. */
    val gameBlocks: List<String>? = null,
) {
    val id: String get() = requestId

    object Serializer : SwiftDecodableSerializer<GroupOutgoingRequest>("GroupOutgoingRequest") {
        override fun deserialize(decoder: Decoder): GroupOutgoingRequest {
            val c = SwiftDecoding.keyed(decoder)
            return GroupOutgoingRequest(
                requestId = c.string("request_id"),
                teamId = c.string("team_id"),
                name = c.lossyString("name"),
                createdAt = c.lossyString("created_at"),
                photoPath = c.lossyString("photo_path"),
                gameBlocks = c.lossyStrings("game_blocks"),
            )
        }
    }
}

/** `team_mine` 한 줄. */
@Serializable(with = GroupSummary.Serializer::class)
data class GroupSummary(
    val teamId: String,
    val name: String? = null,
    val role: String? = null,
    val visibility: String? = null,
    val joinPolicy: String? = null,
    val adminManaged: Boolean? = null,
    val memberCount: Long? = null,
    val memberCap: Long? = null,
    val weeklyGoalHours: Long? = null,
    val joinedAt: String? = null,
    val prefs: GroupPrefs? = null,
    /** 코드를 꺼낼 수 있는 사람에게만(그룹장·부그룹장, `invite_by_members` 면 그룹원 — legacy 는 그룹원 모두). 아니면 null. */
    val invite: GroupInvite? = null,
    val pendingRequests: Long? = null,
    val chatUnread: Long? = null,
    /** 그룹원도 초대 코드를 꺼낼 수 있나(§13-7 11-26 더함 — 그룹원 누구나 이 값을 본다). 설정 화면 스위치의 지금 값. */
    val inviteByMembers: Boolean? = null,
    /**
     * 〔판 13 · 소마 인계 A1 · CONTRACT §8-6〕 이 그룹이 소마인가(`is_soma` = 서버 `app_config.soma_team_id` 와 같은가). 소마 전용 기능('소속 센터' 줄)은
     * 이 칸으로만 가른다 — `admin_managed` 로 가르지 않는다(대표 "소마 그룹도 최대한 다른 그룹과 똑같이 하되 구분은 해놔야돼"). 없는 서버면 null.
     */
    val isSoma: Boolean? = null,
    /**
     * 〔판 13 · F25 · 대표 #d_omVfQ263wPhw〕 운영자가 이 그룹 이름을 가렸나(서버 `team__mine_row` — 그룹원에게는 이름을 그대로 주고 이 칸만 켠다).
     * 바깥(목록 · 리그)에서는 이름이 null 이다. 아이폰 1.0.24 CheckCore GroupSummary.nameHidden 과 같은 칸. 없는 서버면 null.
     */
    val nameHidden: Boolean? = null,
    /**
     * 〔판 13 · 그룹 사진 CONTRACT §2-4〕 공개 버킷 `team-photos` 안 경로(`<uuid v4>.jpg`). 없거나 운영자가 가렸으면 null. 그리기는 이 칸만 본다.
     */
    val photoPath: String? = null,
    /** 운영자가 사진을 가렸나(`photo_hidden_at is not null` — 경로와 상관없다, CONTRACT §8-3-12). 관리자 안내 줄에만 쓴다. */
    val photoHidden: Boolean? = null,
    /** 운영자가 사진 바꾸기를 잠갔나. 단추 끄기 · 잠김 안내 줄에 쓴다. */
    val photoLocked: Boolean? = null,
    /** 지금 사진을 내가 올렸나(`photo_by = 나`, CONTRACT §8-1 10). 신고 고르기에서 [그룹 사진]을 뺄 때만 쓴다. */
    val photoMine: Boolean? = null,
    /**
     * 〔판 14 · CONTRACT-GGL §3-2〕 이 그룹이 막아 둔 게임 키(§2 차례 · `["all"]` = 모두 막기). 스위치가 켜졌을 때만 온다 — 없음 = 막힘 없음.
     * 그룹 설정 '막은 게임' 칸(그룹장 · 부그룹장 바꾸기 · 그룹원 읽기만)과 그 그룹 순위의 막은 게임 숨기기가 읽는다.
     */
    val gameBlocks: List<String>? = null,
) {
    val id: String get() = teamId

    /** 모르는 역할 = 그룹원. */
    val resolvedRole: String get() = GroupRole.resolve(role)

    object Serializer : SwiftDecodableSerializer<GroupSummary>("GroupSummary") {
        override fun deserialize(decoder: Decoder): GroupSummary {
            val c = SwiftDecoding.keyed(decoder)
            return GroupSummary(
                teamId = c.string("team_id"),
                name = c.lossyString("name"),
                role = c.lossyString("role"),
                visibility = c.lossyString("visibility"),
                joinPolicy = c.lossyString("join_policy"),
                adminManaged = c.lossyBool("admin_managed"),
                memberCount = c.lossyLong("member_count"),
                memberCap = c.lossyLong("member_cap"),
                weeklyGoalHours = c.lossyLong("weekly_goal_hours"),
                joinedAt = c.lossyString("joined_at"),
                prefs = c.lossy("prefs", GroupPrefs.serializer()),
                invite = c.lossy("invite", GroupInvite.serializer()),
                pendingRequests = c.lossyLong("pending_requests"),
                chatUnread = c.lossyLong("chat_unread"),
                inviteByMembers = c.lossyBool("invite_by_members"),
                isSoma = c.lossyBool("is_soma"),
                nameHidden = c.lossyBool("name_hidden"),
                photoPath = c.lossyString("photo_path"),
                photoHidden = c.lossyBool("photo_hidden"),
                photoLocked = c.lossyBool("photo_locked"),
                photoMine = c.lossyBool("photo_mine"),
                gameBlocks = c.lossyStrings("game_blocks"),
            )
        }
    }
}

/**
 * 그룹마다 내 설정 넷. 응답(`team_mine.prefs` · `team_set_my_prefs.prefs`)이자 **쓰기 패치**(`team_set_my_prefs.p_patch` — null 칸은 키가
 * 빠진다 = 안 바꿈). 대화방 알림 끄기도 이것(`chatMuted = true`).
 */
@Serializable(with = GroupPrefs.Serializer::class)
data class GroupPrefs(
    val showWork: Boolean? = null,
    val notifyMuted: Boolean? = null,
    val chatMuted: Boolean? = null,
    val celebrate: Boolean? = null,
) {
    object Serializer : KSerializer<GroupPrefs> {
        override val descriptor: SerialDescriptor = buildClassSerialDescriptor("GroupPrefs")

        override fun deserialize(decoder: Decoder): GroupPrefs {
            val c = SwiftDecoding.keyed(decoder)
            return GroupPrefs(
                showWork = c.lossyBool("show_work"),
                notifyMuted = c.lossyBool("notify_muted"),
                chatMuted = c.lossyBool("chat_muted"),
                celebrate = c.lossyBool("celebrate"),
            )
        }

        override fun serialize(encoder: Encoder, value: GroupPrefs) {
            val map = LinkedHashMap<String, JsonElement>()
            value.showWork?.let { map["show_work"] = JsonPrimitive(it) }
            value.notifyMuted?.let { map["notify_muted"] = JsonPrimitive(it) }
            value.chatMuted?.let { map["chat_muted"] = JsonPrimitive(it) }
            value.celebrate?.let { map["celebrate"] = JsonPrimitive(it) }
            (encoder as JsonEncoder).encodeJsonElement(JsonObject(map))
        }
    }
}

/** 초대(`team_mine.invite` · 〔WP-22〕 `team_rotate_code.invite` 도 같은 모양). `link` = `https://aing-check.vercel.app/g/<code>`(◇38) — 클라는 주소를 짓지 않고 이 값을 그대로 쓴다. */
@Serializable(with = GroupInvite.Serializer::class)
data class GroupInvite(
    val code: String? = null,
    val expiresAt: String? = null,
    val maxUses: Long? = null,
    val uses: Long? = null,
    val link: String? = null,
) {
    object Serializer : SwiftDecodableSerializer<GroupInvite>("GroupInvite") {
        override fun deserialize(decoder: Decoder): GroupInvite {
            val c = SwiftDecoding.keyed(decoder)
            return GroupInvite(
                code = c.lossyString("code"),
                expiresAt = c.lossyString("expires_at"),
                maxUses = c.lossyLong("max_uses"),
                uses = c.lossyLong("uses"),
                link = c.lossyString("link"),
            )
        }
    }
}

// ---------------------------------------------------------------- team_preview · team_public_list

/**
 * `team_preview(p_code)`(anon·auth · 문지기 허용 경로). legacy 에서는 어떤 코드에도 `not_enabled`(◇39).
 * status: ok · not_found · expired(소마 포함) · used_up · full · not_enabled.
 * 〔판 10 · WP-22〕 로그인한 사람에게는 `team.id` · `team.is_member` 가 더 온다(§13-7 11-26). anon(랜딩 · 가입 화면)에는 없다.
 */
@Serializable(with = GroupPreviewResponse.Serializer::class)
data class GroupPreviewResponse(val status: String? = null, val team: GroupPreview? = null) {
    object Serializer : SwiftDecodableSerializer<GroupPreviewResponse>("GroupPreviewResponse") {
        override fun deserialize(decoder: Decoder): GroupPreviewResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupPreviewResponse(status = c.lossyString("status"), team = c.lossy("team", GroupPreview.serializer()))
        }
    }
}

@Serializable(with = GroupPreview.Serializer::class)
data class GroupPreview(
    /** 운영자가 가린 이름이면 null(+ [nameHidden] true). */
    val name: String? = null,
    val memberCount: Long? = null,
    val weeklyGoalHours: Long? = null,
    val joinPolicy: String? = null,
    val visibility: String? = null,
    /** 계약 ◇39·서버 초안 G01b 의 칸 — checkcore 모델에는 없다(더하기만 함). */
    val nameHidden: Boolean? = null,
    /**
     * 〔판 10 · WP-22〕 그룹 id(uuid 글자 — §13-7 11-26 G04b). **로그인했을 때만** 온다(anon 은 null). 견줄 때는 대소문자를 가리지 않는다
     * (화면이 소문자로 맞춰 쓴다).
     */
    val id: String? = null,
    /**
     * 〔판 10 · WP-22〕 내가 이미 든 그룹인가(§13-7 11-26 G04b — 로그인했을 때만, anon 은 null). 이미 든 그룹이면 코드가 만료 · 횟수 다 씀 · 가득 ·
     * 운영자 관리여도 `status:"ok"` + `is_member:true` 로 온다 → 앱은 '이미 든 그룹이에요 [열기]'를 [id] 로 연다.
     */
    val isMember: Boolean? = null,
    /** 〔판 13 · 그룹 사진 CONTRACT §2-4〕 공개 버킷 `team-photos` 안 경로(`<uuid v4>.jpg`). 없거나 가렸으면 null — 옛 서버도 null. */
    val photoPath: String? = null,
    /** 〔판 14 · CONTRACT-GGL §3-2〕 그 그룹이 막아 둔 게임 키(미리보기 한 줄 — 로그인 전에도 키만 온다). 없음 = 막힘 없음. */
    val gameBlocks: List<String>? = null,
) {
    object Serializer : SwiftDecodableSerializer<GroupPreview>("GroupPreview") {
        override fun deserialize(decoder: Decoder): GroupPreview {
            val c = SwiftDecoding.keyed(decoder)
            return GroupPreview(
                name = c.lossyString("name"),
                memberCount = c.lossyLong("member_count"),
                weeklyGoalHours = c.lossyLong("weekly_goal_hours"),
                joinPolicy = c.lossyString("join_policy"),
                visibility = c.lossyString("visibility"),
                nameHidden = c.lossyBool("name_hidden"),
                id = c.lossyString("id"),
                isMember = c.lossyBool("is_member"),
                photoPath = c.lossyString("photo_path"),
                gameBlocks = c.lossyStrings("game_blocks"),
            )
        }
    }
}

/** `team_public_list(p_query, p_limit, p_after)`. status: ok · not_enabled. `next` 는 불투명(글자든 수든 받은 꼴로 [TeamPublicListRequest.pAfter] 에). */
@Serializable(with = PublicGroupPage.Serializer::class)
data class PublicGroupPage(
    val status: String? = null,
    val items: List<PublicGroupItem>? = null,
    val next: JsonPrimitive? = null,
) {
    object Serializer : SwiftDecodableSerializer<PublicGroupPage>("PublicGroupPage") {
        override fun deserialize(decoder: Decoder): PublicGroupPage {
            val c = SwiftDecoding.keyed(decoder)
            return PublicGroupPage(
                status = c.lossyString("status"),
                items = c.lossyRows("items", PublicGroupItem.serializer()),
                next = c.lossyCursor("next"),
            )
        }
    }
}

@Serializable(with = PublicGroupItem.Serializer::class)
data class PublicGroupItem(
    val teamId: String,
    val name: String? = null,
    val memberCount: Long? = null,
    val joinPolicy: String? = null,
    val weeklyGoalHours: Long? = null,
    val createdAt: String? = null,
    /** 운영자가 가린 이름(`name:null`). 서버 초안 G04 의 칸 — checkcore 모델에는 없다(더하기만 함, 아래 둘도 같음). */
    val nameHidden: Boolean? = null,
    /** 내가 이미 든 그룹. */
    val isMember: Boolean? = null,
    /** 내가 낸 대기 중 가입 요청이 있다('승인 기다리는 중'). */
    val requested: Boolean? = null,
    /** 〔판 13 · 그룹 사진 CONTRACT §2-4〕 없거나 가렸으면 null. */
    val photoPath: String? = null,
    /** 〔판 14 · CONTRACT-GGL §3-2〕 그 그룹이 막아 둔 게임 키(공개 목록 줄 한 줄). 없음 = 막힘 없음. */
    val gameBlocks: List<String>? = null,
) {
    val id: String get() = teamId

    object Serializer : SwiftDecodableSerializer<PublicGroupItem>("PublicGroupItem") {
        override fun deserialize(decoder: Decoder): PublicGroupItem {
            val c = SwiftDecoding.keyed(decoder)
            return PublicGroupItem(
                teamId = c.string("team_id"),
                name = c.lossyString("name"),
                memberCount = c.lossyLong("member_count"),
                joinPolicy = c.lossyString("join_policy"),
                weeklyGoalHours = c.lossyLong("weekly_goal_hours"),
                createdAt = c.lossyString("created_at"),
                nameHidden = c.lossyBool("name_hidden"),
                isMember = c.lossyBool("is_member"),
                requested = c.lossyBool("requested"),
                photoPath = c.lossyString("photo_path"),
                gameBlocks = c.lossyStrings("game_blocks"),
            )
        }
    }
}

// ---------------------------------------------------------------- 쓰기 응답

/**
 * `team_create`. status: ok · not_allowed · limit_teams · limit_created · limit_daily · name_invalid · suspended · not_enabled.
 * [link] = 서버 `app__invite_link(code)`(◇38 — 서버 초안 G04 의 칸, checkcore 모델에는 없다 · 더하기만 함). 클라는 주소를 짓지 않고 이 값을 그대로 쓴다.
 */
@Serializable(with = GroupCreateResponse.Serializer::class)
data class GroupCreateResponse(val status: String? = null, val teamId: String? = null, val inviteCode: String? = null, val link: String? = null) {
    object Serializer : SwiftDecodableSerializer<GroupCreateResponse>("GroupCreateResponse") {
        override fun deserialize(decoder: Decoder): GroupCreateResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupCreateResponse(
                status = c.lossyString("status"),
                teamId = c.lossyString("team_id"),
                inviteCode = c.lossyString("invite_code"),
                link = c.lossyString("link"),
            )
        }
    }
}

/**
 * `team_join` · `team_join_public`. status: ok · requested · already_member · not_found · expired · used_up · full · limit_teams · suspended ·
 * not_enabled. `requested`(승인 대기)일 때도 team_id 가 온다(§13-7 11-26 — 그 id 로 `team_request_cancel`).
 */
@Serializable(with = GroupJoinResponse.Serializer::class)
data class GroupJoinResponse(val status: String? = null, val teamId: String? = null) {
    object Serializer : SwiftDecodableSerializer<GroupJoinResponse>("GroupJoinResponse") {
        override fun deserialize(decoder: Decoder): GroupJoinResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupJoinResponse(status = c.lossyString("status"), teamId = c.lossyString("team_id"))
        }
    }
}

/** `team_requests(p_team_id)`(그룹장·부그룹장). status: ok · forbidden. */
@Serializable(with = GroupJoinRequestList.Serializer::class)
data class GroupJoinRequestList(val status: String? = null, val items: List<GroupJoinRequest>? = null) {
    object Serializer : SwiftDecodableSerializer<GroupJoinRequestList>("GroupJoinRequestList") {
        override fun deserialize(decoder: Decoder): GroupJoinRequestList {
            val c = SwiftDecoding.keyed(decoder)
            return GroupJoinRequestList(status = c.lossyString("status"), items = c.lossyRows("items", GroupJoinRequest.serializer()))
        }
    }
}

/** 받은 요청 한 줄. `user` 는 그룹 밖 사람이라 별명·캐릭터만 온다(나머지 null). 사람 줄이 null·깨짐이어도 요청 줄은 남는다. */
@Serializable(with = GroupJoinRequest.Serializer::class)
data class GroupJoinRequest(val requestId: String, val user: PersonCard? = null, val createdAt: String? = null) {
    val id: String get() = requestId

    object Serializer : SwiftDecodableSerializer<GroupJoinRequest>("GroupJoinRequest") {
        override fun deserialize(decoder: Decoder): GroupJoinRequest {
            val c = SwiftDecoding.keyed(decoder)
            return GroupJoinRequest(
                requestId = c.string("request_id"),
                user = c.lossy("user", PersonCard.serializer()),
                createdAt = c.lossyString("created_at"),
            )
        }
    }
}

/** `team_leave`. status: ok · owner_must_transfer · not_member. 혼자 남은 그룹장 = 해산으로 끝남 `{status:'ok', disbanded:true, purge_at}`(§13-7 11-26). */
@Serializable(with = GroupLeaveResponse.Serializer::class)
data class GroupLeaveResponse(val status: String? = null, val disbanded: Boolean? = null, val purgeAt: String? = null) {
    object Serializer : SwiftDecodableSerializer<GroupLeaveResponse>("GroupLeaveResponse") {
        override fun deserialize(decoder: Decoder): GroupLeaveResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupLeaveResponse(status = c.lossyString("status"), disbanded = c.lossyBool("disbanded"), purgeAt = c.lossyString("purge_at"))
        }
    }
}

/** `team_disband`. status: ok · forbidden. */
@Serializable(with = GroupDisbandResponse.Serializer::class)
data class GroupDisbandResponse(val status: String? = null, val purgeAt: String? = null) {
    object Serializer : SwiftDecodableSerializer<GroupDisbandResponse>("GroupDisbandResponse") {
        override fun deserialize(decoder: Decoder): GroupDisbandResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupDisbandResponse(status = c.lossyString("status"), purgeAt = c.lossyString("purge_at"))
        }
    }
}

/** `team_update(p_team_id, p_patch)`. status: ok · forbidden · name_invalid · invalid. `team` 모양은 Q20(제안: team_mine 한 줄). */
@Serializable(with = GroupUpdateResponse.Serializer::class)
data class GroupUpdateResponse(val status: String? = null, val team: GroupSummary? = null) {
    object Serializer : SwiftDecodableSerializer<GroupUpdateResponse>("GroupUpdateResponse") {
        override fun deserialize(decoder: Decoder): GroupUpdateResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupUpdateResponse(status = c.lossyString("status"), team = c.lossy("team", GroupSummary.serializer()))
        }
    }
}

/**
 * 〔판 13 · 그룹 사진 CONTRACT §2-2〕 `team_photo_begin(p_team_id)` → `{status:'ok', path, expires_at}` · 거절이면 `{status, reason?, retry_after_seconds?}`.
 * status: ok · unauthorized · not_enabled · forbidden(reason role · photo_locked) · suspended · rate_limited.
 */
@Serializable(with = GroupPhotoBeginResponse.Serializer::class)
data class GroupPhotoBeginResponse(
    val status: String? = null,
    val path: String? = null,
    val expiresAt: String? = null,
    val reason: String? = null,
    val retryAfterSeconds: Long? = null,
) {
    object Serializer : SwiftDecodableSerializer<GroupPhotoBeginResponse>("GroupPhotoBeginResponse") {
        override fun deserialize(decoder: Decoder): GroupPhotoBeginResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupPhotoBeginResponse(
                status = c.lossyString("status"),
                path = c.lossyString("path"),
                expiresAt = c.lossyString("expires_at"),
                reason = c.lossyString("reason"),
                retryAfterSeconds = c.lossyLong("retry_after_seconds"),
            )
        }
    }
}

/**
 * 〔판 13 · 그룹 사진 CONTRACT §2-2〕 `team_set_photo(p_team_id, p_path)` · `team_remove_photo(p_team_id)` → `{status, team: <team_mine 한 줄>}` · 거절이면
 * `{status, reason?}`. set 의 `invalid_photo.reason` 은 bad_path · missing · used · expired · bad_file.
 */
@Serializable(with = GroupPhotoResponse.Serializer::class)
data class GroupPhotoResponse(val status: String? = null, val team: GroupSummary? = null, val reason: String? = null) {
    object Serializer : SwiftDecodableSerializer<GroupPhotoResponse>("GroupPhotoResponse") {
        override fun deserialize(decoder: Decoder): GroupPhotoResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupPhotoResponse(
                status = c.lossyString("status"),
                team = c.lossy("team", GroupSummary.serializer()),
                reason = c.lossyString("reason"),
            )
        }
    }
}

/**
 * `team_rotate_code`. status: ok · forbidden · suspended. 답 = `{status, invite_code, invite}`(§13-7 11-26 — §2 표의 `{status, invite_code}` 는 옛 글).
 * 〔판 10 · WP-22〕 [invite] 는 `team_mine.invite` 와 같은 모양(code · link · expires_at · max_uses · uses) — 바꾼 뒤 team_mine 을 다시 읽지 않아도 된다.
 * 옛 서버(칸 없음)면 null.
 */
@Serializable(with = GroupRotateCodeResponse.Serializer::class)
data class GroupRotateCodeResponse(val status: String? = null, val inviteCode: String? = null, val invite: GroupInvite? = null) {
    object Serializer : SwiftDecodableSerializer<GroupRotateCodeResponse>("GroupRotateCodeResponse") {
        override fun deserialize(decoder: Decoder): GroupRotateCodeResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupRotateCodeResponse(
                status = c.lossyString("status"),
                inviteCode = c.lossyString("invite_code"),
                invite = c.lossy("invite", GroupInvite.serializer()),
            )
        }
    }
}

/** `team_set_my_prefs`. status: ok · not_member. */
@Serializable(with = GroupPrefsResponse.Serializer::class)
data class GroupPrefsResponse(val status: String? = null, val prefs: GroupPrefs? = null) {
    object Serializer : SwiftDecodableSerializer<GroupPrefsResponse>("GroupPrefsResponse") {
        override fun deserialize(decoder: Decoder): GroupPrefsResponse {
            val c = SwiftDecoding.keyed(decoder)
            return GroupPrefsResponse(status = c.lossyString("status"), prefs = c.lossy("prefs", GroupPrefs.serializer()))
        }
    }
}

// ---------------------------------------------------------------- 요청 본문(p_* — null 칸은 키째 빠진다 = 서버 기본값)

/**
 * `team_update.p_patch`. 키: name · visibility · join_policy · invite_by_members(그룹장) · weekly_goal_hours(그룹장·부그룹장) ·
 * game_blocks(그룹장·부그룹장 — 판 14). null = 안 바꿈. 주간 목표 바꾸기도 이것(`GroupPatch(weeklyGoalHours = N)`).
 */
@Serializable
data class GroupPatch(
    @SerialName("name") val name: String? = null,
    @SerialName("visibility") val visibility: String? = null,
    @SerialName("join_policy") val joinPolicy: String? = null,
    @SerialName("invite_by_members") val inviteByMembers: Boolean? = null,
    @SerialName("weekly_goal_hours") val weeklyGoalHours: Long? = null,
    /**
     * 〔판 14 · CONTRACT-GGL §3-1〕 막을 게임 키 배열(§2 키 · `["all"]` = 모두 막기). **빈 배열 `[]` = 다 풀기**(null 과 다르다 — null 은 키째 빠져 안 바꿈).
     * 서버 스위치가 꺼져 있으면 서버가 `invalid` 로 거절한다 — 화면은 켜졌을 때만 이 칸을 싣는다.
     */
    @SerialName("game_blocks") val gameBlocks: List<String>? = null,
)

/** `{p_team_id}` — team_join_public · team_request_cancel · team_requests · team_leave · team_disband. */
@Serializable
data class TeamIDRequest(@SerialName("p_team_id") val pTeamId: String)

/** 〔판 13 · 그룹 사진〕 `{p_team_id, p_path}` — team_set_photo(경로는 team_photo_begin 이 준 값 그대로). */
@Serializable
data class TeamSetPhotoRequest(@SerialName("p_team_id") val pTeamId: String, @SerialName("p_path") val pPath: String)

/** `{p_code}` — team_preview · team_join. */
@Serializable
data class TeamCodeRequest(@SerialName("p_code") val pCode: String)

/** `{p_team_id, p_user_id}` — team_kick · team_transfer_owner. */
@Serializable
data class TeamMemberRequest(@SerialName("p_team_id") val pTeamId: String, @SerialName("p_user_id") val pUserId: String)

/** `team_set_role` — deputy ↔ member. */
@Serializable
data class TeamSetRoleRequest(
    @SerialName("p_team_id") val pTeamId: String,
    @SerialName("p_user_id") val pUserId: String,
    @SerialName("p_role") val pRole: String,
)

@Serializable
data class TeamRequestDecideRequest(@SerialName("p_request_id") val pRequestId: String, @SerialName("p_approve") val pApprove: Boolean)

/** `{p_team_id, p_patch}` — team_update(`GroupPatch`) · team_set_my_prefs(`GroupPrefs`). 직렬화기는 `TeamPatchRequest.serializer(<패치>.serializer())`. */
@Serializable
data class TeamPatchRequest<P>(@SerialName("p_team_id") val pTeamId: String, @SerialName("p_patch") val pPatch: P)

/** `team_create` — 서버 기본값: 목표 60 · public · open · 요청 id null. 요청 id 는 두 번 눌림 막기(재시도에 같은 uuid). */
@Serializable
data class TeamCreateRequest(
    @SerialName("p_name") val pName: String,
    @SerialName("p_weekly_goal_hours") val pWeeklyGoalHours: Long? = null,
    @SerialName("p_visibility") val pVisibility: String? = null,
    @SerialName("p_join_policy") val pJoinPolicy: String? = null,
    @SerialName("p_request_id") val pRequestId: String? = null,
)

/** `team_public_list` — 서버 기본값: 찾을 말 null · 30줄 · 처음부터. [pAfter] 는 받은 `next` 그대로(글자든 수든). */
@Serializable
data class TeamPublicListRequest(
    @SerialName("p_query") val pQuery: String? = null,
    @SerialName("p_limit") val pLimit: Long? = null,
    @SerialName("p_after") val pAfter: JsonPrimitive? = null,
)

/** `team_rotate_code` — 만료·횟수 null = 없음(서버 기본값). */
@Serializable
data class TeamRotateCodeRequest(
    @SerialName("p_team_id") val pTeamId: String,
    @SerialName("p_expires_at") val pExpiresAt: String? = null,
    @SerialName("p_max_uses") val pMaxUses: Long? = null,
)

/** `team_megaphone_hide(p_megaphone_id)`(계약 §3-8 · checkcore §4-5 `hideGroupMegaphone`). */
@Serializable
data class TeamMegaphoneHideRequest(@SerialName("p_megaphone_id") val pMegaphoneId: String)
