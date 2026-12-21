#if os(iOS)
import CheckCore
import PhotosUI
import SwiftUI
import UIKit

/// 입력줄(시안 B 04): 전송 실패 안내 한 줄 · 180자부터 카운터 · 여러 줄 입력칸(최대 5줄까지 자라고 그 뒤 스크롤) 안 오른쪽 [보내기].
///
/// ★ **한글 조합 중에는 보내지 않는다.** 입력칸은 `UITextView` 다 — SwiftUI `TextField` 는 조합 중인 글자(marked text)를 알려 주지 않아
///   [보내기] 순간의 마지막 음절이 빠지거나, 비운 칸에 조합 중이던 글자가 되살아난다. 여기서는 조합 중이면 먼저 확정(`unmarkText`)하고
///   확정된 글로 다시 판정해 보낸다(`MessagesComposerRules.sendAction` · 스토어 `sendDraft(isComposing:)` 가 이중으로 막는다).
/// ★ 줄바꿈은 키보드의 return 이다(폰 메신저 관례). 보내기는 버튼 하나.
struct MessagesComposerView: View {
    let store: MessagesStore
    let peerID: String

    @State private var editor = MessagesComposerEditorHandle()
    @State private var isComposing = false
    @State private var editorHeight: CGFloat = 44
    /// 아잉이 이모티콘 고르는 시트가 떠 있는가(1.0.12).
    @State private var stickerSheetShown = false
    /// 고른 사진(폰 1.0.19 — 받는 즉시 원본을 읽어 스토어에 넘기고 비운다).
    @State private var pickedPhoto: PhotosPickerItem?
    /// 보내기 원 지름: 44 를 본문 글자 크기로 키운 값(상한·하한은 `MessagesComposerRules.sendButtonMetrics`).
    @ScaledMetric(relativeTo: .body) private var scaledSendDiameter: CGFloat = CGFloat(MessagesComposerRules.minimumTouchTarget)

