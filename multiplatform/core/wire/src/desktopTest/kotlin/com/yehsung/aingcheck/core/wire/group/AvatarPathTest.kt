// 계약: server-contract.md §1-11 avatars · 서버 초안 g1_01 "avatar folder owner can upload"(이름 정규식) · g1_06 storage_purge_candidates(주소 → 경로) (g1)
// 〔판 10 · WP-09〕 아바타 경로 규칙(순수): 새 경로 소문자 · 옛 경로 바이트 그대로 · 주소에서 경로 뽑기 · '내 폴더 안'만 지우기 판정.
package com.yehsung.aingcheck.core.wire.group

import com.yehsung.aingcheck.core.wire.messages.AvatarPath
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class AvatarPathTest {
    private val me = "aa000000-0000-4000-8000-0000000000a1"
    private val file = "abcdef12-0000-4000-8000-000000000000"
    private val base = "https://golden.invalid/storage/v1/object/public/avatars/"

    // 없으면: 대문자 uid · uuid(Swift `uuidString` · 기기 id)로 올려 서버 정책(`auth.uid()::text` 글자 비교)에 403.
    @Test
    fun folderPathIsAsciiLowercased(): Unit {
        assertEquals("$me/$file.jpg", AvatarPath.folderObjectPath(me.uppercase(), file.uppercase()))
        assertEquals("/storage/v1/object/avatars/$me/$file.jpg", AvatarPath.objectEndpoint(AvatarPath.folderObjectPath(me, file)))
        assertEquals("$base$me/$file.jpg", AvatarPath.publicURL("https://golden.invalid", "$me/$file.jpg"))
        // ASCII 만 내린다(로캘 · 유니코드 규칙을 타지 않는다 — 터키어 İ 는 그대로).
        assertEquals("aİb", AvatarPath.asciiLowercase("AİB"))
        assertEquals("image/jpeg", AvatarPath.contentType)
    }

    // 없으면: 옛 길 바이트가 바뀌어 판 9 요청 골든 · 세션 골든 delete-account-order 가 빨갛다.
    @Test
    fun legacyPathKeepsPan9Bytes(): Unit {
        assertEquals("User-1.jpg", AvatarPath.legacyObjectPath("User-1"))
        assertEquals("/storage/v1/object/avatars/user-1.jpg", AvatarPath.objectEndpoint(AvatarPath.legacyObjectPath("user-1")))
    }

    @Test
    fun objectPathComesAfterThePublicMarkerAndBeforeQueryOrFragment(): Unit {
        assertEquals("$me.jpg", AvatarPath.objectPath("$base$me.jpg?v=1789621500000-ABCDEF12"))
        assertEquals("$me/$file.jpg", AvatarPath.objectPath("$base$me/$file.jpg#x"))
        assertEquals("$me/$file.jpg", AvatarPath.objectPath("$base$me/$file.jpg"))
        assertNull(AvatarPath.objectPath(null))
        assertNull(AvatarPath.objectPath("https://example.com/me.jpg"), "표지 없는 주소")
        assertNull(AvatarPath.objectPath("$base?v=1"), "빈 경로")
    }

    // 없으면: 남의 폴더 · 옛 경로 · 거슬러 오르는 경로를 지워 다른 사람 사진이나 지금 쓰는 사진을 날린다.
    @Test
    fun onlyObjectsInsideMyFolderAreDeletable(): Unit {
        assertEquals("$me/$file.jpg", AvatarPath.ownedFolderObject("$base$me/$file.jpg", me))
        assertEquals("$me/$file.jpg", AvatarPath.ownedFolderObject("$base$me/$file.jpg", me.uppercase()), "내 uid 글자 크기는 접어 견준다")
        // 아이폰 · 맥이 대문자 uuid 로 올린 이름도 서버 정책 모양이라 내 것이다.
        assertEquals("$me/${file.uppercase()}.jpg", AvatarPath.ownedFolderObject("$base$me/${file.uppercase()}.jpg?v=1", me))

        val other = "bb000000-0000-4000-8000-0000000000b2"
        val refused = listOf(
            "$base$other/$file.jpg" to "남의 폴더",
            "$base$me.jpg?v=1" to "옛 경로(폴더 밖)",
            "$base${me.uppercase()}/$file.jpg" to "대문자 폴더(서버 정책이 못 지운다)",
            "$base$me/../$other/$file.jpg" to "거슬러 오르기",
            "$base$me/x/$file.jpg" to "폴더 둘",
            "$base$me/%2e%2e.jpg" to "퍼센트 글자",
            "$base$me/.jpg" to "빈 줄기",
            "$base$me/_a.jpg" to "첫 글자가 영숫자가 아님",
            "$base$me/$file.png" to "jpg 아님",
            "$base$me/${"a".repeat(65)}.jpg" to "줄기 64자 넘음",
            "$base$me/" to "파일 없음",
            "https://example.com/me.jpg" to "남의 주소",
        )
        for ((url, why) in refused) assertNull(AvatarPath.ownedFolderObject(url, me), why)
        assertEquals("$me/${"a".repeat(64)}.jpg", AvatarPath.ownedFolderObject("$base$me/${"a".repeat(64)}.jpg", me), "줄기 64자까지")
        assertNull(AvatarPath.ownedFolderObject("$base$me/$file.jpg", ""), "내 uid 를 모르면 아무것도")
        assertNull(AvatarPath.ownedFolderObject("$base../$file.jpg", ".."), "uid 가 폴더 글자가 아니면 아무것도")
        assertNull(AvatarPath.ownedFolderObject(null, me))
    }
}
