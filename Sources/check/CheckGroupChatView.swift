import AppKit
import CheckCore
import SwiftUI

// 그룹 개편 M4(맥 화면 2) — 그룹 대화방 쪽(그룹 화면 `.chat`). 판정 · 흐름 · 문구는 `WorkTimerStoreGroupChat.swift`, 여기는 그리기만.
//  · 글 목록(오래된 것 위 · 새 것 아래, 바닥에 붙음) — 남의 글은 얼굴 · 이름 · 시각, 내 글은 오른쪽 말풍선. 읽음 표시는 없다(MS-06).
//  · 작성기(200자 · 코드포인트) + [사진] + [보내기] + 거절 한 줄. 높이는 고정이다 — 그룹 화면의 다른 쪽과 같은 예산(팝오버 700pt 상한).
//  · 사진(MS-02): 1:1 메시지 사진의 조각을 그대로 쓴다 — 말풍선 크기(`MessagePhotoLayout`) · 그림 조각(`MessagePhotoSurface`) ·
//    [사진] 단추 · 열기 창(`MessagePhotoPanels`) · 미리 보기 · 크게 보기 · 준비 중 덮개(글 목록 자리를 덮는다 — 패널 높이는 그대로).
//    작성 칸은 1:1 과 같은 `CheckTextEditor`(⌘V 로 그림을 붙이면 사진 · ↩ 보내기 · ⇧↩ 줄바꿈 · 한글 조합 확정 문 하나)다.
// ★ 렌더: ImageRenderer 는 NSScrollView 안을 못 그린다 — 미리보기는 바닥에 붙여 잘라 그리고(`clips`) · 통째 미리보기는 다 그린다(`full`).

enum GroupChatLayout {
    /// 작성기 칸 높이(두 줄 자리) · 아래 한 줄(글자 수 · 거절) · 간격.
    static let fieldHeight: CGFloat = 40
    static let footerHeight: CGFloat = 14
    static let composerHeight: CGFloat = fieldHeight + 6 + footerHeight
    /// 글 목록과 작성기 사이 간격.
    static let spacing: CGFloat = 8

    static func listHeight(extraChromeHeight: CGFloat) -> CGFloat {
        max(120, GroupScreenBudget.scrollHeight(extraChromeHeight: extraChromeHeight) - composerHeight - spacing)
    }
}

/// 그룹 고르기 줄의 [대화방] 단추(안 읽은 수 배지). 대화방 문이 닫혀 있으면 부르는 쪽이 세우지 않는다.
struct GroupChatBarButton: View {
    let store: WorkTimerStore

    @State private var hovering = false

    var body: some View {
        let unread = store.selectedGroupChatUnread
        Button {
            store.openGroupChat()
        } label: {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(hovering ? CheckTheme.primaryText : CheckTheme.secondaryText)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.white.opacity(hovering ? 0.14 : 0.06)))
                .overlay(alignment: .topTrailing) {
                    if unread > 0 { GroupCountBadge(count: unread).offset(x: 5, y: -4) }
                }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .checkTooltip(GroupChatCopy.buttonHelp)
        .accessibilityLabel(unread > 0 ? "\(GroupChatCopy.buttonHelp), 안 읽은 글 \(unread)개" : GroupChatCopy.buttonHelp)
    }
}

/// 대화방 본문(그룹 화면 머리 아래). 글 목록 + 작성기.
struct GroupChatContent: View {
    let store: WorkTimerStore
    var extraChromeHeight: CGFloat = 0
    var clips: Bool = false
    var full: Bool = false

    private static let bottomID = "group-chat-bottom"
    private static let scrollSpace = "group-chat-scroll"

    /// 위로 올리면 지난 글을 저절로 받는 판정(2026-12-05 #d_omR2QnNVqnc0 — 1:1 과 같은 `ChatOlderAutoLoad`).
    @State private var olderAuto = ChatOlderAutoLoad()
    /// 글 목록 내용 · 틀의 높이(다 들어가 올릴 수 없는가 — 보통 더미라 실측이 곧 참값이다).
    @State private var contentHeight: CGFloat = 0
    @State private var viewportHeight: CGFloat = 0

    var body: some View {
        let chat = store.groupChat
        VStack(spacing: GroupChatLayout.spacing) {
            list(chat)
            GroupChatComposer(store: store)
        }
    }

