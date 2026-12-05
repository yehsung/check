// 계약: server-contract.md §1-11 avatars(Phase A 본인 폴더 정책 · 켜는 날 옛 `<uid>.jpg` 쓰기 회수) · §3-1 아바타 PATCH · delete_my_account ·
//       §13-2 ◇41 · §13-7(avatar_folder = server_bundle ≥ 6) · 서버 초안 g1_01 "avatar folder owner can *" · g1_06 ③ · storage_purge_candidates
//       (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
// 〔판 10 · WP-09〕 프로필 사진 새 경로 `avatars/<uid 소문자>/<무작위 소문자>.jpg`. 판 9 옛 길(`uploadAvatar` · `removeAvatar` · `deleteAvatarFile` ·
// `deleteAvatarIfAny` — RpcCore)은 **그대로** 두고(요청 골든 · 문이 닫힌 서버), 문(`features.avatar_folder`)이 열린 서버에서만 이 파일의 길을 탄다.
// 고르는 것은 부르는 쪽이다(나 탭 스토어 · 세션 스토어 — 서버 문을 쥔 곳).
package com.yehsung.aingcheck.core.net

import com.yehsung.aingcheck.core.wire.messages.AvatarPath
import com.yehsung.aingcheck.core.wire.models.AvatarUpdateRequest
import com.yehsung.aingcheck.core.wire.models.MeProfileCardRow
import kotlinx.serialization.builtins.ListSerializer

/** 지금 `profiles.avatar_url`(서버 값 — 이 기기 머리 값은 다른 기기가 바꿨을 수 있다). 행이 없거나 비었으면 null. 실패는 던진다. */
suspend fun SupabaseWorkService.fetchMyAvatarURL(accessToken: String, userID: String): String? {
    val data = send("/rest/v1/profiles", "GET", listOf("id" to "eq.$userID", "select" to "avatar_url"), null, accessToken, null)
    return decode(ListSerializer(MeProfileCardRow.serializer()), data).firstOrNull()?.avatarUrl
}

/**
 * 새 경로로 올린다: `POST avatars/<uid 소문자>/<[fileID] 소문자>.jpg`(`image/jpeg` · **x-upsert 없음** — 매번 새 경로라 덮을 것이 없고, 덮기를 켜면
 * 같은 이름을 노린 쓰기를 덮는다) → 지금 avatar_url 을 읽고 → `PATCH profiles{avatar_url: 공개 주소}`(꼬리 `?v=` 없음 — 주소가 매번 새것) →
 * 옛 사진이 **내 폴더**(`<uid>/`) 안이었을 때만 그 파일을 지운다(최선 노력 · 실패는 무시 — 남으면 서버 청소가 하루 뒤 치운다). 옛 `<uid>.jpg` 는
 * 여기서 지우지 않는다(avatar_url 이 폴더로 옮겨 가면 서버 청소가 치운다 — g1_06 ①).
 *
 * [legacyFallbackOn403] = 새 경로 올리기가 403(정책 없음 — 저장소는 HTTP 400 본문 `"statusCode":"403"` 으로도 준다)이면 판 9 옛 길
 * ([uploadAvatar])로 **한 번** 접는다. 부르는 쪽이 legacy 모드에서만 켠다(켜는 날부터는 옛 경로 쓰기가 거둬져 접어도 소용없다). 문이 열렸다는
 * 서버 말(◇41)을 믿는 것이 먼저고, 이것은 그 말이 틀렸을 때의 안전망이다.
 * 반환: profiles 에 적은 사진 주소.
 */
