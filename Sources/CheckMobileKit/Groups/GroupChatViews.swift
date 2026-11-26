#if os(iOS)
import SwiftUI

/// 그룹 경로 원소 → 화면(지금·메시지 탭 스택이 같은 것을 등록한다).
struct GroupDestinationView: View {
    let destination: GroupDestination
    let groups: GroupsStore
    let router: MobileRouter
    let now: () -> Date
    /// 사람 시트의 차단(메시지 스토어가 차단 관계를 쥔다).
    var messages: MessagesStore?

    var body: some View {
        switch destination {
        case .chat(let groupID):
            GroupChatRoomView(groups: groups, router: router, groupID: groupID, now: now)
                .hidesTabBar(for: .conversation)
        case .home(let groupID, let opensInvite):
            GroupHomeView(groups: groups, router: router, groupID: groupID, opensInvite: opensInvite, now: now, messages: messages)
        case .settings(let groupID):
            GroupSettingsView(groups: groups, router: router, groupID: groupID, now: now)
        case .members(let groupID, let picksNewOwner):
            GroupMembersView(groups: groups, router: router, groupID: groupID, picksNewOwner: picksNewOwner)
        case .find:
            GroupFindView(groups: groups, router: router, now: now)
        }
    }
}

/// 메시지 탭 맨 위 '그룹 대화방' 묶음(B안 ④). 줄: 둥근 네모 · 이름 · 인원 · (빗금 종) · 마지막 글 · 시각 · 안 읽은 수(알림 끈 방은 회색).
struct GroupChatListSection: View {
    let rows: [GroupChatRowState]
    let now: Date
    let onOpen: (String) -> Void

    var body: some View {
        Section {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                Button { onOpen(row.id) } label: { GroupChatRow(row: row, now: now) }
                    .buttonStyle(.plain)
                    .cardSegmentRow(CardSegmentPosition.of(index: index, count: rows.count),
                                    padding: EdgeInsets(top: 12, leading: MobileTheme.cardPadding, bottom: 12, trailing: MobileTheme.cardPadding),
                                    dividerLeading: MobileTheme.cardPadding + 56)
            }
        } header: {
            GroupListHeader(title: GroupsText.chatSectionTitle, trailing: GroupsText.chatSectionCount(rows.count))
                .textCase(nil)
        }
    }
}

/// 메시지 탭 묶음 머리 — '그룹 대화방 2개' 와 '1:1 대화' 가 같은 모양이다(그림 ④).
struct GroupListHeader: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack {
            Text(title).font(.title3.weight(.bold)).foregroundStyle(MobileTheme.label)
            Spacer()
            if let trailing {
                Text(trailing).font(.footnote).foregroundStyle(MobileTheme.label2)
            }
        }
        .padding(.horizontal, MobileTheme.titleMargin)
    }
}

private struct GroupChatRow: View {
    let row: GroupChatRowState
    let now: Date

    var body: some View {
        HStack(spacing: 12) {
            GroupBadgeIcon(name: row.name, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(row.name).font(.body.weight(.semibold)).foregroundStyle(MobileTheme.label).lineLimit(1)
                    Text(GroupsText.memberCount(row.memberCount)).font(.caption2).foregroundStyle(MobileTheme.label2)
                    if row.muted {
                        Image(systemName: "bell.slash").font(.caption2).foregroundStyle(MobileTheme.label3)
                            .accessibilityLabel("알림 끔")
                    }
                }
                Text(row.lastLine ?? GroupsText.roomEmpty).font(.subheadline).foregroundStyle(MobileTheme.label2).lineLimit(1)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                if let at = row.lastAt {
                    Text(MobileRelativeTime.text(for: at, now: now)).font(.caption).foregroundStyle(MobileTheme.label2)
                }
                if row.unread > 0 {
                    Text("\(row.unread)").font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(row.muted ? MobileTheme.label3 : MobileTheme.accentFill))
                }
            }
        }
        .contentShape(Rectangle())
    }
}

/// 그룹 대화방(B안 ⑤ · MS-05·MS-06): 머리(아이콘 · 이름 · 인원 · 종) · '읽음 표시가 없는 방이에요' · 글 · 쓰기 칸(200자).
struct GroupChatRoomView: View {
    let groups: GroupsStore
    /// 보이는 방을 적는 곳(`visibleGroupChatID` — 그 방의 team_chat 푸시는 앞에서 띄우지 않는다).
    let router: MobileRouter
    let groupID: String
    let now: () -> Date

    @State private var draft = ""
    @State private var toast: String?