    @ViewBuilder
    private func list(_ chat: GroupChatState) -> some View {
        let height = GroupChatLayout.listHeight(extraChromeHeight: extraChromeHeight)
        let photoOverlayShown = store.groupChatPhotoOverlayShown
        let stickerGridShown = store.groupChatStickerGridShown
        let overlayShown = photoOverlayShown || stickerGridShown
        listBody(chat, height: height, overlayShown: overlayShown)
            // 덮개가 글 목록 자리를 쓰는 동안 밑의 글은 보이스오버에서 내려가고 그림에서도 가린다(덮개의 둥근 모서리 틈으로
            // 밑의 사진이 비치지 않게). 목록은 내리지 않는다 — 덮개를 닫으면 보던 자리 그대로다.
            .opacity(overlayShown ? 0 : 1)
            .accessibilityHidden(overlayShown)
            .overlay {
                if photoOverlayShown {
                    GroupChatPhotoOverlay(store: store, availableHeight: height)
                        .background(MessagePhotoOverlayBackground())
                } else if stickerGridShown {
                    // 아잉이 이모티콘 여섯 칸(12-01) — 1:1 과 같은 그리드 · 같은 판정(칸도 단추와 같은 '보낼 수 있는가'를 본다).
                    AingStickerGridView(
                        availableHeight: height,
                        canSend: store.canSendGroupChatStickerNow,
                        onPick: { store.pickGroupChatSticker($0) },
                        onClose: { store.groupChat.stickerGridOpen = false }
                    )
                    .background(
                        RoundedRectangle(cornerRadius: MessagePanelLayout.corner, style: .continuous)
                            .fill(CheckTheme.background)
                    )
                }
            }
    }

