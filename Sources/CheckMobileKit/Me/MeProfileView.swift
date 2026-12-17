#if os(iOS)
import CheckCore
import PhotosUI
import SwiftUI

/// 프로필 편집: 사진(PhotosPicker → 256px JPEG → 업로드) · 별명(12자 · 7일 쿨타임).
/// 채운 버튼은 [저장] 하나 — 드물게 쓰는 [사진 바꾸기]는 틴트(w14 비평 28). 사진은 목록·순위·대화의 줄 얼굴이고(나도 · 사진이 없으면
/// 착용 캐릭터 — 위 아바타도 같은 규칙으로 그린다), 크게 보이는 무대(지금 카드 · 나 탭 · 프로필 위 · 게임 판)에는 착용 캐릭터가 선다는 것을
/// 아래 카드가 밝힌다(12-06 #d_ZyQZSTg31DEm).
struct MeProfileView: View {
    let store: MeStore
    @State private var pickerItem: PhotosPickerItem?
    @State private var confirmingAvatarRemoval = false
    @FocusState private var nameFocused: Bool
    @FocusState private var statusFocused: Bool
    /// 기본 글자 크기의 지름 — 큰 글자에서는 `AvatarView` 공용 규칙이 키운다.
    private let avatarSize: CGFloat = 96