    var body: some View {
        let draft = store.draft(for: peerID)
        let counter = MessagesComposerRules.counterText(for: draft)
        let overflowing = MessagesComposerRules.isOverflowing(draft)
        let sendMetrics = MessagesComposerRules.sendButtonMetrics(scaledDiameter: Double(scaledSendDiameter))
        // 〔새 디자인 3단계 · C22〕 칸 = `surface` + 1pt `stroke` · 모서리 `radiusBand` 18(옛 22 캡슐).
        let fieldShape = RoundedRectangle(cornerRadius: MobileTheme.radiusBand, style: .continuous)
        let glass = LiquidGlass.isAvailable
        VStack(alignment: .trailing, spacing: 6) {
            // 〔답장 · 대표 #d_dOJcVk1DWG3P〕 입력칸 바로 위 띠(집중 · 전송 안내 줄보다 위) — '○○님에게 답장' / 원글 한 줄 / ✕('답장 그만두기').
            // ✕ 는 띠만 내린다(쓰던 글은 그대로 · 보통 글로 보낸다). 메뉴 [답장]이 걸고 · 다른 말에 또 누르면 바뀌고 · 보내면 내려간다.
            // 〔1.0.28 맑은 유리 A〕 iOS 26 은 유리 알약 **안** 위쪽(아래 `glassRow`) — 따로 막대를 두지 않는다.
            if !glass, let reply = store.replyDraft(for: peerID) {
                ChatReplyStrip(reply: reply) { store.cancelReply(peerID: peerID) }
            }
            // 입력칸 위 한 줄(1.0.17): 집중 사유가 **먼저이고 늘 뜬다**(대표 요청 5 "미리 알 수 있게" — [보내기]가 흐린 까닭을 누르기 전에 말한다).
            // 전송 결과보다 앞인 까닭: 결과는 지난 일이고 사유는 지금 일이다(맥 `noticeLine` 과 같은 순서). 한 줄만 그린다 — 높이가 그대로다.
            // 〔1.0.25 · A03〕 내 집중이고 이 폰에서 끌 수 있으면 같은 자리에 '집중을 끄면 보낼 수 있어요 [끄기]'(안드로이드 판 10 WP-17).
            // 〔1.0.28 맑은 유리 A〕 iOS 26 은 바닥 띠가 없어 대화가 밑으로 지나간다 — 이 줄 · 카운터도 떠 있는 유리에 얹는다(`floatingLine`).
            if MessagesFocusRules.showsOffAction(myFocus: store.myFocusMode, canToggle: store.canToggleFocusMode),
               store.focusBlock(for: peerID) == .myself {
                MessagesFocusOffRow(messages: store)
                    .floatingLine(glass)
            } else if let line = MessagesComposerRules.noticeLine(focus: store.focusBlock(for: peerID), sendNotice: store.sendNotices[peerID]) {
                InlineNotice(text: line, kind: .warning)
                    .floatingLine(glass)
            }
            if let counter {
                Text(counter)
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(overflowing ? MobileTheme.danger : MobileTheme.label2)
                    .fixedSize()
                    // 카운터는 곁 글자다 — 가장 큰 글자에서 입력칸 위를 먹지 않게 상한을 둔다(AX3 스크린샷 실측).
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .padding(.horizontal, glass ? 10 : 0)
                    .padding(.vertical, glass ? 4 : 0)
                    .liquidGlass(in: Capsule(), enabled: glass) { EmptyView() }
                    .padding(.trailing, glass ? 0 : 8)
                    .accessibilityLabel(Text("\(counter.replacingOccurrences(of: "/", with: "자 중 "))자"))
            }
            if glass {
                glassRow(draft: draft, overflowing: overflowing, sendMetrics: sendMetrics)
            } else {
                // 시안 B 04: 입력칸 하나(surface 캡슐 · 0.5pt 선) 안 오른쪽에 보내기 원. 흰 띠를 깔지 않는다 — 바탕과 같은 면에 입력칸만 뜬다.
                // 이모티콘 버튼은 캡슐 **왼쪽 바깥**이다(1.0.12) — 캡슐 안에 넣으면 글자 시작점이 밀려 자리표시가 잘린다.
                HStack(alignment: .bottom, spacing: 6) {
                    // [사진](폰 1.0.19) — 시스템 사진 고르기(권한 창 없음). 문이 닫힌 세션엔 서지 않는다(다음 대화 열기에 다시).
                    if store.showsPhotoButton(for: peerID) {
                        photoButton(sendMetrics, glass: false)
                    }
                    stickerButton(sendMetrics)
                    HStack(alignment: .bottom, spacing: 0) {
                        editorField(draft: draft)
                        sendButton(sendMetrics)
                    }
                    .background(fieldShape.fill(MobileTheme.surface))
                    .overlay(
                        fieldShape.strokeBorder(overflowing ? MobileTheme.danger : MobileTheme.stroke, lineWidth: 1)
                    )
                }
            }
        }
        .padding(.horizontal, MobileTheme.sideMargin)
        .padding(.top, 6)
        .padding(.bottom, 8)
        // 〔1.0.28 맑은 유리 A〕 iOS 26 은 바닥 바탕 띠를 깔지 않는다 — 대화가 입력 알약 밑으로 비쳐 흐른다(`safeAreaInset` 은 그대로).
        .background { if !glass { MobileTheme.background.ignoresSafeArea(edges: .bottom) } }
        .sheet(isPresented: $stickerSheetShown) {
            MessagesStickerSheet(store: store, peerID: peerID)
        }
        #if DEBUG
        // 〔1.0.28〕 데모 장면(`-AingCheckDemoMessages sticker`) — 유리 시트 캡처용. 데모가 아니면 아무것도 안 한다.
        .onAppear { if MessagesDemoLaunch.opensStickerSheet(isDemo: store.context.isDemo) { stickerSheetShown = true } }
        #endif
        // 〔답장〕 [답장]을 누르면 덮개가 닫힌 뒤 입력칸에 커서를 둔다(키보드가 올라온다).
        .task(id: store.replyFocus) {
            guard let focus = store.replyFocus, focus.peerID == peerID else { return }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            _ = editor.textView?.becomeFirstResponder()
            store.replyFocusHandled()
        }
    }