    var body: some View {
        let row = groups.chatRow(groupID)
        let messages = groups.roomMessages[groupID] ?? []
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        if groups.roomHasMore.contains(groupID) {
                            Button(GroupsText.loadOlder) { Task { await groups.loadOlder(groupID) } }
                                .font(.footnote.weight(.semibold))
                                .padding(.top, 8)
                        }
                        Text(GroupsText.noReadReceipts)
                            .font(.caption).foregroundStyle(MobileTheme.label2)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(MobileTheme.fill))
                            .padding(.top, 8)
                        if messages.isEmpty {
                            Text(GroupsText.roomEmpty).font(.subheadline).foregroundStyle(MobileTheme.label2).padding(.top, 40)
                        }
                        ForEach(messages) { message in
                            GroupChatBubble(message: message, now: now()) {
                                Task { await groups.resend(groupID, localID: message.id) }
                            }
                            .id(message.id)
                        }
                    }
                    .padding(.horizontal, MobileTheme.sideMargin)
                    .padding(.bottom, 12)
                }
                .onAppear { if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) } }
                .onChange(of: messages.count) { if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } } }
            }
            composer
        }
        .background(MobileTheme.background)
        .onAppear { router.visibleGroupChatID = groupID }
        // 방을 열면 최근 글을 서버에서 읽고 읽음으로 둔다(데모면 읽기 함수가 대화방 글을 주지 않아 픽스처 그대로).
        .task(id: groupID) { await groups.loadRoom(groupID, markRead: true) }
        .onDisappear { if router.visibleGroupChatID == groupID { router.visibleGroupChatID = nil } }
        .overlay(alignment: .top) {
            if let toast {
                Text(toast).font(.footnote.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Capsule().fill(Color.black.opacity(0.78)))
                    .padding(.top, 8)
                    .transition(.opacity)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                HStack(spacing: 8) {
                    GroupBadgeIcon(name: row?.name ?? "", size: 28)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(row?.name ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(GroupsText.roomSubtitle(memberCount: row?.memberCount ?? 0)).font(.caption2).foregroundStyle(MobileTheme.label2)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    guard let muted = groups.toggleRoomMute(groupID) else { return }
                    show(muted ? GroupsText.roomMuted : GroupsText.roomUnmuted)
                } label: {
                    Image(systemName: (row?.muted ?? false) ? "bell.slash" : "bell")
                }
                .accessibilityLabel((row?.muted ?? false) ? "이 방 알림 켜기" : "이 방 알림 끄기")
            }
            ToolbarItem(placement: .topBarTrailing) {
                // 대화방 ⋯ — '그룹 화면'(명세 3 들어오는 길 넷째).
                Menu {
                    Button(GroupsText.groupScreen, systemImage: "person.3") {
                        router.push(GroupDestination.home(groupID: groupID), on: router.selectedTab)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("대화방 메뉴")
            }
        }
    }

    private var composer: some View {
        HStack(spacing: 10) {
            Image(systemName: "photo").font(.title3).foregroundStyle(MobileTheme.label2)
                .accessibilityLabel(GroupsText.photoLabel)
            TextField(GroupsText.composerPlaceholder, text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Capsule().fill(MobileTheme.fill))
            Button {
                let text = draft
                draft = ""
                Task { if !(await groups.send(groupID, text: text, now: now())) { draft = text } }
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.title2)
                    .foregroundStyle(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? MobileTheme.label3 : MobileTheme.accent)
            }
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.count > GroupsText.messageLimit)
            .accessibilityLabel("보내기")
        }
        .padding(.horizontal, MobileTheme.sideMargin).padding(.vertical, 8)
        .background(MobileTheme.surface)
    }

    private func show(_ text: String) {
        withAnimation { toast = text }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            withAnimation { if toast == text { toast = nil } }
        }
    }
}

private struct GroupChatBubble: View {
    let message: GroupChatMessageState
    let now: Date
    var onResend: () -> Void = {}

    var body: some View {
        HStack(alignment: .bottom, spacing: 6) {
            if message.isMine { Spacer(minLength: 48) }
            VStack(alignment: message.isMine ? .trailing : .leading, spacing: 3) {
                if !message.isMine {
                    Text(GroupsRules.senderLabel(message)).font(.caption).foregroundStyle(MobileTheme.label2)
                }
                HStack(alignment: .bottom, spacing: 4) {
                    if message.isMine {
                        if message.sendFailed {
                            Button(action: onResend) {
                                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(MobileTheme.danger)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(GroupsText.sendFailed) · \(GroupsText.resend)")
                        } else {
                            stamp
                        }
                    }
                    content
                    if !message.isMine { stamp }
                }
            }
            if !message.isMine { Spacer(minLength: 48) }
        }
    }

    @ViewBuilder private var content: some View {
        switch message.kind {
        case .text(let text):
            Text(text)
                .font(.body)
                .foregroundStyle(message.isMine ? MobileTheme.onAccentFill : MobileTheme.label)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(message.isMine ? MobileTheme.accentFill : MobileTheme.bubbleIn))
                .opacity(message.isPending ? 0.6 : 1)
                .contextMenu {
                    Button("복사", systemImage: "doc.on.doc") { UIPasteboard.general.string = text }
                }
        case .photo:
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(MobileTheme.fill2)
                .frame(width: 180, height: 130)
                .overlay(Image(systemName: "photo").font(.title2).foregroundStyle(MobileTheme.label3))
        case .hiddenByOperator:
            Text(GroupsText.hiddenByOperator).font(.footnote.italic()).foregroundStyle(MobileTheme.label2)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(MobileTheme.separator))
        }
    }

    private var stamp: some View {
        Text(GroupsRules.clockStamp(message.sentAt)).font(.caption2).foregroundStyle(MobileTheme.label3)
    }
}
#endif