    @ViewBuilder
    private func listBody(_ chat: GroupChatState, height: CGFloat, overlayShown: Bool) -> some View {
        if full && overlayShown {
            // 통째 미리보기도 덮개는 앱과 같은 높이에 선다(글 길이만큼 늘이면 덮개 그림이 앱과 달라진다).
            Color.clear.frame(height: height)
        } else if full {
            messages(chat).frame(maxWidth: .infinity, alignment: .top)
        } else if clips {
            // 바닥에 붙여 잘라 그린다(앱 갈래의 `.defaultScrollAnchor(.bottom)` 과 같은 그림).
            Color.clear
                .frame(height: height)
                .overlay(alignment: .bottom) { messages(chat).fixedSize(horizontal: false, vertical: true) }
                .clipped()
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 0) {
                        messages(chat)
                        Color.clear.frame(height: 1).id(Self.bottomID)
                    }
                    // 내용의 틀을 스크롤 좌표계로 잰다 — minY 가 곧 −스크롤 위치(맨 위에 닿았나), 높이는 다 들어가는가.
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named(Self.scrollSpace))
                    } action: { frame in
                        contentHeight = frame.height
                        // 위로 올려 맨 위에 닿았다 → 지난 글 한 쪽(실패도 — 다시 올린 것이 곧 다시 시도다).
                        if olderAuto.scrolled(distanceFromTop: -frame.minY, canLoad: canLoadOlder(chat, afterFailure: true)) {
                            loadOlder()
                        }
                    }
                }
                .coordinateSpace(.named(Self.scrollSpace))
                .onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height } action: { viewportHeight = $0 }
                .defaultScrollAnchor(.bottom)
                .frame(height: height)
                .onAppear { proxy.scrollTo(Self.bottomID, anchor: .bottom) }
                .onChange(of: chat.messages.last?.messageId) { _, _ in
                    proxy.scrollTo(Self.bottomID, anchor: .bottom)
                }
                // 글이 틀에 다 들어가 올릴 수 없다 → 글 수가 바뀔 때마다 한 쪽(붙은 게 없으면 멈춘다).
                .onChange(of: fitProbe(chat), initial: true) { _, probe in
                    guard probe.fits, olderAuto.fits(key: probe.key, canLoad: probe.canLoad) else { return }
                    loadOlder()
                }
                // 지난 글이 위에 붙었다 — 붙기 전 맨 위 글을 위에 맞춘다(1:1 과 같은 수법 — 같은 갱신에서 한 번, 배치가 끝난 다음 차례에 한 번 더).
                .onChange(of: chat.olderAnchor) { _, next in
                    guard let id = next?.messageID else { return }
                    proxy.scrollTo(id, anchor: .top)
                    DispatchQueue.main.async { proxy.scrollTo(id, anchor: .top) }
                }
            }
        }
    }

    @ViewBuilder
    private func messages(_ chat: GroupChatState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // 맨 위 지난 글 줄(2026-12-05 — 단추 없음): 더 있으면 빈자리(닿으면 받는다) · 받는 중 · 실패([다시 시도]).
            if chat.olderCursor != nil, !chat.messages.isEmpty {
                GroupChatOlderRow(loading: chat.loadingOlder, failed: chat.olderFailed, onRetry: loadOlder)
            }
            if chat.messages.isEmpty {
                emptyState(chat)
            } else {
                // 행 재료는 여기서 한 번에 **값으로** 만든다 — 사진 · 별명 · 시각 판정(공용 `GroupChatRuns` — 아이폰과 같다)까지 줄마다 실어서.
                // 행 클로저가 살아 있는 `chat.messages`(@Observable 클래스)나 바깥 배열을 index 로 읽지 않는다(12-01 0.4.0 강제 종료 —
                // 방을 닫는 갱신에서 `closeRoom()` 이 `messages = []` 로 비우면 SwiftUI 가 앞 그림의 옛 index 로 자식을 한 번 더 갱신하다
                // 범위 밖 접근으로 죽었다. 고침 fix/mac-crash-1201 4304ff5d). 묶음 안은 좁게, 묶음 사이는 넓게.
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Self.listRows(chat.messages, marks: store.groupChatRunMarks(chat.messages)), id: \.message.messageId) { row in
                        let message = row.message
                        let mark = row.mark
                        let photo = store.groupChatPhoto(for: message)
                        GroupChatMessageRow(
                            message: message,
                            isMine: store.isMyGroupChatMessage(message),
                            senderName: store.groupChatSenderName(message),
                            showsSender: mark.showsSender,
                            showsTime: mark.showsTime,
                            onReport: Self.reportAction(store: store, chat: chat, message: message),
                            photo: photo,
                            photoContext: photo == nil ? nil : store.groupChatPhotoContext,
                            onOpenPhoto: photo.map { photo in { store.openGroupChatPhotoViewer(message, photo: photo) } },
                            onOpenProfile: Self.profileAction(store: store, message: message)
                        )
                        .padding(.top, row.isFirst ? 0 : (mark.startsRun ? GroupChatRowLayout.runGap : GroupChatRowLayout.inRunGap))
                        .id(message.messageId)   // 지난 글을 붙인 뒤 위에 맞추는 표(`olderAnchor`)
                    }
                }
            }
            Text(GroupChatCopy.footnote)
                .font(.caption2)
                .foregroundStyle(CheckTheme.secondaryText.opacity(0.8))
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
        }
        .padding(.horizontal, 2)
    }

    @ViewBuilder
    private func emptyState(_ chat: GroupChatState) -> some View {
        VStack(spacing: 8) {
            if chat.loadFailed {
                Text(GroupChatCopy.failed)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.danger)
                GroupSmallButton(title: GroupChatCopy.retry) {
                    Task { @MainActor in await store.loadGroupChat() }
                }
            } else {
                Image(systemName: "bubble.left.and.bubble.right")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(CheckTheme.secondaryText.opacity(0.7))
                Text(chat.loaded ? GroupChatCopy.empty : GroupChatCopy.loading)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    private func canLoadOlder(_ chat: GroupChatState, afterFailure: Bool) -> Bool {
        chat.olderCursor != nil && !chat.messages.isEmpty && !chat.loadingOlder && (afterFailure || !chat.olderFailed)
    }

    private func fitProbe(_ chat: GroupChatState) -> ChatOlderFitProbe {
        ChatOlderFitProbe(
            key: "\(chat.teamID ?? "")#\(chat.messages.count)",
            fits: contentHeight > 0 && viewportHeight > 0 && contentHeight <= viewportHeight + 1,
            canLoad: canLoadOlder(chat, afterFailure: false)
        )
    }

    private func loadOlder() {
        Task { @MainActor in await store.loadOlderGroupChat() }
    }

    /// 보낸 사람 얼굴의 프로필 열기. 탈퇴(`fromDeleted` · `from == nil`) · 빈 id · 내 글이면 nil(단추가 아니다 — 인계 3-3).
    @MainActor
    static func profileAction(store: WorkTimerStore, message: GroupChatMessage) -> (() -> Void)? {
        guard message.fromDeleted != true, let from = message.from, !from.userId.isEmpty,
              !store.isMyGroupChatMessage(message) else { return nil }
        let seed = PersonProfileSeed(name: from.displayName, avatarURL: from.avatarUrl.flatMap(URL.init(string:)), character: from.character)
        return {
            store.openPersonProfile(userID: from.userId, at: .screen(store.personProfileCurrentGroupReturn), seed: seed)
        }
    }

    /// 남의 글 우클릭 [이 글 신고하기 ▸ 사유](SF-06 — 운영자에게만 간다). 입구가 없으면 nil(메뉴를 달지 않는다).
    static func reportAction(store: WorkTimerStore, chat: GroupChatState,
                             message: GroupChatMessage) -> ((ContentReportReason) -> Void)? {
        guard store.offersGroupChatReport(message), let teamID = chat.teamID, let sender = message.from?.userId else { return nil }
        let messageID = message.messageId
        return { reason in
            store.sendGroupReport(.chatMessage(teamID: teamID, messageID: messageID, senderID: sender), reason: reason)
        }
    }

    /// 글 목록 한 줄의 재료(값) — 글 · 판정 · 맨 첫 줄인가.
    struct ListRow {
        let message: GroupChatMessage
        let mark: GroupChatRunMark
        let isFirst: Bool
    }

    /// 한 번 읽은 글 배열과 그 배열로 만든 판정으로 줄 재료를 만든다 — 행 클로저가 살아 있는 배열을 index 로 읽지 않게(12-01 강제 종료).
    /// 두 배열은 같은 평가에서 같은 글로 만든 것이라 길이가 같다(아니면 짧은 쪽까지만 — 범위 밖 접근을 만들지 않는다).
    static func listRows(_ messages: [GroupChatMessage], marks: [GroupChatRunMark]) -> [ListRow] {
        zip(messages, marks).enumerated().map { index, pair in
            ListRow(message: pair.0, mark: pair.1, isFirst: index == 0)
        }
    }
}

/// 대화방 글 줄의 치수(12-01 카톡처럼 — 대표 "채팅칠때 보내는 사람 프로필 사진도 좀 뜨게해줘 카톡방 참고해봐").
enum GroupChatRowLayout {
    /// 남의 말 왼쪽 둥근 사진. 이어 쓴 말은 이만큼 들여 줄을 맞춘다.
    static let avatarSize: CGFloat = 30
    /// 사진과 별명 · 말풍선 사이.
    static let avatarGap: CGFloat = 7
    /// 별명과 첫 말풍선 사이.
    static let nameGap: CGFloat = 3
    /// 같은 사람 묶음 안의 말풍선 사이 · 묶음 사이.
    static let inRunGap: CGFloat = 3
    static let runGap: CGFloat = 10
    /// 아잉이 이모티콘 그림 한 변(말풍선 없이 그림만) — 맥 1:1(`MessagePanelLayout.stickerSide`) · 아이폰 · 안드로이드와 같은 120.
    static let stickerSide: CGFloat = MessagePanelLayout.stickerSide
}

/// 글 한 줄.
struct GroupChatMessageRow: View {
    let message: GroupChatMessage
    let isMine: Bool
    let senderName: String
    /// 사진 · 별명(남의 말 묶음의 첫 말만 — `GroupChatRuns`). 거짓이면 사진 자리만큼 들인다.
    var showsSender: Bool = true
    /// 시각(같은 사람 · 같은 분 묶음의 마지막 말만 — `GroupChatRuns`). 거짓이면 시각 자리를 비운다.
    var showsTime: Bool = true
    /// 우클릭 [이 글 신고하기 ▸ 사유]. nil 이면 메뉴가 없다(내 글 · 가린 글 · 문이 닫힘 · 서버에 함수 없음).
    var onReport: ((ContentReportReason) -> Void)? = nil
    /// 그릴 수 있는 사진(서버 모양 · 이 방의 경로). 사진 칸이 있는데 nil 이면 '사진을 볼 수 없어요' 자리표.
    var photo: MessagePhotoAttachment? = nil
    /// 사진 그림 캐시 · 받기 문(1:1 과 같은 묶음).
    var photoContext: MessagePhotoBubbleContext? = nil
    /// 사진을 눌렀다(크게 보기 · 못 받은 사진은 다시 받기).
    var onOpenPhoto: (() -> Void)? = nil
    /// 보낸 사람 얼굴을 누르면 사람 프로필 카드(2026-12-05). nil 이면(탈퇴 · 내 글) 지금처럼 그림만.
    var onOpenProfile: (() -> Void)? = nil

    private var clockText: String {
        guard let date = message.createdAt?.date else { return "" }
        return MessageThreadBuilder.clockText(date)
    }

    /// 사진 줄인가(가린 글은 글 줄이다). 사진 줄은 시각을 바깥 줄이 아니라 **마지막 조각**(설명 말풍선, 없으면 사진) 옆에 붙인다 —
    /// 사진 폭 기둥 옆에 두면 짧은 설명에서 시각이 말풍선과 멀리 떨어져 뜬다(검토 chat#7).
    private var isPhotoRow: Bool { message.hidden != true && message.photo != nil }

    var body: some View {
        Group {
            if isMine {
                HStack(alignment: .bottom, spacing: 5) {
                    Spacer(minLength: 46)
                    if !isPhotoRow { time }
                    bubble
                }
            } else {
                // 카톡처럼: 왼쪽 위에 둥근 사진, 사진 오른쪽 위에 별명, 그 아래 말풍선(시각은 말풍선 오른쪽 바닥).
                // 이어 쓴 말은 사진 자리만큼 들여 첫 말풍선과 줄을 맞춘다.
                HStack(alignment: .top, spacing: GroupChatRowLayout.avatarGap) {
                    if showsSender {
                        avatar
                    } else {
                        Color.clear.frame(width: GroupChatRowLayout.avatarSize, height: 1)
                    }
                    VStack(alignment: .leading, spacing: GroupChatRowLayout.nameGap) {
                        if showsSender {
                            Text(senderName)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(message.fromDeleted == true ? CheckTheme.secondaryText.opacity(0.7) : CheckTheme.secondaryText)
                                .lineLimit(1)
                        }
                        HStack(alignment: .bottom, spacing: 5) {
                            bubble
                            if !isPhotoRow { time }
                        }
                    }
                    Spacer(minLength: 30)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
        .modifier(GroupReportContextMenu(title: GroupReportCopy.chatAction, onPick: onReport))
    }

    /// 보낸 사람 얼굴 — 앱의 다른 사람 얼굴과 같은 규칙 한 벌(`CheckAvatarView`: 올린 사진 → 착용 캐릭터 → 이니셜).
    /// 탈퇴한 사람은 `from` 이 비어 '탈퇴한 사용자' 이니셜 원이다(1:1 · 확성기와 같은 그림). 사진은 `AvatarImageCache` 가 주소별로
    /// 한 번만 받는다. 누르면 이 방 위에 사람 프로필 카드가 선다(2026-12-05 — 대표 "그룹 목록에서 사람 클릭하면 아무것도 안뜨는게
    /// 이상해"). 탈퇴한 사람은 단추가 아니다(`profileAction` 이 nil). 줄의 우클릭 신고(`GroupReportContextMenu`)는 그대로다.
    @ViewBuilder
    private var avatar: some View {
        let deleted = message.fromDeleted == true
        let face = CheckAvatarView(name: senderName, userID: DeletedPersonFace.lookupUserID(message.from?.userId, deleted: deleted),
                                   avatarURL: DeletedPersonFace.photoURL(message.from?.avatarUrl.flatMap(URL.init(string:)), deleted: deleted),
                                   size: GroupChatRowLayout.avatarSize,
                                   characterHint: deleted ? nil : message.from?.character)
        if let onOpenProfile {
            Button(action: onOpenProfile) { face.contentShape(Circle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(PersonProfileCopy.openProfile(senderName))
        } else {
            face.accessibilityHidden(true)
        }
    }

    /// 시각 — 묶음의 마지막 말이 아니면(`showsTime` 거짓) 그리지 않는다.
    @ViewBuilder
    private var time: some View {
        if showsTime {
            Text(clockText)
                .font(.system(size: 9).monospacedDigit())
                .foregroundStyle(CheckTheme.secondaryText.opacity(0.8))
                .fixedSize()
        }
    }

    @ViewBuilder
    private var bubble: some View {
        if message.hidden == true {
            textBubble {
                Text(GroupChatCopy.hidden)
                    .italic()
                    .foregroundStyle(CheckTheme.secondaryText)
            }
        } else if message.photo != nil {
            // 사진 먼저, 설명이 있으면 그 아래 글 말풍선(1:1 사진 줄과 같은 꼴 · 같은 크기 규칙). 시각은 마지막 조각 옆(`isPhotoRow`).
            VStack(alignment: isMine ? .trailing : .leading, spacing: MessagePhotoLayout.captionSpacing) {
                if let body = message.body, !body.isEmpty {
                    photoPiece
                    timed(textBubble { Text(AingStickerText.preview(for: body)).foregroundStyle(isMine ? Color.white : CheckTheme.primaryText) })
                } else {
                    timed(photoPiece)
                }
            }
        } else if let drawn = AingStickerArt.drawable(for: message.body ?? "") {
            // 아잉이 이모티콘(12-01) — 1:1 처럼 말풍선 없이 그림만 크게. 그림을 못 읽는 배포본이면 아래 글 갈래('아잉이 기쁨')로 간다.
            drawn.art
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: GroupChatRowLayout.stickerSide, height: GroupChatRowLayout.stickerSide)
        } else {
            textBubble {
                // 이모티콘 토큰인데 그림을 못 읽으면 날것(`[아잉:기쁨]`) 대신 이름으로 — 평범한 글은 한 글자도 안 바뀐다.
                Text(AingStickerText.preview(for: message.body ?? ""))
                    .foregroundStyle(isMine ? Color.white : CheckTheme.primaryText)
            }
        }
    }

    /// 사진 한 장(그릴 수 없으면 '사진을 볼 수 없어요' 자리표).
    @ViewBuilder
    private var photoPiece: some View {
        if let photo {
            Button { onOpenPhoto?() } label: {
                MessagePhotoSurface(path: photo.path, context: photoContext,
                                    size: MessagePhotoLayout.bubbleSize(for: photo, isMine: isMine))
            }
            .buttonStyle(.plain)
            .accessibilityHint(MessagePhotoText.openLabel)
        } else {
            textBubble {
                Label(GroupChatCopy.photoUnavailable, systemImage: "photo")
                    .foregroundStyle(CheckTheme.secondaryText)
            }
        }
    }

    /// 조각 하나 옆에 시각 — 글 줄과 같은 자리(내 글은 왼쪽 · 남의 글은 오른쪽, 바닥 맞춤).
    private func timed(_ piece: some View) -> some View {
        HStack(alignment: .bottom, spacing: 5) {
            if isMine { time }
            piece
            if !isMine { time }
        }
    }

    private func textBubble(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isMine ? CheckTheme.accent.opacity(0.85) : Color.white.opacity(0.08))
            )
    }
}

/// 작성기 — 글자 칸 + [사진] + [보내기] + 아래 한 줄(거절 문구가 있으면 그것, 없으면 글자 수).
/// 고른 사진의 미리 보기가 떠 있으면 [보내기] · ↩ 는 **사진**을 보낸다(입력칸의 글은 그 설명으로 같이 간다 — 미리 보기 안내 한 줄).
struct GroupChatComposer: View {
    let store: WorkTimerStore
    @Environment(\.groupPlainFieldPreview) private var plainPreview

    var body: some View {
        let chat = store.groupChat
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                field(chat)
                // [사진] — 1:1 작성기와 같은 26pt 단추 · 같은 열기 창. 대화방 문 · 사진 문이 열렸을 때만 선다.
                if store.showsGroupChatPhotoButton {
                    MessagePhotoButton(enabled: store.canSendGroupChatPhotoNow, help: photoHelp, action: pickPhoto)
                }
                // [이모티콘](12-01) — 1:1 작성기의 아잉이 단추와 같은 모양. 누르면 글 목록 자리에 여섯 칸.
                if store.showsGroupChatStickerButton {
                    GroupChatStickerButton(store: store)
                }
                Button(action: send) {
                    Text(chat.sending ? "…" : GroupChatCopy.send)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().fill(CheckTheme.accent.opacity(canSendNow ? 0.9 : 0.35)))
                }
                .buttonStyle(.plain)
                .disabled(!canSendNow)
            }
            .frame(height: GroupChatLayout.fieldHeight)
            HStack(spacing: 6) {
                if let notice = chat.notice {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text(notice)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                } else if store.selectedGroupChatMuted {
                    Image(systemName: "bell.slash.fill")
                        .font(.system(size: 9, weight: .semibold))
                    Text(GroupChatCopy.mutedNote)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                let length = GroupChatRules.length(GroupChatRules.trimmed(chat.draft))
                Text("\(length)/\(GroupChatRules.maxLength)")
                    .monospacedDigit()
                    .foregroundStyle(length > GroupChatRules.maxLength ? CheckTheme.danger : CheckTheme.secondaryText)
            }
            .font(.caption2)
            .foregroundStyle(chat.notice != nil ? CheckTheme.danger : CheckTheme.secondaryText)
            .frame(height: GroupChatLayout.footerHeight)
        }
        .frame(height: GroupChatLayout.composerHeight)
    }

    /// 지금 [보내기] · ↩ 가 무엇을 보내는가 — 미리 보기가 떠 있으면 사진, 아니면 글. 단추와 ↩ 가 같은 판정을 본다.
    private var canSendNow: Bool {
        store.selectedGroupChatPhotoDraft != nil ? store.canSendGroupChatPhotoNow : store.canSendGroupChat
    }

    /// 보내기 문 하나(단추 · ↩ · 미리 보기 [보내기]) — 한글 조합을 먼저 확정하고 스토어를 읽는다(1:1 `CheckEditorSend` 와 같은 문).
    private func send() {
        GroupChatComposer.send(store)
    }

    static func send(_ store: WorkTimerStore) {
        CheckEditorSend.commitThenSend {
            if store.selectedGroupChatPhotoDraft != nil {
                Task { @MainActor in await store.sendGroupChatPhotoDraft() }
            } else {
                Task { @MainActor in await store.sendGroupChatDraft() }
            }
        }
    }

    /// [사진] — 열기 창에서 **사람이 고른 파일**만 받는다(화면을 찍지 않는다).
    private func pickPhoto() {
        guard store.canSendGroupChatPhotoNow else { return }
        // 이모티콘 칸은 접는다(1:1 과 같다 — 사진 덮개와 같은 자리를 쓴다).
        store.groupChat.stickerGridOpen = false
        guard let url = MessagePhotoPanels.pickFile() else { return }
        store.pickGroupChatPhoto(fileURL: url)
    }

    /// [사진] 단추 툴팁 — 못 누르는 사유를 쉬운 말로.
    private var photoHelp: String {
        if store.groupChat.sending { return "보내는 중이에요" }
        if store.groupChat.photoPreparing { return MessagePhotoText.preparing }
        return MessagePhotoText.buttonHelp
    }

    @ViewBuilder
    private func field(_ chat: GroupChatState) -> some View {
        if plainPreview {
            Text(chat.draft.isEmpty ? GroupChatCopy.placeholder : chat.draft)
                .font(.caption)
                .foregroundStyle(chat.draft.isEmpty ? CheckTheme.secondaryText : CheckTheme.primaryText)
                .lineLimit(2)
                .padding(.horizontal, CheckEditorMetrics.inset.width)
                .padding(.vertical, CheckEditorMetrics.inset.height)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 8).fill(CheckTheme.fieldFill))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
        } else {
            GroupChatDraftEditor(
                text: Binding(get: { chat.draft }, set: { chat.draft = $0; chat.notice = nil }),
                canSendNow: { canSendNow },
                onSend: send,
                // ⌘V 로 그림 · 그림 파일을 붙이면 사진이 된다(1:1 과 같은 판정 — 글이 함께 실린 판은 글이다).
                onPasteImage: { pasteboard in store.pasteGroupChatPhoto(from: pasteboard) }
            )
        }
    }
}