    /// 〔1.0.28 맑은 유리 A · iOS 26〕 떠 있는 유리 알약 하나: [사진 '+' | 입력칸 | 아잉이 이모티콘 | 보내기] — 안쪽 좌우 4 · 위아래 2 · 모서리 26.
    /// 입력칸 자체의 바탕 · 테는 없다(알약이 곧 입력칸). 답장 띠는 알약 안 위쪽. 글자 수를 넘으면 알약 테가 `danger`(지금 칸 테와 같은 뜻).
    private func glassRow(draft: String, overflowing: Bool, sendMetrics: MessagesComposerRules.SendButtonMetrics) -> some View {
        let pill = RoundedRectangle(cornerRadius: Self.glassPillRadius, style: .continuous)
        let showsPhoto = store.showsPhotoButton(for: peerID)
        return VStack(alignment: .leading, spacing: 0) {
            if let reply = store.replyDraft(for: peerID) {
                ChatReplyStrip(reply: reply) { store.cancelReply(peerID: peerID) }
                    .padding(.leading, 8)
                    .padding(.top, 4)
            }
            HStack(alignment: .bottom, spacing: 0) {
                if showsPhoto {
                    photoButton(sendMetrics, glass: true)
                }
                editorField(draft: draft)
                    .padding(.leading, showsPhoto ? 0 : 8)
                stickerButton(sendMetrics)
                sendButton(sendMetrics)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .liquidGlass(in: pill) { pill.fill(MobileTheme.surface) }
        .overlay { if overflowing { pill.strokeBorder(MobileTheme.danger, lineWidth: 1).allowsHitTesting(false) } }
    }

    /// 유리 입력 알약 모서리(시안 A · 안드로이드 판 18 같은 값).
    static let glassPillRadius: CGFloat = 26

    /// 여러 줄 입력칸 + 자리표시(두 꼴이 같이 쓴다).
    private func editorField(draft: String) -> some View {
        ZStack(alignment: .topLeading) {
            MessagesComposerTextView(
                text: Binding(get: { store.draft(for: peerID) }, set: { store.setDraft($0, for: peerID) }),
                isComposing: $isComposing,
                height: $editorHeight,
                handle: editor
            )
            .frame(height: editorHeight)
            if draft.isEmpty && !isComposing {
                Text(MessagesComposerRules.placeholder)
                    .font(.body)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(MobileTheme.label3Text)
                    .padding(.horizontal, MessagesComposerTextView.horizontalInset + 5)
                    .padding(.vertical, MessagesComposerTextView.verticalInset)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    /// [보내기] 원(두 꼴이 같이 쓴다) — 켜짐 = 채운 대화 강조색 · 흰 화살표 / 꺼짐 = 회색 칠 · 3단 기호(시안 `.b-send`). 유리 위에서도 채움 그대로.
    private func sendButton(_ sendMetrics: MessagesComposerRules.SendButtonMetrics) -> some View {
        Button(action: send) {
            Group {
                if store.isSending {
                    ProgressView().tint(MobileTheme.onChatAccentFill)
                } else {
                    // 글리프는 원 지름에서 정한 고정 크기다 — `.body` 를 따르면 AX3 에서 화살촉이 원 밖으로 빠져 모양이 사라졌다.
                    Image(systemName: "arrow.up")
                        .font(.system(size: CGFloat(sendMetrics.visibleGlyphSize), weight: .bold))
                }
            }
            .foregroundStyle(sendLooksEnabled ? MobileTheme.onChatAccentFill : MobileTheme.label3)
            .frame(width: CGFloat(sendMetrics.visibleDiameter), height: CGFloat(sendMetrics.visibleDiameter))
            .background(Circle().fill(sendLooksEnabled ? MobileTheme.chatAccentFill : MobileTheme.fill))
            // 누르는 자리 = 44pt 이상(보이는 원은 입력칸 안의 작은 원).
            .frame(width: CGFloat(sendMetrics.diameter), height: CGFloat(sendMetrics.diameter))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!sendEnabled)
        .accessibilityLabel(Text(store.isSending ? "보내는 중" : "보내기"))
    }

    /// 입력칸 왼쪽 바깥의 사진 버튼(폰 1.0.19). 고르면 줄인 뒤 미리 보기 시트가 뜬다(대화 화면 `.sheet(item:)`).
    /// 〔1.0.28 맑은 유리 A〕 유리 알약 안(`glass`)에서는 기호 `plus` 20 medium — 동작 · 접근성 이름('사진')은 그대로.
    private func photoButton(_ metrics: MessagesComposerRules.SendButtonMetrics, glass: Bool) -> some View {
        PhotosPicker(selection: $pickedPhoto, matching: .images) {
            Group {
                if store.photoPreparing {
                    ProgressView()
                } else {
                    // 〔새 디자인 3단계 · C22〕 앞 부속 기호 22 · `label2` 한 색(꺼지면 `label3`).
                    Image(systemName: glass ? "plus" : "photo")
                        .font(.system(size: glass ? 20 : 22, weight: glass ? .medium : .regular))
                        .foregroundStyle(store.canSendPhoto(to: peerID) ? MobileTheme.label2 : MobileTheme.label3)
                }
            }
            .frame(width: CGFloat(metrics.visibleDiameter), height: CGFloat(metrics.visibleDiameter))
            .frame(width: CGFloat(metrics.diameter), height: CGFloat(metrics.diameter))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!store.canSendPhoto(to: peerID))
        .accessibilityLabel(Text(MessagePhotoText.buttonHelp))
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            Task { @MainActor in
                let data = try? await item.loadTransferable(type: Data.self)
                pickedPhoto = nil
                // 못 읽었으면(아이클라우드에서 못 받음 등) 빈 자료로 넘겨 '사진을 읽지 못했어요'를 세운다(조용히 끝내지 않는다).
                store.preparePhoto(data: data ?? Data(), for: peerID)
            }
        }
    }

    /// 입력칸 왼쪽 바깥의 이모티콘 버튼. 누르면 고르는 **시트**가 뜬다.
    ///
    /// ★ **시트를 고른 까닭**: 맥은 입력칸 위 인라인 그리드였는데 "좁은 화면 × 전송 왕복에서 닫을 길이 0 이 된"
    ///   결함이 있었다. 폰 시트는 아래로 밀어 닫기가 **구조적으로** 살아 있고, 머리의 ✕ 가 명시적 출구다.
    /// ★ 보내는 중에도 **끄지 않는다** — 끄면 왜 못 보내는지 말할 자리가 없어진다(시트가 까닭 한 줄을 세운다).
    ///
    /// 아이콘은 아잉이 기쁨 그림이고 **못 찾으면 SF 얼굴**이다. 번들이 깨졌을 때 버튼이 사라지면 사용자는
    /// 기능이 아예 없는 줄 안다(이 저장소의 그림 폴백 규약: 빈 자리를 만들지 않는다).
    ///
    /// 글리프는 보내기 원과 **같은 방식**으로 재운다(원 지름에서 파생) — `.body` 를 따르면 AX3 에서 그림이
    /// 누르는 자리 밖으로 빠져 모양이 사라진다(보내기 화살표 주석의 그 실측).
    private func stickerButton(_ metrics: MessagesComposerRules.SendButtonMetrics) -> some View {
        Button {
            stickerSheetShown = true
        } label: {
            Group {
                if let art = AingStickerArt.image(.joy) {
                    art
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                } else {
                    Image(systemName: "face.smiling")
                        .font(.system(size: CGFloat(metrics.visibleDiameter) * 0.7))
                        .foregroundStyle(MobileTheme.label2)
                }
            }
            .frame(width: CGFloat(metrics.visibleDiameter), height: CGFloat(metrics.visibleDiameter))
            // 누르는 자리 = 보내기 원과 같은 44pt 이상(보이는 그림은 그 안의 작은 사각형).
            .frame(width: CGFloat(metrics.diameter), height: CGFloat(metrics.diameter))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(AingStickerText.buttonLabel))
    }

    /// 보내기 원을 파랑으로 칠할지(보내는 중에도 파랑 — 스피너가 흰색이다).
    private var sendLooksEnabled: Bool {
        store.isSending || sendEnabled
    }

    /// 버튼을 켤지: 조합 중이면 켠다(누르면 확정한 뒤 판정한다) — 아니면 스토어 판정 그대로.
    /// **집중이 막으면 조합 중이어도 끈다**(1.0.17) — 켜 두면 확정 뒤 스토어가 거절해 눌리는 척만 한다(짝 게이트의 뷰 쪽). 입력칸은 그대로 쓸 수 있고 초안은 남는다.
    private var sendEnabled: Bool {
        guard !store.isSending, store.focusBlock(for: peerID) == nil else { return false }
        return isComposing || store.canSend(to: peerID)
    }

    private func send() {
        switch MessagesComposerRules.sendAction(isComposing: editor.hasMarkedText, canSendCommittedDraft: store.canSend(to: peerID)) {
        case .none:
            return
        case .send:
            store.sendDraft(to: peerID, isComposing: false)
        case .commitThenSend:
            editor.commitMarkedText()
            // 확정이 바인딩에 닿은 뒤(같은 런루프의 delegate 알림) 다시 판정한다. 여전히 조합 중이면 보내지 않는다.
            let editor = editor
            let store = store
            let peerID = peerID
            let composing = $isComposing
            Task { @MainActor in
                store.setDraft(editor.currentText ?? store.draft(for: peerID), for: peerID)
                composing.wrappedValue = editor.hasMarkedText
                guard !editor.hasMarkedText else { return }
                store.sendDraft(to: peerID, isComposing: false)
            }
        }
    }
}

/// 아잉이 이모티콘 고르는 시트(1.0.12). 여섯 칸은 `AingSticker.allCases` **선언 순서 그대로**다(사용자가 보는 차례).
///
/// ★ **입력칸 초안을 한 글자도 건드리지 않는다.** 맥에서 실제로 났던 결함이 그것이다 — 이모티콘을 보내면 쓰던 글이
///   사라졌다. 그래서 이 시트에는 `setDraft`·`drafts` 가 없고, 보내는 문은 `store.sendSticker(_:to:)` 하나다
///   (그 안에서 초안을 읽지도 쓰지도 않는다). 키보드 포커스도 빼앗지 않는다 — 시트는 입력칸을 모른다.
/// ★ 못 보내는 상태(왕복 중)에서 고르면 **조용히 닫지 않는다.** 닫으면 입력줄에 남은 직전 전송 안내
///   ("메시지를 보냈어요")가 그 자리에 보여 사용자는 이모티콘도 나간 줄 안다. 시트를 열어 둔 채 까닭을 세운다.
private struct MessagesStickerSheet: View {
    let store: MessagesStore
    let peerID: String

    /// 닫는 길은 **하나**다(시트 머리 ✕ · 아래로 밀기 · 보내기 성공이 모두 이 한 길을 쓴다 — 시트 규칙).
    @Environment(\.dismiss) private var dismiss

    /// 왕복 중이라 못 보냈다는 한 줄. **스토어가 아니라 여기 둔다**: `store.sendNotices` 는 쓰기가 스토어 파일
    /// 안으로 닫혀 있고(`package private(set)`), 그 한 줄이 보여야 하는 자리는 손가락이 있는 이 시트다
    /// (입력줄 안내는 시트 뒤에 가려 안 보인다).
    @State private var notice: String?

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(AingStickerText.gridTitle, closeStyle: .liquid, onClose: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: MobileTheme.space3) {
                    // 집중이 막고 있으면(1.0.17) 고르기 **전에** 그 사유가 선다(입력줄 사유 줄은 이 시트 뒤에 가린다). 고른 뒤의 한 줄보다 앞이다.
                    if let line = MessagesComposerRules.noticeLine(focus: store.focusBlock(for: peerID), sendNotice: notice,
                                                                   canToggleFocus: store.canToggleFocusMode) {
                        InlineNotice(text: line, kind: .warning)
                    }
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: MessagesStickerCell.side), spacing: MobileTheme.space3)],
                        spacing: MobileTheme.space3
                    ) {
                        ForEach(AingSticker.allCases, id: \.self) { sticker in
                            MessagesStickerCell(sticker: sticker) { pick(sticker) }
                        }
                    }
                }
                .padding(.horizontal, MobileTheme.sideMargin)
                .padding(.bottom, MobileTheme.space6)
            }
        }
        // 〔1.0.28 맑은 유리 A〕 iOS 26 은 시스템 시트 유리(불투명 바탕을 깔지 않는다) — 칸 모양은 그대로.
        .liquidGlassSheetBackground()
        // 큰 글자에서 두 줄 그리드가 접히면 끌어올려 볼 수 있게 `.large` 도 둔다.
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    /// 한 칸을 골랐다. **보냈으면 닫고, 못 보냈으면 까닭을 세운 채 열어 둔다.**
    /// 까닭은 집중이 먼저다(1.0.17 — 맥 `blockedHelp` 짝): "보내는 중"으로 접으면 다시 누르면 될 것처럼 읽힌다.
    /// 집중 사유는 위 줄이 스토어에서 **바로** 읽으므로(`focusBlock`) 여기 적어 두지 않는다 — 적어 두면 집중이 풀린 뒤에도 옛 사유가 남는다.
    private func pick(_ sticker: AingSticker) {
        if store.sendSticker(sticker, to: peerID) {
            notice = nil
            dismiss()
        } else {
            notice = store.focusBlock(for: peerID) == nil ? AingStickerText.sendingNowNotice : nil
        }
    }
}

