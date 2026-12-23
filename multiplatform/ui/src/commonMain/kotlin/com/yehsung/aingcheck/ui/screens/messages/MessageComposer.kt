// 원본: Sources/CheckMobileKit/Messages/MessagesComposerView.swift @ 3bd04bd
//
// 입력줄(시안 B 04): 전송 실패 안내 한 줄 · 180자부터 카운터 · 여러 줄 입력칸(최대 5줄까지 자라고 그 뒤 스크롤) 안 오른쪽 [보내기] ·
// 캡슐 왼쪽 바깥 이모티콘 단추.
//
// INV-MessagesComposerView-ee560ff3 이식: 한글 조합 중에는 보내지 않는다 — [보내기]는 ComposerInputRules.sendPlan(코어 sendAction)이 정한다.
//   조합 중이면 조합 영역을 확정 글로 치고(commitThenSend) 그 글로 다시 판정해 보낸 뒤, 입력칸을 프로그램 편집으로 비운다 — 그 편집이 조합을
//   끝내고 IME 를 다시 시작해 비운 칸에 조합 글자가 되살아나지 않는다(E§8.2 ②③). 스토어 sendDraft(isComposing) 가 이중으로 막는다.
//   IME 재생 시험(androidApp androidTest ImeReplayDeviceTest · Gboard 녹화)이 "보낸 글 = 기대 · 비운 뒤 빈칸 · 예외 0"을 기기에서 잰다.
// INV-MessagesComposerView-db024955 이식: 줄바꿈은 키보드의 return(엔터)이다 — 키보드 동작에 보내기를 걸지 않는다(onKeyboardAction 없음). 보내기는 단추 하나.
package com.yehsung.aingcheck.ui.screens.messages

import androidx.compose.runtime.remember
import androidx.compose.ui.focus.focusRequester
import com.yehsung.aingcheck.core.stores.messages.canSendPhoto
import com.yehsung.aingcheck.core.stores.messages.showsPhotoButton
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.foundation.layout.offset
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.dp
import com.yehsung.aingcheck.core.rules.text.AingSticker
import com.yehsung.aingcheck.core.rules.text.AingStickerText
import com.yehsung.aingcheck.core.stores.messages.MessagesComposerRules
import com.yehsung.aingcheck.core.stores.messages.MessagesStore
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.kit.AingTextInput
import com.yehsung.aingcheck.ui.screens.session.kit.InlineNotice
import com.yehsung.aingcheck.ui.screens.session.kit.NoticeKind
import com.yehsung.aingcheck.ui.screens.session.kit.StickerArt
import com.yehsung.aingcheck.ui.screens.session.kit.StickerArtState
import com.yehsung.aingcheck.ui.screens.session.kit.hairlineBorder
import com.yehsung.aingcheck.ui.screens.session.kit.isComposing
import com.yehsung.aingcheck.ui.screens.session.kit.rememberStickerArt
import com.yehsung.aingcheck.ui.screens.session.kit.sf
import com.yehsung.aingcheck.ui.components.kit.liquidGlass
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme

/**
 * 대화 입력줄. [state] 를 바깥이 쥐면(계측 시험 · 미리보기) 그것을 쓰고, 아니면 상대마다 하나를 만든다(프로세스 죽음 뒤에도 남는다).
 * [onStickerSheet] 는 이모티콘 시트를 연다(시트는 대화 화면이 그린다).
 */
