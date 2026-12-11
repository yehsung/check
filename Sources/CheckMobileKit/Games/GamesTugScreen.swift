#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 줄다리기 1:1 폰 화면(맥 feat/aing-tug 와 같은 서버 · 같은 판정 — 대표 #d_xuZ8pQuBpRUh "다섯 가지 모두 추천대로").
// 로비(12-11 새 틀: 그림 띠 · 받은 신청 · 보낸 신청 · 연습 · 상대 고르기 · 순위 · 머리 책 = 규칙) → 판(세 판 두 판 · 20초 박자 당기기) → 결과. 구경 없음.
// 상태 · 판정 · 보고 · 방송은 전부 코어 `TugStore` 다. 이 파일은 그리기와 손짓(큰 [당기기] 단추 = 맥의 스페이스)만 한다.
struct GamesTugScreen: View {
    let store: GamesStore

    var body: some View {
        let tug = store.tug
        Group {
            if tug.match == nil {
                GamesTugLobby(store: store)
            } else {
                GamesTugMatchView(store: store)
            }
        }
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(TugNoticeText.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.tugScreenDidAppear() }
        .onDisappear { store.tugScreenDidDisappear() }
    }
}

// MARK: - 로비

/// 〔새 로비 12-11 · 대표 결재 #d_SsvLtxgNl7Wz · 4단계 로비 틀 §2-2〕 다른 1:1 게임과 같은 틀:
/// 머리 책(규칙 시트) → 게임 그림 띠(전적 · 내 루비) → 받은 신청 → 보낸 신청 → 연습(난이도 셋) → 상대 고르기 → 줄다리기 순위.
/// 옛 '내 전적 · 하는 법' 카드는 띠와 책으로 갔다. 판돈은 [신청]을 누른 뒤 고른다(판돈 시트 그대로).
struct GamesTugLobby: View {
    let store: GamesStore
    @State private var stakeTarget: TugUserRow?
    @State private var showsRules = false