suspend fun SupabaseWorkService.uploadFolderAvatar(
    accessToken: String,
    userID: String,
    imageData: ByteArray,
    fileID: String,
    legacyFallbackOn403: Boolean = false,
): String {
    val objectPath = AvatarPath.folderObjectPath(userID, fileID)
    val r = rawRequest(AvatarPath.objectEndpoint(objectPath), "POST", emptyList(), imageData, AvatarPath.contentType, accessToken, null, emptyMap())
    if (r.statusCode !in 200..299) {
        if (legacyFallbackOn403 && isStorageForbidden(r)) return uploadAvatar(accessToken, userID, imageData)
        throw serviceError(r.statusCode, r.body)
    }
    // 옛 사진 자리는 PATCH 바로 앞의 서버 값에서 뽑는다. 못 읽으면 지우지 않는다(올리기는 성공이다).
    val previous = swiftTryAll { fetchMyAvatarURL(accessToken, userID) }
    val avatarURL = AvatarPath.publicURL(projectURL, objectPath)
    sendNoBody("/rest/v1/profiles", "PATCH", listOf("id" to "eq.$userID"), encode(AvatarUpdateRequest.serializer(), AvatarUpdateRequest(avatarURL)), accessToken, "return=minimal")
    val old = AvatarPath.ownedFolderObject(previous, userID)
    if (old != null && old != objectPath) deleteAvatarObject(accessToken, old)
    return avatarURL
}

/**
 * 새 경로 서버에서 사진 지우기(기본 캐릭터로 되돌리기): 지금 avatar_url 을 읽고(실패하면 던진다 — 어디 있는지 모르면 지웠다고 말할 수 없다) →
 * 그것이 내 폴더 안이면 그 파일 DELETE → 옛 `<uid>.jpg` DELETE(판 9 와 같은 요청 — 남아 있으면 주소를 지어낼 수 있다, SF-04) →
 * `PATCH profiles{avatar_url: null}`(키를 빼지 않는다).
 * 결과: 옛 `<uid>.jpg` **와** (지금 사진이 내 폴더 안이었으면) 그 파일이 **둘 다** 없어졌을 때만 removed(사진이 폴더 밖 · 없음이면 판 9 와 같다 —
 * 옛 파일 결과 하나). 〔검토 고침〕 폴더 파일만 보고 판정하면 옛 `<uid>.jpg` 가 남았는데도(일시 실패) "되돌렸어요"라고 말한다 — 그 파일은 주소를
 * 지어낼 수 있는 얼굴이고(SF-04), 표를 null 로 비운 뒤에는 서버 청소(옛 파일은 avatar_url 이 폴더로 옮겨 갔을 때만 — g1_06 ①)도 치우지 않는다.
 * 없는 옛 파일은 Storage 가 정책보다 먼저 404 not_found 로 답하므로(gone) 켜는 날 뒤(옛 쓰기 정책 거둠)에도 판정을 흐리지 않는다.
 * 내 폴더 밖 파일은 어떤 경우에도 지우지 않는다.
 */
suspend fun SupabaseWorkService.removeFolderAvatar(accessToken: String, userID: String): AvatarRemovalOutcome {
    val current = fetchMyAvatarURL(accessToken, userID)
    val folderObject = AvatarPath.ownedFolderObject(current, userID)
    val folderFile = folderObject?.let { deleteAvatarObject(accessToken, it) }
    val legacyFile = deleteAvatarFile(accessToken, userID)
    sendNoBody("/rest/v1/profiles", "PATCH", listOf("id" to "eq.$userID"), encode(AvatarUpdateRequest.serializer(), AvatarUpdateRequest(null)), accessToken, "return=minimal")
    val allGone = legacyFile == AvatarFileDeletion.gone && (folderFile == null || folderFile == AvatarFileDeletion.gone)
    if (!allGone) return AvatarRemovalOutcome.tableClearedFileLeft
    // 〔판 13 · 아이폰 1.0.23 과 맞춤〕 옛 `<uid>.jpg` 의 '없다'는 공개 주소로 한 번 더 확인한다. 켜는 날(12-01)부터 앱에는 그 파일을 읽거나
    // 지울 정책이 없어 Storage 가 not_found 로 답하지만(정책이 못 보게 해서) 파일은 공개 버킷에 그대로 남는다 — 전에는 이 not_found 를 '없다'로
    // 읽어 "되돌렸어요"라고 말했다(거짓 성공 · 서버 안정화 12-06). 남았으면 남았다고 말한다(다시 눌러도 같은 답).
    return if (legacyFileStillPublic(userID)) AvatarRemovalOutcome.tableClearedFileLeft else AvatarRemovalOutcome.removed
}