@Composable
fun MessageComposer(
    store: MessagesStore,
    peerID: String,
    modifier: Modifier = Modifier,
    onStickerSheet: () -> Unit,
    state: TextFieldState = rememberSaveable(peerID, saver = TextFieldState.Saver) { TextFieldState(store.draft(peerID)) },
    /** 시스템 사진 고르기를 여는 곳(판 9 — Android 껍데기가 넣는다 · Windows v1 은 null → [사진] 버튼 없음). */
    onPickPhoto: (() -> Unit)? = null,
    /**
     * 〔새 디자인 3단계 · C22 — 아이폰 96a50e02〕 폰 칸 = surface + 1 stroke · 모서리 18(옛 22 캡슐) · 넘치면 테 danger · 사진 기호 22 label2.
     * 거짓이면 옛 그림 그대로(Windows). 보내기 · 되돌리기 · 글자 수 판정은 같다.
     */
    isPhone: Boolean = false,
    /**
     * 〔판 18 · 'A 맑은 유리' #d_RpQeZ6JCynLY〕 떠 있는 유리 입력 줄(아이폰 MessagesComposerView 1번): 바닥 바탕 띠 없음 — 대화가 밑으로 비쳐 흐른다(부르는 쪽이
     * 목록 위에 겹쳐 놓고 목록 아래 여백을 이 줄 높이만큼 준다). 한 알약(모서리 26 · 안쪽 좌우 4 · 위아래 2) 안에 [사진(+) | 입력칸 | 아잉이 | 보내기].
     * 입력칸 자체의 바탕 · 테는 없다(알약이 곧 입력칸) · 넘치면 알약 테가 danger · 답장 띠는 알약 **안** 위쪽. 거짓이면 판 17 그림 그대로.
     */
    glass: Boolean = false,
) {
    val colors = AingTheme.colors
    // 칸 ↔ 스토어 초안(상대별 · 대화를 나갔다 와도 남는다). 조합 중에는 바깥 값으로 덮지 않는다(FieldStoreSync).
    val sync = rememberFieldStoreSync(peerID)
    BindFieldToStore(state, sync, read = { store.draft(peerID) }, write = { store.setDraft(it, peerID) })

    val text = state.text.toString()
    val composing = state.isComposing
    val counter = MessagesComposerRules.counterText(text)
    val overflowing = ComposerInputRules.isOverflowing(text)
    // 집중(판 7 — 스토어 focusBlock 한 규칙): [보내기]를 끄고 입력칸 위 사유 줄을 늘 세운다. 게이트가 꺼진 조립(Windows)은 언제나 null.
    val focus = store.focusBlock(peerID)
    // 〔판 10 · WP-11〕 막힘 사유(정지 · 탈퇴 · 같은 그룹 아님 — 스토어 sendBlock 한 규칙): 입력칸 · 이모티콘 · 사진 · [보내기]를 함께 끄고 사유 한 줄을 늘 세운다.
    //   서버 문(정지)이 바뀌면 다시 그린다(서버 문은 StateFlow 다).
    store.context.serverGate.stateFlow.collectAsState().value
    val block = store.sendBlock(peerID)
    val sendEnabled = ComposerInputRules.sendEnabled(composing, store.canSend(peerID) || isSendableField(text), store.isSending, focusBlocked = focus != null,
        sendBlocked = block != null)
    val looksEnabled = ComposerInputRules.sendLooksEnabled(store.isSending, sendEnabled)
    val metrics = MessagesComposerRules.sendButtonMetrics(MessagesComposerRules.minimumTouchTarget)
    // 〔판 16 다음 · 답장〕 띠(문이 열렸을 때만) — [답장]을 누르면 입력칸에 커서를 두고 키보드를 올린다.
    val reply = store.replyDraft(peerID)
    val fieldFocus = remember { androidx.compose.ui.focus.FocusRequester() }
    val keyboard = androidx.compose.ui.platform.LocalSoftwareKeyboardController.current
    androidx.compose.runtime.LaunchedEffect(reply?.messageID) {
        if (reply != null && block == null) {
            runCatching { fieldFocus.requestFocus() }
            keyboard?.show()
        }
    }

    fun send() {
        val current = state.text.toString()
        when (val plan = ComposerInputRules.sendPlan(current, state.isComposing, store.isSending)) {
            ComposerInputRules.SendPlan.None -> Unit
            is ComposerInputRules.SendPlan.Send, is ComposerInputRules.SendPlan.CommitThenSend -> {
                val committed = if (plan is ComposerInputRules.SendPlan.Send) plan.text else (plan as ComposerInputRules.SendPlan.CommitThenSend).text
                // 확정 글을 스토어에 먼저 싣고(입력칸 → 스토어 흐름은 한 박자 늦다) 확정된 것으로 보낸다.
                store.setDraft(committed, peerID)
                if (store.sendDraft(peerID, isComposing = false)) {
                    // 보낸 글은 스토어가 넘겨받았다 — 메아리 기준을 비운 칸으로 옮겨, 실패 때 스토어가 되돌린 글이 입력칸에 서게 한다.
                    sync.handedOver("")
                    state.clearText()
                }
            }
        }
    }

    // 입력칸 · 보내기 — 판 17 줄과 유리 알약이 같은 것을 쓴다(동작 · 표식 · 판정 하나).
    // [outer] = 줄 안 자리(weight) · [start] = 글 시작 안쪽. 높이 44 는 안쪽 여백을 품는다(판 17 과 같은 차례 — heightIn 다음 padding).
    val field: @Composable (Modifier, androidx.compose.ui.unit.Dp) -> Unit = { outer, start ->
        AingTextInput(
            state = state,
            placeholder = MessagesComposerRules.placeholder,
            modifier = outer.heightIn(min = 44.dp).padding(start = start, top = 11.dp, bottom = 11.dp, end = 4.dp).focusRequester(fieldFocus),
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            lineLimits = TextFieldLineLimits.MultiLine(minHeightInLines = 1, maxHeightInLines = 5),
            // 〔판 10 · WP-11〕 읽기만 · 정지면 입력칸을 끈다(초안은 그대로 남는다).
            enabled = block == null,
            tag = MessagesTags.COMPOSER_FIELD,
        )
    }
    val sendButton: @Composable () -> Unit = {
        Box(
            Modifier
                .size(metrics.diameter.dp)
                .clickable(enabled = sendEnabled, role = Role.Button, onClick = ::send)
                .semantics { contentDescription = if (store.isSending) "보내는 중" else "보내기" }
                .testTag(MessagesTags.SEND),
            contentAlignment = Alignment.Center,
        ) {
            Box(
                Modifier.size(metrics.visibleDiameter.dp).background(if (looksEnabled) colors.accentFill else colors.fill, CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                if (store.isSending) {
                    CircularProgressIndicator(Modifier.size(14.dp), color = colors.onAccentFill, strokeWidth = 2.dp)
                } else {
                    AingIcon(sf("arrow.up", AppIcon.ArrowUpward), null, size = metrics.visibleGlyphSize.dp,
                        tint = if (looksEnabled) colors.onAccentFill else colors.label3)
                }
            }
        }
    }

    Column(
        modifier
            .fillMaxWidth()
            .then(if (glass) Modifier else Modifier.background(colors.background))
            .padding(horizontal = AingDimens.sideMargin)
            .padding(top = 6.dp, bottom = 8.dp),
        horizontalAlignment = Alignment.End,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        // 〔답장〕 띠는 입력칸 바로 위 · 안내 줄보다 위(그림 reply-strip-*).
        if (reply != null && !glass) ChatReplyStrip(reply, onCancel = { store.cancelReply(peerID) })
        // 입력칸 위 한 줄(판 7 · iOS 1.0.17): 집중 사유가 **먼저이고 늘 뜬다**(누르기 전에 [보내기]가 흐린 까닭을 말한다) — 없으면 지난 전송 결과.
        // 한 줄만 그린다(MessagesComposerRules.noticeLine) — 두 줄이면 입력줄이 자라 마지막 말풍선을 덮는다.
        // 〔판 10 · WP-17〕 막는 것이 내 집중이고 이 폰에서 끌 수 있으면 그 자리에 '집중을 끄면 보낼 수 있어요 [끄기]'(스토어 판정 하나 — 막힘 사유가 먼저).
        if (store.showsFocusOffAction(peerID)) {
            MessagesFocusOffRow(store)
        } else {
            MessagesComposerRules.noticeLine(block, focus, store.sendNotices[peerID])?.let {
                InlineNotice(it, NoticeKind.Warning, Modifier.testTag(MessagesTags.SEND_NOTICE))
            }
        }
        if (counter != null) {
            Text(
                counter,
                style = MaterialTheme.typography.labelSmall,
                color = if (overflowing) colors.danger else colors.label2,
                modifier = Modifier.padding(end = 8.dp).testTag(MessagesTags.COUNTER)
                    .semantics { contentDescription = counter.replace("/", "자 중 ") + "자" },
            )
        }
        if (glass) {
            val showsPhoto = onPickPhoto != null && store.showsPhotoButton(peerID)
            Column(
                Modifier
                    .fillMaxWidth()
                    .liquidGlass(RoundedCornerShape(GLASS_PILL_RADIUS), edge = if (overflowing) colors.danger else null, dense = true)
                    .padding(horizontal = 4.dp, vertical = 2.dp)
                    .testTag(MessagesTags.COMPOSER_PILL),
            ) {
                if (reply != null) ChatReplyStrip(reply, onCancel = { store.cancelReply(peerID) }, Modifier.padding(start = 8.dp, top = 6.dp))
                Row(verticalAlignment = Alignment.Bottom) {
                    if (showsPhoto && onPickPhoto != null) PhotoButton(store, peerID, onPickPhoto, isPhone = true, glass = true)
                    field(Modifier.weight(1f), if (showsPhoto) 0.dp else 14.dp)
                    StickerButton(onStickerSheet, enabled = block == null)
                    sendButton()
                }
            }
            return@Column
        }
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            // 〔판 14 출시 전 R06 · SCREENS §3 C22 '앞 부속 둘(사진 · 아잉이)'〕 폰은 [사진] 다음 [아잉이](아이폰과 같은 차례). Windows 는 옛 차례 그대로.
            if (!isPhone) StickerButton(onStickerSheet, enabled = block == null)
            // [사진](판 9 · 아이폰 1.0.19) — 시스템 사진 고르기(권한 창 없음). 문이 닫힌 세션엔 서지 않는다(다음 대화 열기에 다시).
            if (onPickPhoto != null && store.showsPhotoButton(peerID)) PhotoButton(store, peerID, onPickPhoto, isPhone)
            if (isPhone) StickerButton(onStickerSheet, enabled = block == null)
            val radius = if (isPhone) AingDimens.radiusBand else (MessagesComposerRules.minimumTouchTarget / 2).dp
            val shape = RoundedCornerShape(radius)
            Row(
                Modifier
                    .weight(1f)
                    .background(colors.surface, shape)
                    .then(
                        if (isPhone) Modifier.hairlineBorder(if (overflowing) colors.danger else colors.stroke, radius, 1.dp)
                        else Modifier.hairlineBorder(if (overflowing) colors.danger else colors.separator, radius, if (overflowing) 1.dp else AingDimens.hairline),
                    ),
                verticalAlignment = Alignment.Bottom,
            ) {
                field(Modifier.weight(1f), 16.dp)
                sendButton()
            }
        }
    }
}