/// 작성기 [이모티콘] 단추(12-01) — 1:1 작성기의 아잉이 단추와 같은 26pt 모양 · 같은 규칙: 펼친 동안에는 언제나 눌린다(= 닫기),
/// 접힌 동안에는 보낼 수 있을 때만 눌린다. 툴팁 · 보이스오버 문구는 1:1 과 같은 한 벌(`AingStickerText`).
struct GroupChatStickerButton: View {
    let store: WorkTimerStore

    var body: some View {
        let shown = store.groupChatStickerGridShown
        let enabled = store.groupChatStickerCanToggle
        Button {
            store.toggleGroupChatStickerGrid()
        } label: {
            Image(systemName: "face.smiling")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(shown ? CheckTheme.accent : CheckTheme.secondaryText)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(shown ? 0.12 : 0.06))
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(shown ? AingStickerText.closeGridLabel : AingStickerText.buttonLabel)
        .checkTooltip(help(shown: shown))
    }

    private func help(shown: Bool) -> String {
        if shown { return AingStickerText.closeGridLabel }
        if store.groupChat.sending { return "보내는 중이에요" }
        return AingStickerText.buttonLabel
    }
}

/// 대화방 작성 칸 — 1:1 메시지 칸과 같은 `CheckTextEditor`(한글 조합 · ↩ 보내기 · ⇧↩ 줄바꿈 · 붙여넣기 갈고리)에 대화방 안내 글을 얹는다.
/// 자리(`CheckEditorSlot`)는 이 파일의 호출 자리 하나다 — 1:1 칸과 같은 NSTextView 를 나눠 쓰지 않는다.
struct GroupChatDraftEditor: View {
    @Binding var text: String
    var canSendNow: () -> Bool
    var onSend: () -> Void
    var onPasteImage: ((NSPasteboard) -> Bool)?

