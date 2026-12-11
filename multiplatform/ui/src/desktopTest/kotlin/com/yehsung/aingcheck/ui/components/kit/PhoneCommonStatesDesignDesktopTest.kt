// 〔새 디자인 4단계 · §10 공통 상태 — 아이폰 549ddeb2e · f9d3e0225〕 폰 새 모양.
//  ① 스냅숏(어두움 · 밝음): 토스트 넷(할 일 되돌리기 · 1:1 알림 끄기 실패 · 1:1 반응 안내 · 그룹 끝남 안내 — 옛 검은 알약 · 반전색 알약 · 유리 알약 → 공용 Toast)
//     · 빈 화면 둘(순위 빈 목록 — 폰 EmptyCard · 그룹 찾기 빈 목록 — 카드 밖 가운데 기호 + 한 줄). 기준선 = 글 한 줄만 다름.
//  ② 확인 시트(C20): 아래 시트는 팝업이라 골든 대신 의미 + 검토용 사본(build/aingcheck-snapshots/desktop/phone-confirm-sheet-*.png)을 남긴다.
package com.yehsung.aingcheck.ui.components.kit

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.toAwtImage
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.runDesktopComposeUiTest
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.groups.GroupListText
import com.yehsung.aingcheck.core.stores.messages.MessageMuteText
import com.yehsung.aingcheck.core.stores.now.NowText
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.ui.components.DesktopSnapshots
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.rankings.EmptyCard
import com.yehsung.aingcheck.ui.screens.rankings.RankingsEmptyCardState
import com.yehsung.aingcheck.ui.shop.W4cDesktopSnapshots
import com.yehsung.aingcheck.ui.theme.AingTheme
import java.io.File
import javax.imageio.ImageIO
import kotlin.test.BeforeTest
import kotlin.test.Test

@OptIn(ExperimentalTestApi::class)
class PhoneCommonStatesDesignDesktopTest {
    @BeforeTest
    fun headless() {
        System.setProperty("java.awt.headless", "true")
    }

    private fun frame(dark: Boolean, h: Int, content: @Composable () -> Unit): @Composable () -> Unit =
        W4cDesktopSnapshots.frame(dark, W, h) { CompositionLocalProvider(LocalPhoneDesign provides true) { content() } }

    @Composable
    private fun Toasts(departure: String) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Toast(NowText.todoDeleted, icon = AppIcon.Delete, actionLabel = NowText.todoUndo, onAction = {})
            Toast(MessageMuteText.failed, icon = AppIcon.ErrorFill, iconTint = AingTheme.colors.danger)
            Toast(MessageMuteText.mutedNotice)
            Toast(departure)
        }
    }

    @Composable
    private fun Empties(rankings: String) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
            EmptyCard(RankingsEmptyCardState(rankings, showsRetry = false, isLoading = false)) {}
            EmptyState(GroupListText.discoverEmpty, icon = AppIcon.Search)
        }
    }

    private fun toasts(dark: Boolean) = W4cDesktopSnapshots.check(
        "components", "phone-common-toasts-${if (dark) "dark" else "light"}", W, TOAST_H,
        frame(dark, TOAST_H) { Toasts("주말 스터디 그룹이 끝났어요") },
        frame(dark, TOAST_H) { Toasts("주말 스터디 그룹에서 나왔어요") },
    )

    private fun empties(dark: Boolean) = W4cDesktopSnapshots.check(
        "components", "phone-common-empty-${if (dark) "dark" else "light"}", W, EMPTY_H,
        frame(dark, EMPTY_H) { Empties("이번 주 기록이 아직 없어요") },
        frame(dark, EMPTY_H) { Empties("지난주 기록이 없어요") },
    )

    @Test fun toastsDark() = toasts(dark = true)
    @Test fun toastsLight() = toasts(dark = false)
    @Test fun emptiesDark() = empties(dark = true)
    @Test fun emptiesLight() = empties(dark = false)

    /** 확인 시트 한 벌(로그아웃 예): 제목 · 설명 · 빨강 확인 · 회색 취소. 검토용 사본을 남긴다(팝업이라 골든 비교는 하지 않는다). */
    // 창은 폰 폭(390) × 2배 밀도 — 아래 시트(팝업)는 창 크기를 따른다.
    private fun sheet(dark: Boolean) = runDesktopComposeUiTest(W * 2, 844 * 2) {
        setContent {
            CompositionLocalProvider(LocalDensity provides Density(2f)) {
                frame(dark, 844) {
                    ConfirmSheet(title = MeText.signOutConfirmTitle, message = MeText.signOutConfirmMessage, confirmText = MeText.signOut, onConfirm = {}, onDismiss = {})
                }()
            }
        }
        waitForIdle()
        onNodeWithTag(ConfirmSheetTags.TITLE).assertExistsCompat()
        onNodeWithTag(ConfirmSheetTags.MESSAGE).assertExistsCompat()
        onNodeWithText(MeText.signOut).assertExistsCompat()
        onNodeWithTag(ConfirmSheetTags.CANCEL).assertExistsCompat()
        val image = onNodeWithTag(ConfirmSheetTags.SHEET).captureToImage().toAwtImage()
        ImageIO.write(image, "png", File(DesktopSnapshots.outDir(), "phone-confirm-sheet-${if (dark) "dark" else "light"}.png"))
    }

    private fun androidx.compose.ui.test.SemanticsNodeInteraction.assertExistsCompat() { assertExists() }

    @Test fun confirmSheetDark() = sheet(dark = true)
    @Test fun confirmSheetLight() = sheet(dark = false)

    companion object {
        const val W = 390
        const val TOAST_H = 330
        const val EMPTY_H = 420
    }
}