/** 〔판 18 · 맑은 유리〕 입력 알약 모서리(아이폰 RoundedRectangle(cornerRadius: 26)). */
internal val GLASS_PILL_RADIUS = 26.dp

/**
 * 〔12-23 대표 "+버튼이랑 메세지 입력 시작 부분이랑 간격이 너무 넓잖아"〕 유리 알약 안 '+' 자리(1:1 · 그룹 한 벌).
 * 보이는 '+' 획 끝에서 글까지 14(아이폰과 같은 값 · 전에는 18.5). '+' 그림은 그 자리 그대로 두고 글만 당긴다.
 * 누르는 자리는 알약 왼쪽 끝부터 글 바로 앞까지 45.5 × 44(전에는 44) — 글칸과 겹치지 않아 첫 글자를 누르면 글칸이 받는다.
 */
internal fun Modifier.glassPlusSlot(): Modifier = this
    .layout { measurable, _ ->
        val p = measurable.measure(androidx.compose.ui.unit.Constraints.fixed(45.5.dp.roundToPx(), 44.dp.roundToPx()))
        layout(41.5.dp.roundToPx(), p.height) { p.place(-4.dp.roundToPx(), 0) }
    }

/** '+' 그림 가운데는 전과 같은 자리(알약 왼쪽 끝에서 26). */
internal val GLASS_PLUS_ICON_SHIFT = 3.dp

