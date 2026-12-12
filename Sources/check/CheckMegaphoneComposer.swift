import AppKit
import SwiftUI
import CheckCore

// MARK: - 확성기 쓰기 화면 (셋째 판 2026-12-12 · 인계 4-2-1 — 그룹 · 글 · 보내기만)
//
// 예전(v0.3.51~)에는 상점 '소모품' 구획 아래 캐릭터 구획과 구매 바 자리를 빌려 섰다. 셋째 판은 '‹ 확성기 · 💎30' 이라는 **따로 된 한 화면**
// 이다 — 상점 [소모품]의 확성기 카드가 열고(`toggleMegaphoneComposer`), `CheckMenuView` 의 상점 갈래가 `isMegaphoneScreenShowing` 이면
// 상점 대신 이 화면을 그린다(상점 안의 보기라 하위 패널 깃발이 아니다 — 토큰 행 게이트는 상점 깃발이 센다). ‹ 는 상점으로 돌아간다.
//
// 화면에는 그룹 칩(둘 이상일 때) · 글 칸 · 보내기 판만 있다(대표 5번 · 상시 규칙 '정보를 늘어놓지 않는다'):
//   · 지난 확성기 목록과 '지난 확성기 ›' 문은 맥 어디에도 없다(신고 · 차단 · 그룹에서 내리기는 받는 배너 ··· — `WorkTimerStoreMegaphoneBannerMenu`).
//   · 그룹이 하나일 때 칩 자리에 서던 설명 줄은 뺐다(사람 수는 보내기 판이 말한다). 개인 모드에서 막힌 까닭(주황)만 그 자리에 남는다.
//   · '지금 보내면 46명의 화면에 떠요 · 18/198' 줄을 없앴다 — 사람 수는 보내기 판 한 줄 '46명의 화면에 떠요', 글자 수는 글 칸 안 오른쪽 아래.
//   · 보내기 판 첫 줄 '아잉 스터디에 보내기'는 뺐다(위 파란 칩과 [보내기]가 같은 말).
//
// 흐름(2단 확인 — 상점 구매와 같은 규약)은 그대로다: 글 → [보내기] → "루비 30개로 N명에게 보낼까요?" → [보내기] → 결과 한 줄.
// 판정·문구·요청 id 는 전부 코어 `MegaphoneStore`(폰과 한 벌)에 있고, 이 파일은 그리기와 **조합 확정**만 한다:
// 버튼 · ‹ 모두 `FeedbackReplySend.commitThenSend(slot: .megaphone)` 를 지난다 — 한글 마지막 음절이 조합 중인 채로 나가면
// 루비짜리 문장이 잘린 채 모두에게 간다(답장 칸 v0.3.14 · 별명 칸 v0.3.15 와 같은 결함 종).
//
// ⚠️ 입력칸은 `TextField` 다 — `ImageRenderer` 는 그 자리에 노란 상자를 그린다(렌더 테스트는 그 상자를 **입력칸 자리**로 센다).

/// 확성기 쓰기 화면 한 장(머리 '‹ 확성기 · 💎30' + 본문). 상점 자리에 선다.
struct CheckMegaphonePanel: View {
    @Bindable var store: WorkTimerStore
    let onBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            PanelDivider()
            MegaphoneComposer(store: store)
        }
        .padding(12)
        .pagePanelStyle()
    }

    private var header: some View {
        HStack(spacing: 8) {
            // ‹ 로 입력칸이 내려가기 전에 조합 중인 한글을 확정한다(두 버튼과 같은 문 — 돌아와서 쓰던 글의 마지막 글자가 빠지지 않게).
            IconButton(icon: "chevron.left", help: "뒤로") {
                FeedbackReplySend.commitThenSend(slot: .megaphone) { onBack() }
            }
            Text(MegaphoneText.title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(CheckTheme.primaryText)
                .lineLimit(1)
            Spacer(minLength: 0)
            // 값은 서버가 말한다(`megaphone_info` — 지금 30). 모르면 칩을 세우지 않는다(지어내지 않는다).
            if let price = store.megaphone.price {
                RubyBalanceChip(balance: price)
            }
        }
        .frame(height: 27)
    }
}