    var body: some View {
        @Bindable var store = store
        ScrollView {
            VStack(alignment: .leading, spacing: MobileTheme.rowSpacing) {
                AingCard {
                    VStack(spacing: MobileTheme.rowSpacing) {
                        AvatarView(name: store.displayName ?? "나", url: store.avatarURL, userID: store.myUserID, size: avatarSize)
                            .overlay {
                                // 덮개는 아바타 자신의 틀을 따른다(글자 배율로 커진 지름과 같게).
                                if store.isUploadingAvatar || store.isRemovingAvatar {
                                    Circle().fill(Color.black.opacity(0.35))
                                    ProgressView().tint(.white)
                                }
                            }
                        Text(MeText.avatarRoleNote)
                            .font(.footnote)
                            .foregroundStyle(MobileTheme.label2)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        let pickerTitle = store.isUploadingAvatar ? MeText.avatarUploading : MeText.avatarChange
                        PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                            Label(pickerTitle, systemImage: "photo.on.rectangle")
                        }
                        .buttonStyle(AingButtonStyle(.gray, size: .md))
                        .disabled(store.isUploadingAvatar || store.isRemovingAvatar)
                        // 사진 지우기: 회색(채운 버튼은 [저장] 하나) · 누르면 확인을 받는다(되돌릴 수 없다). 맥 행과 같은 이유로
                        // 사진 유무로 감추거나 잠그지 않는다(`MeStore.removeAvatar` 주석).
                        AingButton(
                            store.isRemovingAvatar ? AvatarRemovalText.inFlight : AvatarRemovalText.action,
                            kind: .gray, size: .md, isBusy: store.isRemovingAvatar
                        ) {
                            confirmingAvatarRemoval = true
                        }
                        .disabled(store.isUploadingAvatar || store.isRemovingAvatar)
                        if let notice = store.avatarNotice {
                            InlineNotice(text: notice, kind: store.isAvatarNoticeError ? .error : (store.isAvatarNoticeWarning ? .warning : .info))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                AingCard {
                    Text(MeText.displayNameLabel)
                        .font(.headline)
                        .foregroundStyle(MobileTheme.label)
                    Text(store.context.links.groups?.isVisible == true ? MeText.displayNameHelpGroup : MeText.displayNameHelp)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: MobileTheme.space2) {
                        TextField(MeText.displayNameLabel, text: $store.displayNameDraft)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .focused($nameFocused)
                            .onSubmit(save)
                            .disabled(store.isDisplayNameLocked || store.isUpdatingDisplayName)
                            .accessibilityLabel(Text(MeText.displayNameLabel))
                        // 글자 수는 입력칸 **안** 오른쪽(칸 밖에 두면 칸이 짧아졌다 — w11 캡처 35).
                        Text("\(store.displayNameDraftLength)/\(MeStore.displayNameMaxLength)")
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(store.displayNameDraftLength > MeStore.displayNameMaxLength ? MobileTheme.danger : MobileTheme.label3Text)
                            .fixedSize()
                            .accessibilityLabel(Text("\(store.displayNameDraftLength)자, 최대 \(MeStore.displayNameMaxLength)자"))
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: MobileTheme.innerRadius, style: .continuous).fill(MobileTheme.fill))
                    if let notice = store.displayNameNotice {
                        InlineNotice(text: notice, kind: store.isDisplayNameNoticeError ? .error : .info)
                    }
                    AingButton(MeText.displayNameSave, kind: .filled, size: .lg, fillsWidth: true, isBusy: store.isUpdatingDisplayName, action: save)
                        .disabled(!store.canSaveDisplayName)
                }

                statusMessageCard

                characterRoleCard
            }
            .padding(.horizontal, MobileTheme.sideMargin)
            .padding(.vertical, MobileTheme.rowSpacing)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(MobileTheme.background.ignoresSafeArea())
        .navigationTitle(MeText.profileTitle)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { store.profileDidAppear() }
        .onDisappear { store.profileDidDisappear() }
        // 〔B5 · C20〕 사진 지우기 확인 = 아래 확인 시트(위험). 문구 · 결과 그대로.
        .sheet(isPresented: $confirmingAvatarRemoval) {
            AingConfirmSheet(
                title: AvatarRemovalText.action, message: AvatarRemovalText.confirmDetail, confirmTitle: AvatarRemovalText.confirm,
                cancelTitle: AvatarRemovalText.cancel,
                onConfirm: {
                    confirmingAvatarRemoval = false
                    Task { await store.removeAvatar() }
                },
                onCancel: { confirmingAvatarRemoval = false }
            )
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self) else {
                    await store.uploadAvatar(imageData: Data())
                    return
                }
                await store.uploadAvatar(imageData: data)
            }
        }
    }

    /// 상태메시지 카드(v0.3.51) — 40자 한 줄 · 비우고 저장하면 지워진다 · 쿨타임 없음. 별명 카드와 같은 모양(제목 · 도움말 · 칸 안 카운터 ·
    /// 안내 · [저장])이고, 저장된 상태가 있으면 [지우기]가 하나 더 선다.
    private var statusMessageCard: some View {
        @Bindable var store = store
        return AingCard {
            Text(StatusMessageText.title)
                .font(.headline)
                .foregroundStyle(MobileTheme.label)
            Text(StatusMessageText.hint)
                .font(.footnote)
                .foregroundStyle(MobileTheme.label2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: MobileTheme.space2) {
                TextField(StatusMessageText.placeholder, text: $store.statusMessageDraft)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($statusFocused)
                    .onSubmit(saveStatus)
                    .disabled(store.isUpdatingStatusMessage)
                    .accessibilityLabel(Text(StatusMessageText.title))
                // 글자 수는 입력칸 **안** 오른쪽(별명 칸과 같은 자리 — 서버와 같은 눈금).
                Text("\(store.statusMessageDraftLength)/\(MeStore.statusMessageMaxLength)")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(store.statusMessageDraftLength > MeStore.statusMessageMaxLength ? MobileTheme.danger : MobileTheme.label3Text)
                    .fixedSize()
                    .accessibilityLabel(Text("\(store.statusMessageDraftLength)자, 최대 \(MeStore.statusMessageMaxLength)자"))
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: MobileTheme.innerRadius, style: .continuous).fill(MobileTheme.fill))
            if let notice = store.statusMessageNotice {
                InlineNotice(text: notice, kind: store.isStatusMessageNoticeError ? .error : .info)
            }
            // 채운 버튼은 화면당 하나(별명 [저장])다 — 상태의 [저장]은 틴트, [지우기]는 회색(디자인 계약 w15).
            HStack(spacing: MobileTheme.space2) {
                if store.statusMessage != nil {
                    AingButton(StatusMessageText.clear, kind: .gray, size: .lg, fillsWidth: true, action: clearStatus)
                        .disabled(!store.canClearStatusMessage)
                }
                AingButton(StatusMessageText.save, kind: .tinted, size: .lg, fillsWidth: true, isBusy: store.isUpdatingStatusMessage, action: saveStatus)
                    .disabled(!store.canSaveStatusMessage)
            }
        }
    }

    /// 무대에 서는 것은 착용 캐릭터 — 초상 + 한 줄 + [캐릭터 바꾸기] 행.
    private var characterRoleCard: some View {
        Button {
            store.context.router.push(MeDestination.characters, on: .me)
        } label: {
            HStack(spacing: MobileTheme.space3) {
                CharacterPortrait(id: store.equippedCharacterID, mood: .plain, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(MeText.characterRoleTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MobileTheme.label)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(MeText.characterRoleNote)
                        .font(.footnote)
                        .foregroundStyle(MobileTheme.label2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(MeText.changeCharacter)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(MobileTheme.accent)
                        .padding(.top, 2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MobileTheme.label3)
                    .accessibilityHidden(true)
            }
            .padding(MobileTheme.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MobileTheme.groupRadius, style: .continuous).fill(MobileTheme.surface))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func save() {
        guard store.canSaveDisplayName else { return }
        nameFocused = false
        Task { await store.saveDisplayName() }
    }

    private func saveStatus() {
        guard store.canSaveStatusMessage else { return }
        statusFocused = false
        Task { await store.saveStatusMessage() }
    }

    private func clearStatus() {
        statusFocused = false
        Task { await store.clearStatusMessage() }
    }
}
#endif