    /// 뷰에 그려진 글자가 비었는가(조합 중 글자도 '그려진 것') — 안내 글을 숨기는 판정의 재료(`CheckEditorPlaceholder`).
    @State private var renderedEmpty: Bool?

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8)
                .fill(CheckTheme.fieldFill)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CheckTheme.border, lineWidth: 1))
            if CheckEditorPlaceholder.isVisible(storeText: text, editorRenderedEmpty: renderedEmpty) {
                Text(GroupChatCopy.placeholder)
                    .font(.caption)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .lineLimit(1)
                    .padding(.horizontal, CheckEditorMetrics.inset.width)
                    .padding(.vertical, CheckEditorMetrics.inset.height)
                    .allowsHitTesting(false)
            }
            CheckTextEditor(
                text: $text,
                sendsOnReturn: true,
                focusesWhenShown: true,
                canSendNow: canSendNow,
                onSend: onSend,
                onRenderedEmptyChange: { renderedEmpty = $0 },
                onPasteImage: onPasteImage
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        // 묶음에 라벨을 달지 않는다 — 1:1 칸과 같다(바깥 라벨이 안의 글자 칸 요소를 덮으면 보이스오버가 칸에 못 들어간다).
    }
}

/// 글 목록 자리 덮개 — 고른 사진 미리 보기 · 크게 보기 · 준비 중(1:1 대화의 덮개 셋을 그대로 쓴다).
struct GroupChatPhotoOverlay: View {
    let store: WorkTimerStore
    let availableHeight: CGFloat