    var body: some View {
        let tug = store.tug
        let blockedBy = store.tugEntryBlock
        let users = tug.visibleUsers
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                GamesLobbyHero(entryID: "tug", record: Self.record(tug), ruby: store.rubyBalance)
                if let notice = tug.notice {
                    InlineNotice(text: notice, kind: .info)
                }
                if let blockedBy, let line = ChessPhoneText.entryBlockHint(playing: blockedBy.text, blocked: .tug) {
                    InlineNotice(text: line, kind: .info)
                }
                if tug.updateRequired {
                    InlineNotice(text: TugNoticeText.updateRequired, kind: .error)
                }
                if !tug.visibleInvites.isEmpty {
                    let invites = tug.visibleInvites
                    SectionHeader(TugNoticeText.incomingHeading)
                    // 한 카드 안 줄(로비 틀) — 옛 신청마다 카드 한 장.
                    InsetGroup {
                        ForEach(Array(invites.enumerated()), id: \.element.id) { index, invite in
                            GamesTugInviteCard(store: store, invite: invite)
                            if index < invites.count - 1 {
                                Rectangle().fill(MobileTheme.separator).frame(height: MobileTheme.hairline)
                                    .padding(.leading, MobileTheme.cardPadding + 40 + MobileTheme.space3)
                            }
                        }
                    }
                }
                if let outgoing = tug.outgoing {
                    SectionHeader(TugNoticeText.outgoingHeading)
                    InsetGroup { GamesTugOutgoingRow(store: store, invite: outgoing) }
                }
                SectionHeader(YutTugLobbyText.practiceHeading)
                GamesTugPracticeCard(store: store)
                SectionHeader(YutTugLobbyText.tugPeopleHeading,
                              trailing: users.isEmpty ? .none : .text(YutTugLobbyText.peopleCount(users.count)))
                InsetGroup { self.users(blockedBy: blockedBy) }
                GamesTugRankingSection(store: store)
                    .id(Self.rankingAnchor)
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        #if DEBUG
        // 데모 `games/tug/bottom`(캡처): 순위가 오면 맨 아래까지 내린다.
        .task(id: tug.ranking?.rows?.count ?? 0) {
            guard (tug.ranking?.rows?.count ?? 0) > 0, store.demoPhone1018Route?.scrollsLobbyToBottom == true else { return }
            try? await Task.sleep(for: .milliseconds(400))
            proxy.scrollTo(Self.rankingAnchor, anchor: .bottom)
        }
        #endif
        }
        .refreshable { await tug.refreshLobby() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                GamesRulesBookButton(label: YutTugLobbyText.tugRulesTitle) { showsRules = true }
            }
        }
        .sheet(isPresented: $showsRules) {
            GamesRulesListSheet(title: YutTugLobbyText.tugRulesTitle, lines: YutTugLobbyText.tugRules(pull: YutTugLobbyText.tugPullPhone))
        }
        .sheet(item: $stakeTarget) { user in
            GamesTugStakeSheet(store: store, target: user)
        }
    }

    private static let rankingAnchor = "tug-ranking"

    /// 그림 띠 왼쪽 아래 전적 딱지('6승 2패 1무'). 로비 응답 전이면 딱지 없음.
    static func record(_ tug: TugStore) -> String? {
        guard let me = tug.lobby?.me, let wins = me.wins else { return nil }
        return TugNoticeText.record(wins: wins, losses: me.losses ?? 0, draws: me.draws ?? 0)
    }

    @ViewBuilder
    private func users(blockedBy: GamesBusyGame?) -> some View {
        let tug = store.tug
        let users = tug.visibleUsers
        if users.isEmpty {
            Text(tug.lobby == nil ? GamesTugPhoneText.loadingUsers : TugNoticeText.noPeople)
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MobileTheme.cardPadding)
        } else {
            ForEach(Array(users.enumerated()), id: \.element.id) { offset, user in
                let enabled = user.canBeChallenged && blockedBy == nil && tug.outgoing == nil && !tug.isWorking && !tug.updateRequired
                GroupRow(divider: offset == users.count - 1 ? .none : .inset(MobileTheme.cardPadding + 40 + MobileTheme.space3), minHeight: 64) {
                    PersonAvatar(name: user.name, colorSeed: user.id, status: user.isWorking == true ? .working : nil,
                                 url: user.avatarUrl.flatMap(URL.init(string:)), userID: user.id, size: 40,
                                 characterHint: user.character)
                    VStack(alignment: .leading, spacing: 1) {
                        PersonName(user.name)
                        GamesYutTugStatusLine(text: GamesTugPhoneText.userStatus(user), working: user.isWorking == true && user.canBeChallenged)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 8)
                    AingButton(TugNoticeText.challenge, kind: enabled ? .tinted : .gray, size: .sm) {
                        stakeTarget = user
                    }
                    .disabled(!enabled)
                    .fixedSize()
                }
                .opacity(GamesTugPhoneText.userOpacity(user))   // 〔GGL §6-1〕 이 게임을 못 하는 사람 — 줄째 흐리게(맨 뒤 정렬은 코어 `visibleUsers`)
            }
        }
    }
}

/// 상대 · 부를 사람 줄 둘째 줄 — 근무 중이면 초록 점 + 초록 글(다른 1:1 로비의 '● 근무 중'), 그 밖은 `label2`.
struct GamesYutTugStatusLine: View {
    let text: String
    let working: Bool

    var body: some View {
        HStack(spacing: 5) {
            if working {
                Circle().fill(MobileTheme.working).frame(width: 6, height: 6).accessibilityHidden(true)
            }
            Text(text)
                .font(MobileTheme.rowSubtitle)
                .foregroundStyle(working ? MobileTheme.working : MobileTheme.label2)
                .lineLimit(1)
        }
    }
}

/// 연습 카드(축구 연습 카드와 같은 꼴): 로봇 아잉 줄 · 난이도 세 칸(이름 + 컴퓨터가 얼마나 놓치나) · [연습 시작].
/// 그룹이 줄다리기를 막았으면 자물쇠 한 줄 + 단추 꺼짐(코어 `startPractice` 도 막는다).
struct GamesTugPracticeCard: View {
    let store: GamesStore