/// 그리드 한 칸. 그림을 못 읽으면 **이름 글자**로 접는다(빈 칸 금지 — 아무것도 없는 여섯 칸이면 고를 수가 없다).
/// 라벨은 **버튼이 든다**: 그래서 그림은 꾸밈용(`AingStickerArt.image`)이다 — 둘 다 문구를 들면 같은 말을 두 번 읽는다.
struct MessagesStickerCell: View {
    /// 칸 한 변(pt). 그리드의 `.adaptive(minimum:)` 과 **같은 값**이라 칸이 정사각에 가깝게 선다.
    static let side: CGFloat = 88

    let sticker: AingSticker
    let action: () -> Void

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: MobileTheme.innerRadius, style: .continuous)
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                shape.fill(MobileTheme.fill)
                if let art = AingStickerArt.image(sticker) {
                    art
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .padding(MobileTheme.space1)
                } else {
                    Text(sticker.label)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MobileTheme.label)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(MobileTheme.space1)
                }
            }
            .frame(height: Self.side)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(AingStickerText.accessibilityLabel(sticker)))
    }
}

/// 입력칸 `UITextView` 를 바깥(보내기 버튼)에서 만지는 손잡이 — 조합 확정과 지금 글.
@MainActor
final class MessagesComposerEditorHandle {
    weak var textView: UITextView?