    var body: some View {
        if let draft = store.selectedGroupChatPhotoDraft {
            MessagePhotoPreviewOverlay(
                image: draft.preview.image,
                pixelWidth: draft.encoded.pixelWidth,
                pixelHeight: draft.encoded.pixelHeight,
                availableHeight: availableHeight,
                hasCaption: !GroupChatRules.trimmed(store.groupChat.draft).isEmpty,
                canSend: store.canSendGroupChatPhotoNow,
                isSending: store.groupChat.sending,
                onSend: { GroupChatComposer.send(store) },
                onCancel: { store.cancelGroupChatPhotoDraftFromPreview() }
            )
        } else if let viewer = store.selectedGroupChatPhotoViewer {
            MessagePhotoViewerOverlay(
                item: viewer,
                context: store.groupChatPhotoContext,
                availableHeight: availableHeight,
                canSave: store.messagePhotoImage(for: viewer.photo.path) != nil,
                onSave: { save(viewer.photo.path) },
                onClose: { store.closeGroupChatPhotoViewer() }
            )
        } else if store.groupChat.photoPreparing {
            MessagePhotoPreparingOverlay(availableHeight: availableHeight, onCancel: { store.cancelGroupChatPhotoDraft() })
        }
    }

    private func save(_ path: String) {
        guard let data = store.messagePhotoSaveData(path: path) else { return }
        if !MessagePhotoPanels.save(data) { store.groupChat.notice = MessagePhotoText.viewerSaveFailed }
    }
}

/// 대화방 맨 위 지난 글 줄(2026-12-05 #d_omR2QnNVqnc0 — 1:1 `MessageOlderHistoryRow` 와 같은 모양 · 같은 높이).
/// 더 있으면 같은 높이의 빈자리(맨 위에 닿는 순간 받기 시작한다) · 받는 중 · 실패([다시 시도] — 누르면 다시 받는다).
struct GroupChatOlderRow: View {
    let loading: Bool
    let failed: Bool
    let onRetry: () -> Void

    var body: some View {
        Group {
            if loading {
                Text(GroupChatCopy.olderLoading)
                    .font(.system(size: 10))
                    .foregroundStyle(CheckTheme.secondaryText.opacity(0.85))
                    .lineLimit(1)
                    .fixedSize()
            } else if failed {
                Button(action: onRetry) {
                    HStack(spacing: 4) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 9, weight: .semibold))
                        Text(GroupChatCopy.olderFailed)
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .foregroundStyle(CheckTheme.pending)
                    .padding(.horizontal, 10)
                    .frame(height: 20)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            } else {
                Color.clear.accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .frame(height: MessagePanelLayout.olderRowHeight)
    }
}