    var body: some View {
        @Bindable var tug = store.tug
        let lock = store.gameBlocks.reason(GameBlockKey.tug)
        InsetGroup {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: MobileTheme.space3) {
                    CharacterPortrait(id: "robot", mood: .plain, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(YutTugLobbyText.tugPracticeTitle)
                            .font(MobileTheme.type15Strong)
                            .foregroundStyle(MobileTheme.label)
                        if let lock {
                            Label(lock, systemImage: "lock.fill")
                                .font(MobileTheme.type13)
                                .foregroundStyle(MobileTheme.label2)
                        } else {
                            Text(YutTugLobbyText.tugPracticeLine)
                                .font(MobileTheme.type13)
                                .foregroundStyle(MobileTheme.label2)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                GamesLevelPicker(options: TugBotLevel.allCases, selection: $tug.practiceLevel,
                                 name: { TugNoticeText.levelName($0) }, hint: { YutTugLobbyText.tugLevelHint($0) })
                AingButton(YutTugLobbyText.tugPracticeStart, kind: .gray, size: .md, fillsWidth: true) {
                    tug.startPractice()
                }
                .disabled(store.tugEntryBlock != nil || lock != nil)
            }
            .padding(MobileTheme.cardPadding)
        }
    }
}

/// 난이도 세 칸(새 디자인 §2-2 연습 카드): 높이 58 · 모서리 18 · `fill` 바탕 + 테 · 칸마다 이름 15/600 + 설명 11 `label3`.
/// 고른 칸 = `tabPill` 바탕 + 이름 `accent`.
struct GamesLevelPicker<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let name: (Option) -> String
    let hint: (Option) -> String

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let picked = option == selection
                Button { selection = option } label: {
                    VStack(spacing: 1) {
                        Text(name(option))
                            .font(MobileTheme.type15Strong)
                            .foregroundStyle(picked ? MobileTheme.accent : MobileTheme.label)
                        Text(hint(option))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(MobileTheme.label3Text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(picked ? MobileTheme.tabPill : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(MobileTheme.fill))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(MobileTheme.separator, lineWidth: MobileTheme.hairline))
    }
}

/// 받은 신청 한 줄(로비 틀 `GamesLobbyInviteRow` — 얼굴 40 · 이름 · '💎 5 · 이기면 +5 · 42초' · [거절][수락]). 수락하면 판으로 넘어간다.
struct GamesTugInviteCard: View {
    let store: GamesStore
    let invite: TugInviteRow

    var body: some View {
        let tug = store.tug
        let name = TugNoticeText.displayName(invite.from?.displayName)
        let canAccept = store.tugEntryBlock == nil && !tug.isWorking && !tug.updateRequired
            && (store.rubyBalance.map { $0 >= invite.stake } ?? true)
        GamesLobbyInviteRow {
            PersonAvatar(name: name, colorSeed: invite.from?.id ?? invite.matchId, url: tug.photoURL(invite.from), userID: invite.from?.id, size: 40,
                         characterHint: invite.from?.character)
        } texts: {
            VStack(alignment: .leading, spacing: 1) {
                PersonName(name)
                HStack(spacing: 0) {
                    GamesStakeLine(stake: invite.stake, prefix: nil, suffix: nil)
                    if invite.stake > 0 { Text(" · " + YutTugLobbyText.tugWinLine(stake: invite.stake)) }
                    GamesTugRemaining(store: tug, expiresAtMs: invite.expiresAtMs)
                }
                .font(MobileTheme.rowSubtitle)
                .foregroundStyle(MobileTheme.label2)
                .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
        } decline: {
            AingButton(TugNoticeText.decline, kind: .gray, size: .sm) {
                Task { await tug.respond(matchID: invite.matchId, accept: false) }
            }
            .disabled(tug.isWorking)
        } accept: {
            AingButton(TugNoticeText.accept, kind: .filled, size: .sm) {
                Task { await tug.respond(matchID: invite.matchId, accept: true) }
            }
            .disabled(!canAccept)
        }
    }
}

/// 보낸 신청 한 줄 — 얼굴 40 · 이름 · '💎 3 · 답을 기다려요 · 42초' · [취소].
struct GamesTugOutgoingRow: View {
    let store: GamesStore
    let invite: TugInviteRow

    var body: some View {
        let tug = store.tug
        let name = TugNoticeText.displayName(invite.to?.displayName)
        GroupRow(divider: .none, minHeight: 64) {
            PersonAvatar(name: name, colorSeed: invite.to?.id ?? invite.matchId, url: tug.photoURL(invite.to), userID: invite.to?.id, size: 40,
                         characterHint: invite.to?.character)
            VStack(alignment: .leading, spacing: 1) {
                PersonName(name)
                HStack(spacing: 0) {
                    GamesStakeLine(stake: invite.stake, prefix: nil, suffix: nil)
                    Text(" · " + YutTugLobbyText.tugWaitingAnswer)
                    GamesTugRemaining(store: tug, expiresAtMs: invite.expiresAtMs)
                }
                .font(MobileTheme.rowSubtitle)
                .foregroundStyle(MobileTheme.label2)
                .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            AingButton(TugNoticeText.cancel, kind: .gray, size: .sm) {
                Task { await tug.cancelChallenge() }
            }
            .disabled(tug.isWorking)
            .fixedSize()
        }
    }
}

/// " · 42초"(1초마다 — 서버 시각 추정으로).
struct GamesTugRemaining: View {
    let store: TugStore
    let expiresAtMs: Double?