/** 스토어 초안이 한 박자 늦을 때(방금 친 글) 단추가 꺼져 보이지 않게 — 입력칸 글로도 판정한다(같은 MessageBody 판정). */
private fun isSendableField(text: String): Boolean =
    com.yehsung.aingcheck.core.rules.text.MessageBody.validate(text) is com.yehsung.aingcheck.core.rules.text.MessageBodyValidation.ok

/**
 * 입력칸 왼쪽 바깥의 이모티콘 단추. 누르면 고르는 **시트**가 뜬다.
 * INV-MessagesComposerView-f4a8e522 이식: 시트를 고른 까닭 — 맥 인라인 그리드는 좁은 화면 × 전송 왕복에서 닫을 길이 0 이 됐다. 폰 시트는 아래로
 *   밀어 닫기가 구조적으로 살아 있고 머리의 ✕ 가 명시적 출구다(MessagesStickerSheet).
 * INV-MessagesComposerView-1f534abe 이식: 보내는 중에도 이 단추를 끄지 않는다 — 끄면 왜 못 보내는지 말할 자리가 없어진다(시트가 까닭 한 줄을 세운다).
 * 그림은 아잉이 기쁨이고 못 읽으면 얼굴 기호다(빈 자리를 만들지 않는다).
 */
@Composable
internal fun StickerButton(onClick: () -> Unit, enabled: Boolean = true, tag: String = MessagesTags.STICKER_BUTTON) {
    val colors = AingTheme.colors
    val state = rememberStickerArt()
    val metrics = MessagesComposerRules.sendButtonMetrics(MessagesComposerRules.minimumTouchTarget)
    Box(
        Modifier
            .size(metrics.diameter.dp)
            // 〔판 10 · WP-11〕 막힘 사유가 있으면 끈다(보내는 중에는 끄지 않는다 — 아래 INV 그대로). 흐리게 그려 꺼졌음을 보인다.
            .alpha(if (enabled) 1f else 0.35f)
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = AingStickerText.buttonLabel }
            .testTag(tag), // 〔다음 판〕 그룹 대화방도 이 단추를 쓴다(표식만 바꿔 넘긴다)
        contentAlignment = Alignment.Center,
    ) {
        val art = (state as? StickerArtState.Ready)?.art?.get(AingSticker.joy)
        if (art != null) {
            Image(art, contentDescription = null, modifier = Modifier.size(metrics.visibleDiameter.dp))
        } else if (state is StickerArtState.Ready) {
            AingIcon(sf("face.smiling", AppIcon.Mood), null, size = (metrics.visibleDiameter * 0.7).dp, tint = colors.label2)
        }
    }
}

