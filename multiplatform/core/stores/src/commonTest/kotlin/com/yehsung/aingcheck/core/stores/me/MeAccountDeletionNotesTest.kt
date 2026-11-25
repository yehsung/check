// 계약: server-contract.md §3-1 delete_my_account(그룹장 자동 승계 · 혼자인 그룹 해산 · 보낸 메시지 한 달 — GR-11 · MV-06) · §13-1 #4·5 (g1)
// 〔판 10 · WP-09〕 계정 삭제 안내 글이 모드마다 맞는지 · 소셜 재인증 갈래의 문구 자리.
package com.yehsung.aingcheck.core.stores.me

import com.yehsung.aingcheck.core.session.AccountDeletionFailure
import kotlin.test.Test
import kotlin.test.assertEquals

class MeAccountDeletionNotesTest {
    // 없으면: 그룹장 승계 · 해산 · 메시지 한 달 안내 없이 group 사람이 지운다 · legacy 화면이 판 9 와 달라진다.
    @Test
    fun deletionNotesFollowTheMode(): Unit {
        assertEquals(listOf("보낸 제보는 작성자 없이 내용만 남아요."), MeText.deleteAccountNotes(isGroupMode = false), "legacy = 판 9 그대로")
        assertEquals(
            listOf("그룹장이면 가장 먼저 든 부그룹장에게 넘어가요 · 혼자인 그룹은 해산돼요 · 보낸 메시지는 상대에게 한 달 남아요", "보낸 제보는 작성자 없이 내용만 남아요."),
            MeText.deleteAccountNotes(isGroupMode = true),
        )
        assertEquals("구글·애플로 가입한 계정이에요 · 가입한 계정으로 다시 로그인하면 지워져요", MeText.deleteAccountFailure(AccountDeletionFailure.SocialReauthRequired))
    }
}
