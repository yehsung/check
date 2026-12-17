#if os(iOS)
import CheckCore
import SwiftUI

// 아잉 줄다리기 1:1 폰 화면(맥 feat/aing-tug 와 같은 서버 · 같은 판정 — 대표 #d_xuZ8pQuBpRUh "다섯 가지 모두 추천대로").
// 로비(받은 신청 · 보낸 신청 · 연습 · 판돈 · 신청할 사람 · 전적 · 순위) → 판(카운트다운 · 20초 박자 당기기) → 결과. 구경 없음.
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

struct GamesTugLobby: View {
    let store: GamesStore
    @State private var stakeTarget: TugUserRow?

    var body: some View {
        let tug = store.tug
        let blockedBy = store.tugEntryBlock
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                Text(TugNoticeText.tagline)
                    .font(.footnote)
                    .foregroundStyle(MobileTheme.label2)
                    .padding(.horizontal, MobileTheme.titleMargin - MobileTheme.sideMargin)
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
                    SectionHeader(TugNoticeText.incomingHeading)
                    ForEach(tug.visibleInvites) { invite in
                        InsetGroup { GamesTugInviteCard(store: store, invite: invite) }
                    }
                }
                if let outgoing = tug.outgoing {
                    SectionHeader(TugNoticeText.outgoingHeading)
                    InsetGroup { GamesTugOutgoingRow(store: store, invite: outgoing) }
                }
                SectionHeader(TugNoticeText.practiceHeading)
                InsetGroup { practice }
                SectionHeader(TugNoticeText.peopleHeading)
                InsetGroup { users(blockedBy: blockedBy) }
                SectionHeader(GamesTugPhoneText.recordTitle)
                InsetGroup {
                    VStack(alignment: .leading, spacing: 8) {
                        if let me = tug.lobby?.me, let wins = me.wins {
                            Text(TugNoticeText.record(wins: wins, losses: me.losses ?? 0, draws: me.draws ?? 0))
                                .font(.headline)
                                .monospacedDigit()
                        }
                        Text(GamesTugPhoneText.howTo)
                            .font(.footnote)
                            .foregroundStyle(MobileTheme.label2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(MobileTheme.cardPadding)
                }
                GamesTugRankingSection(store: store)
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .refreshable { await tug.refreshLobby() }
        .sheet(item: $stakeTarget) { user in
            GamesTugStakeSheet(store: store, target: user)
        }
    }

    private var practice: some View {
        @Bindable var tug = store.tug
        return VStack(alignment: .leading, spacing: 10) {
            Text(TugNoticeText.practiceNote)
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
            GamesTugChoiceRow(options: TugBotLevel.allCases, selection: $tug.practiceLevel) { TugNoticeText.levelName($0) }
            AingButton(GamesTugPhoneText.startPractice, kind: .tinted, size: .md, fillsWidth: true) {
                tug.startPractice()
            }
            .disabled(store.tugEntryBlock != nil)
        }
        .padding(MobileTheme.cardPadding)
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
                GroupRow(divider: offset == users.count - 1 ? .none : .inset(MobileTheme.cardPadding + 36 + MobileTheme.space3), minHeight: 56) {
                    PersonAvatar(name: user.name, colorSeed: user.id, status: user.isWorking == true ? .working : nil,
                                 url: user.avatarUrl.flatMap(URL.init(string:)), userID: user.id, size: 36,
                                 characterHint: user.character)
                    VStack(alignment: .leading, spacing: 1) {
                        PersonName(user.name)
                        Text(GamesTugPhoneText.userStatus(user))
                            .font(MobileTheme.rowSubtitle)
                            .foregroundStyle(MobileTheme.label2)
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

/// 받은 신청 한 장(수락 · 거절). 수락하면 판으로 넘어간다(코어가 `match` 를 세운다).
struct GamesTugInviteCard: View {
    let store: GamesStore
    let invite: TugInviteRow

    var body: some View {
        let tug = store.tug
        let name = TugNoticeText.displayName(invite.from?.displayName)
        let canAccept = store.tugEntryBlock == nil && !tug.isWorking && !tug.updateRequired
            && (store.rubyBalance.map { $0 >= invite.stake } ?? true)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: MobileTheme.space3) {
                PersonAvatar(name: name, colorSeed: invite.from?.id ?? invite.matchId, url: tug.photoURL(invite.from), userID: invite.from?.id, size: 44,
                             characterHint: invite.from?.character)
                VStack(alignment: .leading, spacing: 1) {
                    PersonName(GamesTugPhoneText.incomingFrom(name))
                    HStack(spacing: 0) {
                        Text(TugNoticeText.bannerSubtitle(stake: invite.stake))
                        GamesTugRemaining(store: tug, expiresAtMs: invite.expiresAtMs)
                    }
                    .font(MobileTheme.rowSubtitle)
                    .foregroundStyle(MobileTheme.label2)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                AingButton(TugNoticeText.decline, kind: .gray, size: .md, fillsWidth: true) {
                    Task { await tug.respond(matchID: invite.matchId, accept: false) }
                }
                .disabled(tug.isWorking)
                AingButton(TugNoticeText.accept, kind: .filled, size: .md, fillsWidth: true) {
                    Task { await tug.respond(matchID: invite.matchId, accept: true) }
                }
                .disabled(!canAccept)
            }
        }
        .padding(MobileTheme.cardPadding)
    }
}

/// 보낸 신청 한 줄(취소).
struct GamesTugOutgoingRow: View {
    let store: GamesStore
    let invite: TugInviteRow

    var body: some View {
        let tug = store.tug
        let name = TugNoticeText.displayName(invite.to?.displayName)
        GroupRow(divider: .none, minHeight: 56) {
            PersonAvatar(name: name, colorSeed: invite.to?.id ?? invite.matchId, url: tug.photoURL(invite.to), userID: invite.to?.id, size: 36,
                         characterHint: invite.to?.character)
            VStack(alignment: .leading, spacing: 1) {
                Text(TugNoticeText.waitingFor(name))
                    .font(MobileTheme.rowTitle)
                    .foregroundStyle(MobileTheme.label)
                    .lineLimit(1)
                HStack(spacing: 0) {
                    Text(TugNoticeText.stake(invite.stake))
                    GamesTugRemaining(store: tug, expiresAtMs: invite.expiresAtMs)
                }
                .font(MobileTheme.rowSubtitle)
                .foregroundStyle(MobileTheme.label2)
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

/// " · 42초 남음"(1초마다 — 서버 시각 추정으로).
struct GamesTugRemaining: View {
    let store: TugStore
    let expiresAtMs: Double?

    var body: some View {
        if let expiresAtMs {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                Text(" · " + TugNoticeText.expiresIn(Int(((expiresAtMs - store.estimatedServerNowMs) / 1000).rounded(.up))))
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

/// 순위(승점 = 이긴 판 − 진 판) — 맥과 같은 서버(`tug_ranking`).
struct GamesTugRankingSection: View {
    let store: GamesStore

    var body: some View {
        let tug = store.tug
        VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
            SectionHeader(TugNoticeText.rankingHeading, trailing: .text(TugNoticeText.rankingRule))
            InsetGroup {
                if let rows = tug.ranking?.rows, !rows.isEmpty {
                    let top = Array(rows.prefix(20))
                    ForEach(Array(top.enumerated()), id: \.element.id) { offset, row in
                        GroupRow(divider: offset == top.count - 1 ? .none : .inset(MobileTheme.cardPadding), minHeight: 48) {
                            Text("\(row.rank)")
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                                .frame(width: 28)
                            PersonAvatar(name: row.name, colorSeed: row.id, url: row.avatarUrl.flatMap(URL.init(string:)), userID: row.id,
                                         size: 28, characterHint: row.character)
                            PersonName(row.name)
                            Spacer(minLength: 8)
                            Text(GamesTugPhoneText.points(row.points))
                                .font(.footnote.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(MobileTheme.label2)
                        }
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

/// 고르기 줄(캡슐 단추) — 연습 세기.
struct GamesTugChoiceRow<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { option in
                let picked = option == selection
                Button { selection = option } label: {
                    Text(label(option))
                        .font(.subheadline.weight(picked ? .bold : .medium))
                        .foregroundStyle(picked ? Color.white : MobileTheme.label)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(Capsule().fill(picked ? MobileTheme.accent : MobileTheme.surface))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
        }
    }
}
#endif