/** 입력칸 왼쪽 바깥의 사진 단추(판 9). 고르면 줄인 뒤 미리 보기 시트가 뜬다(대화 화면이 그린다). 줄이는 중이면 도는 표시. */
@Composable
private fun PhotoButton(store: MessagesStore, peerID: String, onPick: () -> Unit, isPhone: Boolean = false, glass: Boolean = false) {
    val colors = AingTheme.colors
    val metrics = MessagesComposerRules.sendButtonMetrics(MessagesComposerRules.minimumTouchTarget)
    val enabled = store.canSendPhoto(peerID)
    Box(
        Modifier
            .then(if (glass) Modifier.glassPlusSlot() else Modifier.size(metrics.diameter.dp))
            .clickable(enabled = enabled, role = Role.Button, onClick = onPick)
            .semantics { contentDescription = com.yehsung.aingcheck.core.wire.messages.MessagePhotoText.buttonLabel }
            .testTag(MessagesTags.PHOTO_BUTTON),
        contentAlignment = Alignment.Center,
    ) {
        if (store.photoPreparing) {
            CircularProgressIndicator(Modifier.offset(x = if (glass) GLASS_PLUS_ICON_SHIFT else 0.dp).size(16.dp), strokeWidth = 2.dp)
        } else {
            // 〔새 디자인 3단계 · C22〕 폰 = 앞 부속 기호 22 label2 한 색(꺼지면 label3). Windows 는 옛 강조색 기호.
            // 〔판 18 · 맑은 유리〕 알약 안에서는 '+' 20(아이폰 plus 20 medium) · 이름 '사진'은 그대로.
            if (glass) AingIcon(sf("plus", AppIcon.Add), null, Modifier.offset(x = GLASS_PLUS_ICON_SHIFT), size = 22.dp, tint = if (enabled) colors.label else colors.label3)
            else if (isPhone) AingIcon(sf("photo", AppIcon.Image), null, size = 22.dp, tint = if (enabled) colors.label2 else colors.label3)
            else AingIcon(sf("photo", AppIcon.Image), null, size = (metrics.visibleDiameter * 0.62).dp, tint = if (enabled) colors.accent else colors.label3)
        }
    }
}

/** 이모티콘 판정의 단일 자리를 화면 밖에서도 쓰게(자리 말풍선 · 말풍선 둘 다 이것을 부른다). */
internal fun stickerOf(body: String, state: StickerArtState) = StickerArt.drawable(body, state)