/**
 * 옛 `<uid>.jpg` 가 공개 주소로 아직 보이는가(`HEAD /storage/v1/object/public/avatars/<uid>.jpg` · 토큰 없이 — 공개 버킷은 정책 없이 내준다).
 * 2xx = 남았다. 404 · 400(빈 본문 · not_found · `"statusCode":"404"`) = 없다. 확인이 안 되면(전송 실패 · 그 밖 상태) 남았다고 본다 — 모를 때는
 * 사용자에게 덜 위험한 쪽([deleteAvatarFile] 과 같은 원칙). 아이폰 `legacyFileStillPublic`(1.0.23 AvatarFolder.swift)과 같은 판정.
 */
internal suspend fun SupabaseWorkService.legacyFileStillPublic(userID: String): Boolean {
    if (anonKey == null) return true
    val r = try {
        rawRequest("/storage/v1/object/public/${AvatarPath.bucket}/$userID.jpg", "HEAD", emptyList(), null, "application/json", null, null, mapOf("Accept" to "*/*"))
    } catch (e: kotlin.coroutines.cancellation.CancellationException) {
        throw e
    } catch (e: Exception) {
        return true
    }
    if (r.statusCode in 200..299) return true
    if (r.statusCode == 404) return false
    val body = r.body.decodeToString()
    if (r.statusCode == 400 && (body.isEmpty() || body.contains("not_found") || body.contains("\"statusCode\":\"404\""))) return false
    return true
}

/**
 * 계정 삭제 직전 단계(세션 스토어 — 옛 `<uid>.jpg` 선삭제 [deleteAvatarIfAny] 와 **따로** 부르는 최선 노력): 지금 avatar_url 이 내 폴더 안이면
 * 그 파일을 지운다. 서버 함수의 `<uid>/` 폴더 지우기는 운영 Storage 가 SQL 삭제를 막아 매일 청소로 미뤄지므로(g1_06 ③), 얼굴이 공개 주소로
 * 하루 더 보이지 않게 먼저 지운다. 어떤 실패도 던지지 않는다(삭제를 막지 않는다 — 코루틴 취소만 그대로).
 */
suspend fun SupabaseWorkService.deleteFolderAvatarIfAny(accessToken: String, userID: String) {
    val current = swiftTryAll { fetchMyAvatarURL(accessToken, userID) } ?: return
    val objectPath = AvatarPath.ownedFolderObject(current, userID) ?: return
    deleteAvatarObject(accessToken, objectPath)
}

/**
 * Storage DELETE 한 객체(본문 없음). 판정은 옛 [deleteAvatarFile] 과 같다: 2xx · 404 · 본문의 not_found 는 '없다'(gone), 그 밖 · 전송 실패는 left.
 * [objectPath] 는 [AvatarPath.ownedFolderObject] 를 지난 것만 넘긴다(내 폴더 밖을 지우지 않게 — 이 함수는 다시 재지 않는다).
 */
internal suspend fun SupabaseWorkService.deleteAvatarObject(accessToken: String, objectPath: String): AvatarFileDeletion {
    if (anonKey == null) return AvatarFileDeletion.left
    val r = try {
        rawRequest(AvatarPath.objectEndpoint(objectPath), "DELETE", emptyList(), null, "application/json", accessToken, null, emptyMap())
    } catch (e: kotlin.coroutines.cancellation.CancellationException) {
        throw e
    } catch (e: Exception) {
        return AvatarFileDeletion.left
    }
    if (r.statusCode in 200..299 || r.statusCode == 404) return AvatarFileDeletion.gone
    val body = r.body.decodeToString()
    if (body.contains("\"error\":\"not_found\"") || body.contains("\"statusCode\":\"404\"")) return AvatarFileDeletion.gone
    return AvatarFileDeletion.left
}

/** 저장소 정책 거절(403 — 저장소는 HTTP 400 에 본문 `"statusCode":"403"` 으로도 싣는다). */
private fun isStorageForbidden(r: SupabaseWorkService.RawResponse): Boolean =
    r.statusCode == 403 || r.body.decodeToString().contains("\"statusCode\":\"403\"")
