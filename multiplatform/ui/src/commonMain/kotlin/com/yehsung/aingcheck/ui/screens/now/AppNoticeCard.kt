// 계약: server-contract.md §3-12 · §13-7(app_notice_feed) · NT-03 · WBS WP-17 '공지 카드' · 가정 A-09 · layout-B.md(칩 아래 운영자 공지 한 장 · 닫기 ×)
//
// 〔판 10 · WP-17〕 지금 탭 맨 위 운영자 공지 한 장: 확성기 기호 · 제목 · 본문(4줄까지) · [링크](서버가 주면 — 브라우저로 연다) · 닫기(X, 누름 영역 44dp).
// 그릴 값은 스토어 판정(AppNoticeStore.visibleNotice — 닫은 id · 내 그룹 거르기)만 읽는다. 맥 공지 카드와 같은 '읽고 닫는 안내'라 채운 단추를 쓰지 않는다.
package com.yehsung.aingcheck.ui.screens.now

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.stores.notice.AppNoticeCard
import com.yehsung.aingcheck.core.stores.notice.AppNoticeRules
import com.yehsung.aingcheck.core.stores.notice.AppNoticeStore
import com.yehsung.aingcheck.core.stores.notice.AppNoticeText
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.messages.ChatBubbleMarkdown
import com.yehsung.aingcheck.ui.screens.session.kit.AingButton
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonKind
import com.yehsung.aingcheck.ui.screens.session.kit.AingButtonSize
import com.yehsung.aingcheck.ui.screens.session.kit.noticeLineBreak
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

object AppNoticeTags {
    const val CARD = "now-app-notice"
    const val LINK = "now-app-notice-link"
    const val DISMISS = "now-app-notice-dismiss"
}

/** 본문 줄 상한(서버 문구가 길어도 지금 탭 첫 화면을 밀어내지 않게 — 맥 공지 카드 3줄보다 한 줄 넉넉히: 폰 폭이 좁다). */
const val APP_NOTICE_BODY_LINES = 4

/**
 * 스토어가 고른 한 장을 그린다(없으면 아무것도 안 그린다). [myGroupIDs] 는 세션 프로필의 내 그룹(모르면 null — 그룹 대상 공지는 그리지 않는다).
 * 지금 탭이 한 줄로 단다(NowScreen).
 */
@Composable
fun AppNoticeSlot(store: AppNoticeStore?, myGroupIDs: Set<String>?, modifier: Modifier = Modifier) {
    val card = store?.visibleNotice(myGroupIDs) ?: return
    AppNoticeCardView(card, onDismiss = { store.dismiss(card.id) }, modifier = modifier)
}

/** 공지 한 장(값만 받는다 — 시험 · 미리보기가 바로 그린다). 링크는 [LocalUriHandler] 로 연다(http(s) 만 — 스토어가 걸렀다). */
@Composable
fun AppNoticeCardView(card: AppNoticeCard, onDismiss: () -> Unit, modifier: Modifier = Modifier) {
    val colors = AingTheme.colors
    val uri = LocalUriHandler.current
    Row(
        modifier.fillMaxWidth().background(colors.surface, RoundedCornerShape(AingDimens.groupRadius)).testTag(AppNoticeTags.CARD)
            .padding(start = 16.dp, top = 4.dp, bottom = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.Top,
    ) {
        AingIcon(sf("megaphone", AppIcon.Campaign), null, size = 18.dp, tint = colors.accent, modifier = Modifier.padding(top = 13.dp))
        Column(Modifier.weight(1f).padding(top = 10.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Column(
                Modifier.semantics(mergeDescendants = true) {
                    contentDescription = AppNoticeText.accessibilityHeading + ", " + card.title + ", " + card.body
                },
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                // 안드로이드는 어절 단위로 꺾는다(안내 줄과 같은 규칙 — 음절 사이에서 꺾이면 "여 / 러"가 된다). 데스크톱은 그대로다.
                Text(
                    card.title, style = MaterialTheme.typography.bodyLarge.copy(fontWeight = FontWeight.SemiBold).noticeLineBreak(), color = colors.label,
                    maxLines = 2, overflow = TextOverflow.Ellipsis,
                )
                Text(
                    card.body, style = MaterialTheme.typography.bodyMedium.noticeLineBreak(), color = colors.label2,
                    maxLines = APP_NOTICE_BODY_LINES, overflow = TextOverflow.Ellipsis,
                )
            }
            // 링크 단추는 본문 아래에 따로 둔다 — 제목 줄에 두면 좁은 폭에서 제목이 먼저 잘린다. 톡백이 글과 단추에 따로 닿는다.
            card.linkURL?.let { link ->
                AingButton(
                    // 〔WP-17 검토〕 채팅 링크와 같은 문으로 연다(여는 자리에서 한 번 더 — http(s) · 사용자 정보 없음 · 호스트 % 없음).
                    AppNoticeRules.linkTitle(card), { ChatBubbleMarkdown.follow(link) { runCatching { uri.openUri(it) } } },
                    Modifier.padding(top = 4.dp).testTag(AppNoticeTags.LINK), kind = AingButtonKind.Tinted, size = AingButtonSize.Sm,
                )
            }
        }
        Box(
            Modifier.size(44.dp).clickable(role = Role.Button, onClick = onDismiss)
                .semantics { contentDescription = AppNoticeText.dismiss }.testTag(AppNoticeTags.DISMISS),
            contentAlignment = Alignment.Center,
        ) {
            AingIcon(sf("xmark", AppIcon.Close), null, size = 16.dp, tint = colors.label2)
        }
    }
}