/// 쓰기 화면 본문 — 그룹 칩 · 글 칸 · 보내기 판.
struct MegaphoneComposer: View {
    @Bindable var store: WorkTimerStore

    /// 글 칸 높이(pt — 시안 `mfld3` 112). 글자 수는 칸 안 오른쪽 아래에 선다.
    static let fieldHeight: CGFloat = 112
    /// 글자 수가 서는 칸 아래 몫(글이 그 줄을 덮지 않게 비워 둔다).
    static let counterInset: CGFloat = 20

    var body: some View {
        let mega = store.megaphone
        VStack(alignment: .leading, spacing: 8) {
            if store.showsMegaphoneGroupPicker {
                // 그룹 개편(MG-01): 보낼 그룹 칩(둘 이상일 때). 고른 칩이 파랗게 서서 '어디로 가는지'를 말한다.
                MegaphoneGroupChips(store: store)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if store.megaphoneBlockedForPersonal {
                // 개인 모드에서 막힌 까닭(주황)만 남긴다 — 왜 [보내기]가 안 눌리는지의 답이다.
                Text(store.megaphoneExplainerText)
                    .font(.caption2)
                    .foregroundStyle(CheckTheme.pending)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            field(mega)
            bar(mega)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private func field(_ mega: MegaphoneStore) -> some View {
        TextField(store.megaphonePlaceholderText,
                  text: Binding(get: { mega.draft }, set: { mega.setDraft($0) }),
                  axis: .vertical)
            .textFieldStyle(.plain)
            .font(.caption)
            .foregroundStyle(CheckTheme.primaryText)
            .tint(CheckTheme.accent)
            .lineLimit(6)
            .disabled(mega.isSending)
            .padding(.horizontal, 10)
            .padding(.top, 7)
            .padding(.bottom, Self.counterInset)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .frame(height: Self.fieldHeight, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(CheckTheme.fieldFill))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(mega.isOverLength ? CheckTheme.danger : CheckTheme.border, lineWidth: 1))
            .overlay(alignment: .bottomTrailing) {
                // 서버와 같은 눈금(코드포인트) — 그래핌으로 세면 클라가 통과시킨 글을 서버가 too_long 으로 거절한다.
                Text(mega.counterText)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(mega.isOverLength ? CheckTheme.danger : CheckTheme.secondaryText)
                    .fixedSize()
                    .padding(.trailing, 9)
                    .padding(.bottom, 6)
                    .allowsHitTesting(false)
            }
            // 이 칸이 선 창을 조합 확정 문에 알려 준다(두 버튼의 첫 줄이 이 창의 조합을 확정한다).
            .background(FeedbackReplyWindowAnchor(slot: .megaphone).frame(width: 0, height: 0))
            // Return = 첫 단계(확인으로 가기). 바로 보내지 않는다 — 루비는 되돌릴 수 없다.
            .onSubmit { FeedbackReplySend.commitThenSend(slot: .megaphone) { mega.requestSend() } }
            .accessibilityLabel("확성기 할 말")
    }

    /// 보내기 판 — 상점 구매 바와 **같은 높이·모양**(`CheckShopPanel.purchaseBarHeight`). 높이를 상태에 안 맡긴다.
    @ViewBuilder
    private func bar(_ mega: MegaphoneStore) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(Self.barTitle(mega, now: mega.clock()))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CheckTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                // 둘째 줄은 결과 · 거절 · 확인 단계 경고가 있을 때만 선다(평소엔 한 줄 — 판 높이는 그대로).
                if let detail = Self.barDetail(mega) {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(mega.noticeIsError ? CheckTheme.danger : CheckTheme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
            Spacer(minLength: 6)
            if mega.isConfirming {
                Button {
                    mega.cancelConfirm()
                } label: {
                    Text(MegaphoneText.cancelButton)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(CheckTheme.secondaryText)
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(Capsule().strokeBorder(CheckTheme.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .disabled(mega.isSending)
                BuyButton(title: mega.isSending ? "…" : MegaphoneText.sendButton, enabled: !mega.isSending) {
                    // ★ 실제 요청은 이 한 줄뿐이다(confirmSend). 확정이 글을 바꾸면 확인 단계가 풀려 아무것도 안 나간다 —
                    //   확인한 글과 보낼 글이 다르면 다시 확인받는 것이 맞다.
                    FeedbackReplySend.commitThenSend(slot: .megaphone) { mega.confirmSend() }
                }
            } else {
                BuyButton(title: mega.isSending ? "…" : MegaphoneText.sendButton,
                          enabled: mega.canRequestSend && !store.megaphoneBlockedForPersonal) {
                    FeedbackReplySend.commitThenSend(slot: .megaphone) { mega.requestSend() }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: CheckShopPanel.purchaseBarHeight)
        .padding(.horizontal, 10)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(CheckTheme.trackFill)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(mega.isConfirming ? CheckTheme.accent : CheckTheme.border,
                                      lineWidth: mega.isConfirming ? 2 : 1)
                }
        }
    }

    /// 판 첫 줄(순수). 확인 단계면 질문, 아니면 받을 사람 한 줄('46명의 화면에 떠요') — 값을 아직 모르거나 기다리는 중이면 그 말.
    @MainActor
    static func barTitle(_ mega: MegaphoneStore, now: Date) -> String {
        if mega.isConfirming, let question = mega.confirmQuestion { return question }
        return reachLine(mega, now: now)
    }

    /// 받을 사람 한 줄. 보낼 수 있는 때는 '46명의 화면에 떠요'(셋째 판 — '지금 보내면'을 뺀 한 줄), 아니면 코어의 정보 줄 그대로
    /// (불러오는 중 · 기다림 · 받을 사람 없음 · 꺼짐).
    @MainActor
    static func reachLine(_ mega: MegaphoneStore, now: Date) -> String {
        if !mega.serverUnavailable, let info = mega.info, info.enabled, info.cooldownLine(now: now) == nil, info.recipients > 0 {
            return reach(recipients: info.recipients)
        }
        return mega.infoLine(now: now)
    }

    static func reach(recipients: Int) -> String { "\(recipients)명의 화면에 떠요" }

    /// 판 둘째 줄(순수). 결과 한 줄 > 확인 단계 경고 > 없음(nil — 줄이 서지 않는다).
    @MainActor
    static func barDetail(_ mega: MegaphoneStore) -> String? {
        if let notice = mega.notice { return notice }
        if mega.isConfirming { return "보내면 되돌릴 수 없어요" }
        return nil
    }
}

/// 확성기 보낼 그룹 칩(그룹 개편 MG-01 — 둘 이상일 때). 칩은 작은 모양(설명 줄 높이에 맞춤)이고 넘치면 가로로 민다.
struct MegaphoneGroupChips: View {
    let store: WorkTimerStore

    var body: some View {
        ViewThatFits(in: .horizontal) {
            chips
            ScrollView(.horizontal, showsIndicators: false) { chips }
        }
    }

    private var chips: some View {
        HStack(spacing: 4) {
            ForEach(store.megaphoneGroupChoices) { group in
                let isSelected = group.teamId == store.megaphone.selectedTeamID
                Button {
                    store.selectMegaphoneGroup(group.teamId)
                } label: {
                    // 그룹 사진(0.4.4 · B-2): 칩 안 표지 12pt — 칩이 단추라 이름 글자만 읽힌다(표지 숨김, CONTRACT §8-3 ⑤).
                    HStack(spacing: 3) {
                        GroupPhotoBadge(name: group.name ?? "그룹", url: GroupPhoto.url(path: group.photoPath), size: 12, decorative: true)
                        Text(group.name ?? "그룹")
                            .font(.caption2.weight(isSelected ? .bold : .semibold))
                            .lineLimit(1)
                            .frame(maxWidth: 96)
                            .fixedSize(horizontal: true, vertical: false)
                            .foregroundStyle(isSelected ? CheckTheme.primaryText : CheckTheme.secondaryText)
                    }
                        .padding(.horizontal, 8)
                        .frame(height: 18)
                        .background(
                            Capsule().fill(isSelected ? CheckTheme.accent.opacity(0.26) : Color.white.opacity(0.06))
                                .overlay(Capsule().stroke(isSelected ? CheckTheme.accent.opacity(0.7) : CheckTheme.border, lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
                .disabled(store.megaphone.isSending)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
    }
}