    var body: some View {
        if let expiresAtMs {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(" · \(max(0, Int(((expiresAtMs - store.estimatedServerNowMs) / 1000).rounded(.up))))초")
                    .monospacedDigit()
            }
        }
    }
}

/// 판돈 고르기(서버가 준 목록 — 그룹 모드면 '판돈 없이' 포함) → 신청. 잔액이 모자라는 칸은 흐리다(서버도 막는다).
struct GamesTugStakeSheet: View {
    let store: GamesStore
    let target: TugUserRow

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Int?

    var body: some View {
        let tug = store.tug
        let balance = store.rubyBalance
        VStack(spacing: 0) {
            SheetHeader(TugNoticeText.stakeHeading, subtitle: GamesTugPhoneText.stakePromptTitle(target.name), onClose: { dismiss() })
            VStack(alignment: .leading, spacing: MobileTheme.space4) {
                HStack(spacing: 10) {
                    ForEach(tug.stakes, id: \.self) { stake in
                        let affordable = stake == 0 || (balance.map { $0 >= stake } ?? true)
                        Button { selected = stake } label: {
                            VStack(spacing: 4) {
                                if stake == 0 {
                                    Text(DuelGroupText.stakeFree).font(.title3.weight(.bold))
                                } else {
                                    HStack(spacing: 3) {
                                        RubyIcon(size: 16)
                                        Text("\(stake)").font(.title3.weight(.bold)).monospacedDigit()
                                    }
                                    Text("이기면 +\(stake)").font(.caption).foregroundStyle(MobileTheme.label2)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 72)
                            .background(RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous)
                                .fill(selected == stake ? MobileTheme.accentTint : MobileTheme.surface))
                            .overlay(RoundedRectangle(cornerRadius: MobileTheme.tileRadius, style: .continuous)
                                .strokeBorder(selected == stake ? MobileTheme.accent : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .disabled(!affordable)
                        .opacity(affordable ? 1 : 0.45)
                        .accessibilityLabel(Text(stake == 0 ? DuelGroupText.stakeFree : "판돈 \(stake)"))
                    }
                }
                Text(GamesTugPhoneText.stakeNote)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                Spacer(minLength: 0)
            }
            .padding(MobileTheme.sideMargin)
            AingButton(selected.map { GamesTugPhoneText.challengeWithStake($0) } ?? GamesTugPhoneText.stakePromptCaption,
                       kind: .filled, size: .lg, fillsWidth: true) {
                guard let stake = selected else { return }
                dismiss()
                tug.selectedStake = stake
                Task { await tug.challenge(userID: target.id) }
            }
            .disabled(selected == nil || store.tugEntryBlock != nil || tug.isWorking)
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.bottom, MobileTheme.space4)
        }
        .presentationDetents([.medium])
    }
}

/// 줄다리기 순위(승점 = 이긴 판 − 진 판 · 맥과 같은 서버 `tug_ranking`) — 다른 1:1 게임과 같은 공용 순위 줄.
struct GamesTugRankingSection: View {
    let store: GamesStore

    var body: some View {
        let tug = store.tug
        VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            SectionHeader(YutTugLobbyText.tugRankingHeading, trailing: .text(YutTugLobbyText.tugRankingRule))
            InsetGroup {
                if let rows = tug.ranking?.rows, !rows.isEmpty {
                    let top = Array(rows.prefix(20))
                    let mine = tug.myUserID?.lowercased()
                    ForEach(Array(top.enumerated()), id: \.element.id) { offset, row in
                        GamesSimpleRankRow(rank: row.rank, name: row.name, id: row.id,
                                           url: row.avatarUrl.flatMap(URL.init(string:)), characterID: row.character,
                                           value: GamesTugPhoneText.signedPoints(row.points),
                                           detail: GamesTugPhoneText.rankRecord(row),
                                           isMe: row.id.lowercased() == mine, isLast: offset == top.count - 1)
                    }
                } else {
                    Text(tug.ranking == nil ? GamesTugPhoneText.rankLoading : TugNoticeText.rankingEmpty)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(MobileTheme.cardPadding)
                }
            }
        }
        .task { await tug.loadRanking() }
    }
}
#endif
