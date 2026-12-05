// 계약: .claude/feature-survey-1206/server/A05-message-mute-contract.md (판 13 · A05 1:1 대화마다 알림 끄기)
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.models.MessageMuteSetRequest
import com.yehsung.aingcheck.core.wire.models.MessageMuteSetResponse
import com.yehsung.aingcheck.core.wire.models.MessageMutesMineResponse

/** 1:1 알림 끄기 RPC 경로. */
object MessageMuteRPCPaths {
    const val set = "/rest/v1/rpc/message_mute_set"
    const val mine = "/rest/v1/rpc/message_mutes_mine"
}

/** `message_mute_set(p_peer_id, p_muted)` — 함수가 없는 서버(운영 적용 전 404 · PGRST202)면 **null**(종 단추를 숨긴다). 그 밖 오류는 던진다. */
suspend fun SupabaseWorkService.setMessageMute(accessToken: String, peerID: String, muted: Boolean): MessageMuteSetResponse? =
    groupLayerRPC(
        MessageMuteRPCPaths.set, encode(MessageMuteSetRequest.serializer(), MessageMuteSetRequest(peerID, muted)),
        accessToken, MessageMuteSetResponse.serializer(),
    )

/** `message_mutes_mine()` — 내가 끈 상대 전부(쪽 넘기기 없음). 함수가 없으면 null. */
suspend fun SupabaseWorkService.fetchMessageMutes(accessToken: String): MessageMutesMineResponse? =
    groupLayerRPC(MessageMuteRPCPaths.mine, groupLayerEmptyBody(), accessToken, MessageMutesMineResponse.serializer())