    var hasMarkedText: Bool { textView?.markedTextRange != nil }
    var currentText: String? { textView?.text }

    func commitMarkedText() {
        guard let textView, textView.markedTextRange != nil else { return }
        textView.unmarkText()
    }
}

/// 여러 줄 입력칸. 글자는 Dynamic Type(`.body`)을 따라 커지고, 높이는 내용에 맞춰 1~5줄 사이에서 자란다.
struct MessagesComposerTextView: UIViewRepresentable {
    /// 왼쪽 11 + 줄 조각 여백 5 = 글자 시작 16(시안 `.b-field` 왼쪽 여백).
    static let horizontalInset: CGFloat = 11
    /// 위아래 12 — 한 줄일 때 입력칸 높이(본문 줄 높이 + 24 ≈ 44)가 보내기 원(44)과 맞는다.
    static let verticalInset: CGFloat = 12
    static let maxLines: CGFloat = 5
    /// 손쉬운 사용 글자 크기에서는 3줄 — 5줄이면 키보드와 함께 대화가 한 줄도 안 보인다.
    static let accessibilityMaxLines: CGFloat = 3

    @Binding var text: String
    @Binding var isComposing: Bool
    @Binding var height: CGFloat
    let handle: MessagesComposerEditorHandle

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.font = UIFont.preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.backgroundColor = .clear
        view.textColor = UIColor(MobileTheme.label)
        view.tintColor = UIColor(MobileTheme.chatAccent)
        view.typingAttributes = Self.textAttributes()
        view.textContainerInset = UIEdgeInsets(top: Self.verticalInset, left: Self.horizontalInset, bottom: Self.verticalInset, right: Self.horizontalInset)
        view.isScrollEnabled = false
        view.returnKeyType = .default
        view.autocorrectionType = .default
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.accessibilityLabel = "메시지 입력"
        Self.setText(text, on: view)
        handle.textView = view
        return view
    }

    /// 입력 글자 속성: 본문 글꼴 · 테마 글자색 · **한글 어절 단위 줄바꿈**(기본값은 음절 중간에서 끊겨 "두/었어요"가 됐다 — 스크린샷 실측).
    static func textAttributes() -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakStrategy = [.standard, .hangulWordPriority]
        return [
            .font: UIFont.preferredFont(forTextStyle: .body),
            .foregroundColor: UIColor(MobileTheme.label),
            .paragraphStyle: paragraph,
        ]
    }

    /// 바깥 값으로 글을 바꾼다(조합 중이 아닐 때만 부른다). 비운 뒤에도 다음 타자가 같은 속성을 갖게 입력 속성을 다시 건다.
    static func setText(_ text: String, on view: UITextView) {
        let attributes = textAttributes()
        view.attributedText = NSAttributedString(string: text, attributes: attributes)
        view.typingAttributes = attributes
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        handle.textView = view
        // 조합 중에는 바깥 값으로 덮지 않는다 — 덮으면 조합이 깨지고 글자가 되살아나거나 빠진다.
        if view.markedTextRange == nil, view.text != text {
            Self.setText(text, on: view)
        }
        context.coordinator.recalculateHeight(view)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MessagesComposerTextView

        init(parent: MessagesComposerTextView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            let composing = textView.markedTextRange != nil
            if parent.isComposing != composing { parent.isComposing = composing }
            if parent.text != textView.text { parent.text = textView.text }
            recalculateHeight(textView)
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            let composing = textView.markedTextRange != nil
            if parent.isComposing != composing { parent.isComposing = composing }
        }

        func recalculateHeight(_ textView: UITextView) {
            let width = textView.bounds.width
            guard width > 0 else { return }
            let lineHeight = textView.font?.lineHeight ?? 20
            let insets = textView.textContainerInset.top + textView.textContainerInset.bottom
            let lines = textView.traitCollection.preferredContentSizeCategory.isAccessibilityCategory
                ? MessagesComposerTextView.accessibilityMaxLines : MessagesComposerTextView.maxLines
            let maxHeight = ceil(lineHeight * lines + insets)
            let fitting = textView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
            let target = min(max(ceil(fitting), ceil(lineHeight + insets)), maxHeight)
            let scrolls = fitting > maxHeight
            if textView.isScrollEnabled != scrolls { textView.isScrollEnabled = scrolls }
            if abs(parent.height - target) > 0.5 {
                // 뷰 갱신 도중에 상태를 바꾸지 않게 다음 차례로 미룬다.
                let binding = parent.$height
                Task { @MainActor in binding.wrappedValue = target }
            }
        }
    }
}
extension View {
    /// 〔1.0.28 맑은 유리 A〕 입력 알약 위 안내 한 줄(집중 사유 · 전송 결과): iOS 26 은 바닥 띠가 없어 대화가 밑으로 지나가므로
    /// 떠 있는 유리 둥근 띠에 얹는다(글 또렷하게). iOS 18 은 지금 그대로(띠 위 맨 줄).
    @ViewBuilder
    func floatingLine(_ glass: Bool) -> some View {
        if glass {
            self
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .liquidGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous)) { EmptyView() }
        } else {
            self
        }
    }
}
#endif
