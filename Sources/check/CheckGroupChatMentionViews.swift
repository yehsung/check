import AppKit
import CheckCore
import SwiftUI

// 그룹 대화방 '@이름' 부르기 — 맥 화면(0.4.5). 흐름은 `WorkTimerStoreGroupChatMentions.swift`, 규칙 · 글자는 공용(`GroupChatMentionRules` ·
// `GroupChatMentionText`). 모양은 안드로이드 판 13(.claude/chat-asks-1206/android-mention-done.md)을 맥 크기로 옮겼다:
//   · 고르기 목록 = 입력줄 바로 위 둥근 상자 · 얼굴 + 이름 줄 · 4줄 보이고 넘치면 스크롤 · 10명이 차면 맨 위 한 줄 안내 + 새 사람 줄은 흐리게.
//     줄 높이 · 얼굴 · 모서리는 맥 팝오버 크기(34 · 22 · 12 — 폰은 44 · 28 · 18).
//   · 받은 말풍선의 `@이름` = 링크 색 · 반굵게, 내 말풍선 = 굵게(색 그대로) — `ChatMarkdownText.applyMentions`.
//   · 나를 부른 말풍선 = 금색 테두리 1.5.

enum GroupChatMentionStyle {
    /// 나를 부른 말풍선 테두리(뽑기 창의 어두운 바탕 금색과 같은 값 #FFD24A).
    static let gold = Color(red: 0xFF / 255, green: 0xD2 / 255, blue: 0x4A / 255)
    static let borderWidth: CGFloat = 1.5
    static let rowHeight: CGFloat = 34
    static let faceSize: CGFloat = 22
    static let visibleRows = 4
    static let corner: CGFloat = 12
}

/// 안 읽은 수 배지 앞 '@'(강조색 굵게 — 나를 부른 안 읽은 글이 있다). 읽어 주기는 줄 · 단추 말 꼬리(`GroupChatMentionText.listTail`)가 맡는다.
struct GroupChatCallsMeMark: View {
    var body: some View {
        Text("@")
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(CheckTheme.accent)
            .fixedSize()
            .accessibilityHidden(true)
    }
}

/// 말풍선의 보이스오버: 칠한 이름마다 "프로필 보기: @이름" 동작 · 나를 부른 글이면 "나를 불렀어요".
struct GroupChatMentionActions: ViewModifier {
    let shown: String
    let raw: String
    let mentions: [GroupChatMention]
    let isMine: Bool
    let format: ChatMarkdownFormat
    let callsMe: Bool
    let onOpen: ((String) -> Void)?

    func body(content: Content) -> some View {
        let named = actions
        content
            .accessibilityValue(callsMe ? Text(GroupChatMentionText.mentionsMe) : Text(""))
            .accessibilityActions {
                ForEach(named.indices, id: \.self) { index in
                    let item = named[index]
                    Button(GroupChatMentionText.openProfile(item.name)) { onOpen?(item.userID) }
                }
            }
    }

    /// 칠한 자리의 글자(그린 글 기준 — 본문 글자 그대로) · 사람. 누를 곳이 없으면(`onOpen` nil) 동작도 없다.
    private var actions: [(userID: String, name: String)] {
        guard onOpen != nil, !mentions.isEmpty else { return [] }
        let text = NSMutableAttributedString(attributedString: ChatMarkdownText.nsAttributed(shown, isMine: isMine, format: format))
        let drawn = text.string as NSString
        return ChatMarkdownText.applyMentions(to: text, raw: raw, mentions: mentions, isMine: isMine).map {
            (userID: $0.userID, name: drawn.substring(with: $0.nsRange))
        }
    }
}

/// '@' 고르기 목록 — 입력줄 바로 위(글 목록 자리의 바닥)에 뜬다. ↑ ↓ ↩ ⇥ ⎋ 는 작성 칸이 받아 스토어로 넘긴다(`groupChatMentionKey`).
struct GroupChatMentionPicker: View {
    let store: WorkTimerStore

    var body: some View {
        let list = store.groupChatMentionCandidates
        let full = store.groupChatMentionsFull
        let highlight = min(store.groupChat.mentionHighlight, max(list.count - 1, 0))
        VStack(alignment: .leading, spacing: 0) {
            if full {
                Text(GroupChatMentionText.tooMany)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.secondaryText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
            }
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: list.count > GroupChatMentionStyle.visibleRows) {
                    VStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.element.userID) { index, candidate in
                            row(candidate, highlighted: index == highlight, selectable: store.groupChatMentionSelectable(candidate))
                                .id(candidate.userID)
                        }
                    }
                }
                .frame(height: GroupChatMentionStyle.rowHeight * CGFloat(min(list.count, GroupChatMentionStyle.visibleRows)))
                .onChange(of: highlight) { _, index in
                    guard list.indices.contains(index) else { return }
                    proxy.scrollTo(list[index].userID)
                }
            }
        }
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: GroupChatMentionStyle.corner, style: .continuous)
                .fill(CheckTheme.panelElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: GroupChatMentionStyle.corner, style: .continuous)
                .strokeBorder(CheckTheme.border, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
    }

    private func row(_ candidate: GroupChatMentionCandidate, highlighted: Bool, selectable: Bool) -> some View {
        Button {
            store.pickGroupChatMention(candidate)
        } label: {
            HStack(spacing: 8) {
                CheckAvatarView(name: candidate.name, userID: candidate.userID,
                                avatarURL: candidate.avatarURL.flatMap(URL.init(string:)), size: GroupChatMentionStyle.faceSize,
                                characterHint: candidate.character)
                    .accessibilityHidden(true)
                Text(candidate.name)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: GroupChatMentionStyle.rowHeight)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(highlighted && selectable ? CheckTheme.accent.opacity(0.22) : Color.clear)
                    .padding(.horizontal, 4)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!selectable)
        .opacity(selectable ? 1 : 0.4)
        .accessibilityLabel(candidate.name)
    }
}
