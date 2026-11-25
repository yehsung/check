// 계약: server-contract.md §1-11 avatars · §13-2 ◇41 · §13-7(avatar_folder 는 server_bundle ≥ 6) · 서버 초안 g1_01 "avatar folder owner can *" ·
//       g1_06 storage_purge_candidates('avatars') (g1, 계약서로 먼저 짬 — Swift 골든이 생기면 대조)
// 〔판 10 · WP-09〕 프로필 사진(공개 버킷 `avatars`) 경로 규칙 — 순수. 판 9 옛 경로 `<uid>.jpg` 와 새 경로 `<uid>/<무작위>.jpg` 둘을 다룬다.
package com.yehsung.aingcheck.core.wire.messages

/**
 * 아바타 경로 규칙 한 곳.
 *
 * - 새 경로는 `<uid 소문자>/<무작위 소문자>.jpg`. 서버 정책이 첫 폴더를 `auth.uid()::text`(소문자)와 **글자 그대로** 견주므로 소문자로 만든다.
 *   내리기는 ASCII 만 한다(플랫폼 로캘 · 유니코드 대소문자 규칙을 타지 않게).
 * - 옛 경로는 판 9 와 **같은 바이트**로 둔다(`<uid>.jpg` — 요청 골든 그대로).
 * - 지우기 판정([ownedFolderObject])은 서버 올리기 정책의 이름 모양과 같은 것만 받는다 — 내 폴더 밖 · 경로 거슬러 오르기 · 퍼센트 글자는 모두 null.
 */
object AvatarPath {
    const val bucket: String = "avatars"
    const val contentType: String = PrivateStorage.jpegContentType

    /** 공개 주소에서 버킷 안 경로가 시작하는 표지(서버 청소가 `'/avatars/'` 뒤 · `?`·`#` 앞을 보는 것과 같은 뜻). */
    private const val PUBLIC_MARKER: String = "/storage/v1/object/public/avatars/"

    /** 파일 이름 줄기 최대 글자(서버 정규식 `[A-Za-z0-9][A-Za-z0-9_-]{0,63}`). */
    private const val MAX_STEM: Int = 64

    /** 판 9 옛 경로 `<uid>.jpg`(글자 그대로 — 판 9 요청 바이트를 지킨다). */
    fun legacyObjectPath(userID: String): String = "$userID.jpg"

    /** 새 경로 `<uid 소문자>/<id 소문자>.jpg`. */
    fun folderObjectPath(userID: String, id: String): String = "${asciiLowercase(userID)}/${asciiLowercase(id)}.jpg"

    /** Storage 객체 주소(올리기 · 지우기 — 앞에 프로젝트 주소가 붙는다). */
    fun objectEndpoint(objectPath: String): String = "/storage/v1/object/$bucket/$objectPath"

    /** 공개 주소(profiles.avatar_url 에 싣는 값). */
    fun publicURL(projectURL: String, objectPath: String): String = "$projectURL$PUBLIC_MARKER$objectPath"

    /** avatar_url → 버킷 안 경로(표지 뒤 · `?`·`#` 앞). 표지가 없거나 비면 null. */
    fun objectPath(avatarURL: String?): String? {
        if (avatarURL == null) return null
        val start = avatarURL.indexOf(PUBLIC_MARKER)
        if (start < 0) return null
        val rest = avatarURL.substring(start + PUBLIC_MARKER.length)
        val end = rest.indexOfFirst { it == '?' || it == '#' }
        val path = if (end < 0) rest else rest.substring(0, end)
        return path.ifEmpty { null }
    }

    /**
     * avatar_url 이 **내 폴더**(`<uid 소문자>/`) 안 서버 모양 파일을 가리키면 그 경로, 아니면 null — 지워도 되는 것은 이것뿐이다.
     * 파일 이름은 서버 올리기 정책(`[A-Za-z0-9][A-Za-z0-9_-]{0,63}\.jpg`)과 같은 모양만(아이폰 · 맥이 대문자 uuid 로 올린 것도 받는다).
     */
    fun ownedFolderObject(avatarURL: String?, userID: String): String? {
        val owner = asciiLowercase(userID)
        if (!isSafeOwner(owner)) return null
        val path = objectPath(avatarURL) ?: return null
        val parts = path.split("/")
        if (parts.size != 2 || parts[0] != owner || !isServerFileName(parts[1])) return null
        return path
    }

    /** 서버 올리기 정책의 파일 이름 모양(`[A-Za-z0-9][A-Za-z0-9_-]{0,63}\.jpg`). */
    fun isServerFileName(name: String): Boolean {
        if (!name.endsWith(".jpg")) return false
        val stem = name.substring(0, name.length - 4)
        if (stem.isEmpty() || stem.length > MAX_STEM || !isAsciiAlnum(stem[0])) return false
        return stem.all { isAsciiAlnum(it) || it == '_' || it == '-' }
    }

    /** ASCII 대문자만 소문자로(그 밖 글자는 그대로). */
    fun asciiLowercase(text: String): String = buildString(text.length) {
        for (c in text) append(if (c in 'A'..'Z') (c.code + 32).toChar() else c)
    }

    /** 폴더 이름으로 쓸 수 있는 내 uid(소문자 · 숫자 · `-` 만, 비지 않음). */
    private fun isSafeOwner(owner: String): Boolean = owner.isNotEmpty() && owner.all { it in 'a'..'z' || it in '0'..'9' || it == '-' }

    private fun isAsciiAlnum(c: Char): Boolean = c in 'a'..'z' || c in 'A'..'Z' || c in '0'..'9'
}
