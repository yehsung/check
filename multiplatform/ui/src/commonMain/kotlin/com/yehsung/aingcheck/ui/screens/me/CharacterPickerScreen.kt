// 원본: Sources/CheckMobileKit/Me/MeCharacterViews.swift:383-684 @ 3bd04bd (MeCharacterPickerView · MeCharacterTile · MeCharacterArt — 고르기 화면과 상점·고르기 공용 타일)
// 원본: Sources/CheckMobileKit/Theme/MobileTheme.swift:104-111 @ 3bd04bd (sparkle — 뽑기 전용 반짝임 빛깔: 금 · 라이트 무지개 단색 · 다크 무지개)
//
// 캐릭터 고르기: 지금 입은 캐릭터 크게 + 이 캐릭터가 어디에 나오는지 · 가진 것 먼저(아잉 → 받은 순서) 3열 타일 · [상점 가기].
// 판정(상태 줄 · 고르기/뽑기 기계 · 순서 · 열 수)은 이 파일의 순수 함수와 스토어(W2-c MeStoreCharacters · MeCharacterTileStatus)다.
// 타일([MeCharacterTile])은 상점(W4-c ui/shop)과 같은 모양이다 — **표시 둘은 뜻이 다르니 모양도 다르다**: 착용 중 = 파랑 2 테두리 + 체크,
// 상점에서 사려고 고른 것 = 파랑 틴트 바탕 + 파랑 이름. 그림은 두 화면에서 똑같이 원색이다(안 가진 것을 흐리게 그리지 않는다 — 비평 5).
package com.yehsung.aingcheck.ui.screens.me

import com.yehsung.aingcheck.ui.theme.AingType
import com.yehsung.aingcheck.ui.components.kit.glassEdge
import com.yehsung.aingcheck.ui.components.kit.ChipStyle
import com.yehsung.aingcheck.ui.components.kit.AingChip
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.yehsung.aingcheck.core.rules.character.CharacterManifest
import com.yehsung.aingcheck.core.rules.character.gift.copy
import com.yehsung.aingcheck.core.wire.gift.CharacterGiftKind
import com.yehsung.aingcheck.core.stores.me.MeCharacterName
import com.yehsung.aingcheck.core.stores.me.MeCharacterTileStatus
import com.yehsung.aingcheck.core.stores.me.MeStore
import com.yehsung.aingcheck.core.stores.me.MeText
import com.yehsung.aingcheck.core.stores.me.charactersDidAppear
import com.yehsung.aingcheck.core.stores.me.chooseCharacter
import com.yehsung.aingcheck.core.stores.me.equippedCharacterID
import com.yehsung.aingcheck.core.stores.me.gachaShardCost
import com.yehsung.aingcheck.core.stores.me.isGachaOnly
import com.yehsung.aingcheck.core.stores.me.giftKind
import com.yehsung.aingcheck.core.stores.me.isGiftOnly
import com.yehsung.aingcheck.core.stores.me.isOwned
import com.yehsung.aingcheck.core.stores.me.isUnlocked
import com.yehsung.aingcheck.core.stores.me.pickerIDs
import com.yehsung.aingcheck.core.stores.me.price
import com.yehsung.aingcheck.core.stores.me.showsGacha
import com.yehsung.aingcheck.ui.components.CharacterMood
import com.yehsung.aingcheck.ui.components.CharacterPortrait
import com.yehsung.aingcheck.ui.components.RubyPrice
import com.yehsung.aingcheck.ui.components.RubyPriceRule
import com.yehsung.aingcheck.ui.icons.AingIcon
import com.yehsung.aingcheck.ui.icons.AppIcon
import com.yehsung.aingcheck.ui.screens.session.LocalDesktopWording
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButton
import com.yehsung.aingcheck.ui.screens.settingscommon.AingButtonKind
import com.yehsung.aingcheck.ui.screens.settingscommon.AingCard
import com.yehsung.aingcheck.ui.screens.settingscommon.InlineNotice
import com.yehsung.aingcheck.ui.screens.settingscommon.LocalScreenArt
import com.yehsung.aingcheck.ui.screens.settingscommon.NoticeKind
import com.yehsung.aingcheck.ui.screens.settingscommon.SectionTitle
import com.yehsung.aingcheck.ui.theme.AingColors
import com.yehsung.aingcheck.ui.theme.AingDimens
import com.yehsung.aingcheck.ui.theme.AingTheme
import com.yehsung.aingcheck.core.rules.character.DevAingMission
import com.yehsung.aingcheck.core.stores.me.isMissionLocked
import com.yehsung.aingcheck.core.stores.me.missionLockedHint
import com.yehsung.aingcheck.core.stores.me.missionLockedStatus
import com.yehsung.aingcheck.core.stores.me.isShardOnly

object CharacterPickerTags {
    fun tile(id: String) = "picker-tile:$id"
    const val SHOP = "picker-go-shop"
    const val HERO = "picker-hero"
    const val HERO_SLOT = "picker-hero-slot"
    /** 〔B12〕 머리 판 [착용] 단추(입은 것을 고르면 같은 자리에 누를 수 없는 '착용 중'). */
    const val WEAR = "picker-wear"
}

/**
 * 고르기 머리 그림 **자리**(W3-b ↔ W5-c — 나 탭 [MeStageSpec] 과 같은 꼴). iOS `heroArt` = 칸 100×104 · 그림 92 · 발밑 타원 92×20.
 * 칸 크기는 화면이 정해 `modifier` 에 먼저 건다 — W5-c 살아 있는 미리보기(`artSize = 92`)가 들어와도 옆 글자 배치는 그대로다.
 */
object CharacterPickerHero {
    val artSize: Dp = 92.dp
    val slotWidth: Dp = 100.dp
    val slotHeight: Dp = 104.dp

    fun spec(characterId: String): MeStageSpec = MeStageSpec(characterId = characterId, mood = null, artSize = artSize)

    /** 정지 머리 그림(타원 발밑 + 초상 92 · 아래 8). */
    val Static: MeStageContent = { spec, modifier ->
        val colors = AingTheme.colors
        Box(modifier, contentAlignment = Alignment.BottomCenter) {
            Box(
                Modifier.size(spec.artSize, 20.dp).background(
                    Brush.radialGradient(listOf(colors.accent.copy(alpha = 0.22f), colors.accent.copy(alpha = 0f))),
                    RoundedCornerShape(percent = 50),
                ),
            )
            MeCharacterArt(spec.characterId, spec.artSize.value.toInt(), Modifier.padding(bottom = 8.dp))
        }
    }
}

/** 타일에 얹는 표시(뜻이 다르면 모양도 다르다). */
enum class MeCharacterTileMark { None, Picked, Equipped }

/**
 * 타일을 눌렀을 때 할 일. 〔B12 · 대표 #d_9hEwOpsxynWy〕 칸 누름은 **입지 않는다**:
 * [Select] = 위 머리 판에 크게 고르기(입기는 [착용]) · [Explain] = 안 가진 것 — 지금처럼 얻는 길 안내(서버에 묻지 않음) · [OpenGachaMachine] = 뽑기 기계.
 */
enum class CharacterPickerTap { Select, Explain, OpenGachaMachine }

/** 〔B12〕 머리 판 단추: 없음(착용 정보를 아직 못 받음) · [착용] · 저장 중 · '착용 중'(누름 없음). */
enum class CharacterWearButton { Hidden, Wear, Saving, Wearing }

/** 고르기 화면 판정(순수 — Swift pickerTile · MeCharacterTile 의 정적 함수). */
object CharacterPickerRules {
    /** 두 화면 같은 순서: 가진 것 먼저(아잉 → 받은 순서), 그다음 안 가진 것(받은 순서). 안정 정렬. */
    fun ordered(ids: List<String>, isOwned: (String) -> Boolean): List<String> = ids.filter(isOwned) + ids.filterNot(isOwned)

    /** 열 수: 큰 글자에서 줄인다(Swift 접근성 크기 1 · xxLarge 이상 2 · 그 밖 3 — Android 는 글자 배율로). */
    fun columns(fontScale: Float): Int = when {
        fontScale >= 1.8f -> 1
        fontScale >= 1.3f -> 2
        else -> 3
    }

    /** 타일 상태(Swift pickerTile 의 갈래 순서 그대로 — 저장 중 → 착용 → 보유 → 선물 전용 → 뽑기 전용 → 가격 → 모름). */
    fun status(
        savingThis: Boolean,
        isOn: Boolean,
        owned: Boolean,
        giftOnly: Boolean,
        gachaOnly: Boolean,
        shardCost: Long?,
        price: Long?,
        balance: Long?,
        unlocked: Boolean,
        giftKind: CharacterGiftKind = CharacterGiftKind.birthday,
        missionLocked: Boolean = false,
        shardOnly: Boolean = false,
        /** 미션 보상 잠긴 칸의 글자(캐릭터마다 — 판 13). 기본은 개발 아잉이 글자. */
        missionLockedStatus: MeCharacterTileStatus.MissionLocked = MeCharacterTileStatus.MissionLocked(),
    ): MeCharacterTileStatus = when {
        savingThis -> MeCharacterTileStatus.Busy
        isOn -> MeCharacterTileStatus.Equipped
        owned -> MeCharacterTileStatus.Owned
        // 미션 보상(개발에 찌든 아잉이 — 판 8)은 잠긴 칸 "미션 보상".
        missionLocked -> missionLockedStatus
        // 고르기에는 가진 사람에게만 서므로(pickerIDs) 거의 닿지 않는다 — 착용값이 소유보다 먼저 도착한 창의 안전망.
        giftOnly -> MeCharacterTileStatus.GiftOnly(giftKind)
        // 조각 교환 전용(흑우 — 판 8)은 "조각 20개로 교환".
        shardOnly -> MeCharacterTileStatus.ShardOnly(shardCost)
        gachaOnly -> MeCharacterTileStatus.GachaOnly(shardCost)
        price != null -> MeCharacterTileStatus.Price(price, balance)
        unlocked -> MeCharacterTileStatus.None
        else -> MeCharacterTileStatus.UnknownPrice
    }

    /** 안 가진 뽑기 전용(황금 · 무지개) → 기계를 연다(뽑기가 열린 서버일 때만 — 아니면 고르기가 얻는 길을 말한다). */
    fun tap(showsGacha: Boolean, owned: Boolean, gachaOnly: Boolean, unlocked: Boolean = owned): CharacterPickerTap = when {
        showsGacha && !owned && gachaOnly -> CharacterPickerTap.OpenGachaMachine
        unlocked -> CharacterPickerTap.Select
        else -> CharacterPickerTap.Explain
    }

    /**
     * 〔B12〕 고른 캐릭터: 누른 칸이 있으면 그것, 없으면 지금 입은 캐릭터(착용을 받은 뒤 — 화면을 처음 열면 입은 것이 골라져 있다).
     * 착용을 아직 못 받았으면 null(머리 판은 지금처럼 입은 자리 · 불러오는 중).
     */
    fun selected(picked: String?, equippedID: String, equippedLoaded: Boolean): String? = picked ?: equippedID.takeIf { equippedLoaded }

    /** 〔B12〕 머리 판 단추. 저장 중이면 어느 것을 골랐든 저장 중(두 번 못 누른다). */
    fun wearButton(selected: String?, equippedID: String, equippedLoaded: Boolean, savingID: String?): CharacterWearButton = when {
        savingID != null -> CharacterWearButton.Saving
        selected == null || !equippedLoaded -> CharacterWearButton.Hidden
        selected == equippedID -> CharacterWearButton.Wearing
        else -> CharacterWearButton.Wear
    }

    /** 타일 읽기 글자(Swift MeCharacterTile.accessibilityText). */
    fun accessibilityText(name: String, status: MeCharacterTileStatus): String = when (status) {
        MeCharacterTileStatus.Equipped -> "$name, ${MeText.equipped}"
        MeCharacterTileStatus.Owned -> "$name, ${MeText.owned}"
        is MeCharacterTileStatus.Price -> {
            val p = status.price.toInt()
            "$name, ${RubyPriceRule.accessibilityText(p.toLong(), RubyPriceRule.isShort(p.toLong(), status.balance))}"
        }
        is MeCharacterTileStatus.GachaOnly -> MeText.gachaTileAccessibility(name, status.shardCost)
        is MeCharacterTileStatus.GiftOnly -> "$name, ${status.kind.copy.lockedCaption}"
        is MeCharacterTileStatus.ShardOnly -> "$name, ${MeText.shardOnlyAcquirePhrase(status.shardCost)}"
        is MeCharacterTileStatus.MissionLocked -> "$name, ${status.caption} — ${status.hint}"
        MeCharacterTileStatus.UnknownPrice -> "$name, 가격 모름"
        MeCharacterTileStatus.Busy -> "$name, ${MeText.loading}"
        MeCharacterTileStatus.None -> name
    }

    /** 잠긴 타일 읽기 글자(얻는 길을 말한다). */
    fun lockedLabel(
        name: String, giftOnly: Boolean, gachaOnly: Boolean, shardCost: Long?, giftKind: CharacterGiftKind = CharacterGiftKind.birthday,
        missionLocked: Boolean = false, shardOnly: Boolean = false, missionHint: String = DevAingMission.lockedHint,
    ): String = when {
        missionLocked -> "$name, 잠김 — $missionHint"
        giftOnly -> "$name, 잠김 — ${giftKind.copy.lockedCaption}"
        gachaOnly -> "$name, 잠김 — ${if (shardOnly) MeText.shardOnlyAcquirePhrase(shardCost) else MeText.gachaAcquirePhrase(shardCost)}"
        else -> "$name, 잠김 — 상점에서 사기"
    }

    /** 머리 카드 둘째 줄: 착용 중 · 불러오지 못함 · 불러오는 중(색이 갈린다). */
    fun heroStatus(loaded: Boolean, failed: Boolean): Pair<String, MeWearKind> = when {
        loaded -> MeText.equipped to MeWearKind.Value
        failed -> MeText.equippedLoadFailed to MeWearKind.Failed
        else -> MeText.loading to MeWearKind.Loading
    }
}

/**
 * @param openShop [상점 가기](W4-c 상점 화면).
 * @param openGachaMachine 안 가진 뽑기 전용 타일 → 뽑기 기계(W4-c). 조립 전에는 아무것도 안 해도 된다(고르기가 대신 얻는 길을 말하지 않는다 — 보고).
 * @param hero 머리 그림 자리(기본 정지 초상 — W5-c 가 살아 있는 미리보기로 바꾼다, [CharacterPickerHero]).
 */
@Composable
fun CharacterPickerScreen(
    store: MeStore,
    openShop: () -> Unit,
    openGachaMachine: () -> Unit,
    modifier: Modifier = Modifier,
    scrollable: Boolean = true,
    hero: MeStageContent = CharacterPickerHero.Static,
) {
    val colors = AingTheme.colors
    DisposableEffect(store) {
        store.charactersDidAppear()
        onDispose {}
    }
    val ids = CharacterPickerRules.ordered(store.pickerIDs) { store.isOwned(it) }
    // 〔B12〕 누른 칸(화면 상태 — 나갔다 오면 다시 입은 것부터). 입기는 머리 판 [착용] 한 곳.
    var picked by rememberSaveable { mutableStateOf<String?>(null) }
    val selected = CharacterPickerRules.selected(picked, store.equippedCharacterID, store.equippedLoaded)
    val columns = CharacterPickerRules.columns(LocalDensity.current.fontScale)
    val scroll = if (scrollable) Modifier.verticalScroll(rememberScrollState()) else Modifier
    Column(
        modifier.fillMaxWidth().background(colors.background).then(scroll).padding(horizontal = AingDimens.sideMargin, vertical = AingDimens.rowSpacing),
        verticalArrangement = Arrangement.spacedBy(AingDimens.rowSpacing),
    ) {
        PickerHero(store, hero, selected)
        store.characterNotice?.let { InlineNotice(it, if (store.isCharacterNoticeError) NoticeKind.Warning else NoticeKind.Info) }
        SectionTitle(MeText.charactersTitle, Modifier.padding(top = AingDimens.space1)) {
            Text(MeText.ownedCount(ids.count { store.isOwned(it) }, ids.size), style = MaterialTheme.typography.bodyMedium, color = colors.label2)
        }
        ids.chunked(columns).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.Top) {
                row.forEach { id -> PickerTile(store, id, selected, onSelect = { picked = it }, openGachaMachine, Modifier.weight(1f)) }
                repeat(columns - row.size) { Box(Modifier.weight(1f)) }
            }
        }
        AingButton(
            MeText.goToShop,
            AingButtonKind.Tinted,
            onClick = openShop,
            fillsWidth = true,
            icon = AppIcon.ShoppingBag,
            modifier = Modifier.padding(top = AingDimens.space1).testTag(CharacterPickerTags.SHOP),
        )
    }
}

@Composable
private fun PickerHero(store: MeStore, hero: MeStageContent, selected: String?) {
    val colors = AingTheme.colors
    val id = selected ?: store.equippedCharacterID
    val button = CharacterPickerRules.wearButton(selected, store.equippedCharacterID, store.equippedLoaded, store.savingCharacterID)
    // 〔B12〕 줄 구성: 입지 않은 것을 골랐으면 이름 · '보유 · 지금 입은 캐릭터는 여우' · [착용](설명 줄 없음 — 시안).
    //   입은 것을 골랐으면 이름 · 설명 줄 · '착용 중'(단추 자리 하나 — 둘째 줄에 또 쓰지 않는다). 착용을 아직 못 받았으면 지금처럼 이름 · 불러오는 중/실패 · 설명 줄.
    val pickedOther = id != store.equippedCharacterID && button != CharacterWearButton.Hidden
    val status: Pair<String, MeWearKind>? = when {
        pickedOther -> MeText.pickedNotWorn(MeCharacterName.display(store.equippedCharacterID)) to MeWearKind.Loading
        button == CharacterWearButton.Hidden -> CharacterPickerRules.heroStatus(store.equippedLoaded, store.equippedLoadFailed)
        else -> null
    }
    AingCard(Modifier.testTag(CharacterPickerTags.HERO)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(AingDimens.space3)) {
            hero(
                CharacterPickerHero.spec(id),
                Modifier.size(CharacterPickerHero.slotWidth, CharacterPickerHero.slotHeight).testTag(CharacterPickerTags.HERO_SLOT).clearAndSetSemantics {},
            )
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(MeCharacterName.display(id), style = MaterialTheme.typography.titleLarge, color = colors.label)
                status?.let { (statusText, kind) ->
                    Text(
                        statusText,
                        style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.SemiBold),
                        color = when (kind) {
                            MeWearKind.Value -> colors.accent
                            MeWearKind.Failed -> colors.pending
                            MeWearKind.Loading -> colors.label2
                        },
                    )
                }
                if (!pickedOther) {
                    Text(if (LocalDesktopWording.current) MeText.pickerCaptionDesktop else MeText.pickerCaption, style = MaterialTheme.typography.bodySmall, color = colors.label2)
                }
                // 〔B12〕 [착용] = 입기(서버 저장은 지금과 같은 set_character 한 번). 입은 것을 고르면 같은 자리에 '착용 중'(누름 없음).
                when (button) {
                    CharacterWearButton.Hidden -> Unit
                    CharacterWearButton.Wear, CharacterWearButton.Saving -> AingButton(
                        MeText.wear,
                        AingButtonKind.Filled,
                        onClick = { selected?.let(store::chooseCharacter) },
                        fillsWidth = true,
                        enabled = button == CharacterWearButton.Wear,
                        busy = button == CharacterWearButton.Saving,
                        modifier = Modifier.padding(top = AingDimens.space1).testTag(CharacterPickerTags.WEAR),
                    )
                    CharacterWearButton.Wearing -> AingButton(
                        MeText.equipped,
                        AingButtonKind.Tinted,
                        onClick = {},
                        fillsWidth = true,
                        enabled = false,
                        modifier = Modifier.padding(top = AingDimens.space1).testTag(CharacterPickerTags.WEAR),
                    )
                }
            }
        }
    }
}

@Composable
private fun PickerTile(store: MeStore, id: String, selected: String?, onSelect: (String) -> Unit, openGachaMachine: () -> Unit, modifier: Modifier) {
    val isOn = store.equippedLoaded && id == store.equippedCharacterID
    val isPicked = id == selected
    val owned = store.isOwned(id)
    val giftOnly = store.isGiftOnly(id)
    val gachaOnly = store.isGachaOnly(id)
    val shardCost = store.gachaShardCost(id)
    val unlocked = store.isUnlocked(id)
    val name = MeCharacterName.display(id)
    val status = CharacterPickerRules.status(
        savingThis = store.savingCharacterID == id,
        isOn = isOn,
        owned = owned,
        giftOnly = giftOnly,
        gachaOnly = gachaOnly,
        shardCost = shardCost,
        price = store.price(id),
        balance = store.rubyBalance,
        unlocked = unlocked,
        giftKind = store.giftKind(id),
        missionLocked = store.isMissionLocked(id),
        shardOnly = store.isShardOnly(id),
        missionLockedStatus = store.missionLockedStatus(id),
    )
    val label = if (unlocked) CharacterPickerRules.accessibilityText(name, status)
    else CharacterPickerRules.lockedLabel(name, giftOnly, gachaOnly, shardCost, store.giftKind(id), store.isMissionLocked(id), store.isShardOnly(id), store.missionLockedHint(id))
    MeCharacterTile(
        id = id,
        name = name,
        status = status,
        // 〔B12〕 착용 = 파랑 테 + '착용 중' 딱지(지금 그대로) · 고름(입지 않은 것) = 라벤더 바탕 + 파랑 이름.
        mark = when {
            isOn -> MeCharacterTileMark.Equipped
            isPicked -> MeCharacterTileMark.Picked
            else -> MeCharacterTileMark.None
        },
        modifier = modifier
            .testTag(CharacterPickerTags.tile(id))
            .clearAndSetSemantics {
                contentDescription = label
                this.selected = isPicked
            },
        enabled = store.savingCharacterID == null,
        onClick = {
            when (CharacterPickerRules.tap(store.showsGacha, owned, gachaOnly, unlocked)) {
                CharacterPickerTap.OpenGachaMachine -> openGachaMachine()
                CharacterPickerTap.Select -> onSelect(id)
                CharacterPickerTap.Explain -> store.chooseCharacter(id)
            }
        },
    )
}

/**
 * 캐릭터 타일(상점 · 고르기 공용): 받침(surface2) 위 그림 · 이름 · 상태 한 줄(착용 중 파랑 · 보유 회색 · 가격 RubyPrice · 얻는 길 반짝임 · 선물 잠김).
 * 상태 줄이 **무엇을 말하는지**는 [MeCharacterTileStatus.content](코어)가 정하고 여기서는 칠하기만 한다.
 */
@Composable
fun MeCharacterTile(
    id: String,
    name: String,
    status: MeCharacterTileStatus,
    mark: MeCharacterTileMark,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val colors = AingTheme.colors
    // 〔새 디자인 2단계 · SCREENS §5〕 상점 타일과 같은 꼴: 그림 정사각(radius.tile 22) + 이름 15/500 + 값 13 label2.
    // 착용 = 그림 칸 accent 테 2 + 왼쪽 아래 overlay 딱지 '착용 중'(C06). 고름 = 그림 칸 accentTint + 이름 accent.
    val shape = RoundedCornerShape(AingDimens.radiusTile)
    Column(
        modifier.clickable(enabled = enabled, role = Role.Button, onClick = onClick),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Box(
            Modifier
                .fillMaxWidth()
                .aspectRatio(1f)
                .clip(shape)
                .background(if (mark == MeCharacterTileMark.Picked) colors.accentTint else colors.surface, shape)
                .then(if (mark == MeCharacterTileMark.Equipped) Modifier.border(2.dp, colors.accent, shape) else Modifier.glassEdge(shape)),
            contentAlignment = Alignment.Center,
        ) {
            MeCharacterArt(id, 76)
            if (mark == MeCharacterTileMark.Equipped) {
                AingChip(MeText.equipped, Modifier.align(Alignment.BottomStart).padding(6.dp), style = ChipStyle.Overlay)
            }
        }
        // 긴 이름("딸기 케이크 아잉이")은 0.8 배까지 줄여 한 줄에 넣는다(Swift minimumScaleFactor 0.8) — 그래도 넘치면 말줄임.
        val nameStyle = AingType.type15.copy(fontWeight = FontWeight.Medium, color = if (mark == MeCharacterTileMark.Picked) colors.accent else colors.label)
        BasicText(
            name,
            style = nameStyle,
            modifier = Modifier.padding(start = 2.dp, top = 4.dp),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            autoSize = TextAutoSize.StepBased(minFontSize = nameStyle.fontSize * 0.8f, maxFontSize = nameStyle.fontSize, stepSize = 0.5.sp),
        )
        Box(Modifier.heightIn(min = 20.dp).padding(start = 2.dp), contentAlignment = Alignment.CenterStart) {
            if (status != MeCharacterTileStatus.Equipped) TileStatusLine(id, status)
        }
    }
}

@Composable
private fun TileStatusLine(id: String, status: MeCharacterTileStatus) {
    val colors = AingTheme.colors
    val small = MaterialTheme.typography.bodySmall
    when (val content = status.content) {
        is MeCharacterTileStatus.Content.Ruby -> {
            val price = content.price.toInt()
            RubyPrice(price.toLong(), RubyPriceRule.isShort(price.toLong(), content.balance), LocalScreenArt.current.ruby(15f), gemSize = 15.dp, fontSize = 13f)
        }
        is MeCharacterTileStatus.Content.Text -> Text(
            content.text,
            style = if (content.emphasized) small.copy(fontWeight = FontWeight.SemiBold) else small,
            color = if (content.emphasized) colors.accent else colors.label2,
        )
        is MeCharacterTileStatus.Content.Acquire -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            Sparkle(CharacterManifest.Finish.of(id))
            ShrinkingLine(content.text, small.copy(color = colors.label2))
        }
        is MeCharacterTileStatus.Content.Locked -> Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            AingIcon(AppIcon.RedeemFill, contentDescription = null, size = 12.dp, tint = colors.label2)
            ShrinkingLine(content.text, small.copy(color = colors.label2))
        }
        MeCharacterTileStatus.Content.Spinner -> CircularProgressIndicator(Modifier.size(16.dp), color = colors.label2, strokeWidth = 2.dp)
    }
}

/** 한 줄 글자 — 0.75 배까지 줄여 넣고 그래도 넘치면 말줄임(Swift minimumScaleFactor 0.75). */
@Composable
private fun ShrinkingLine(text: String, style: androidx.compose.ui.text.TextStyle) {
    BasicText(
        text,
        style = style,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        autoSize = TextAutoSize.StepBased(minFontSize = style.fontSize * 0.75f, maxFontSize = style.fontSize, stepSize = 0.5.sp),
    )
}

/** 반짝임 빛깔(기호 갈래 — 글자 4.5:1 을 안 지키는 장식): 금 · 라이트 무지개 단색(짧은 기호에 그라데이션이 안 읽힌다) · 다크 무지개. */
object TileSparkle {
    fun solid(colors: AingColors, finish: CharacterManifest.Finish): androidx.compose.ui.graphics.Color? = when (finish) {
        CharacterManifest.Finish.rainbow -> if (colors.isDark) null else colors.rainbowStops[5]
        else -> colors.gold
    }
}

@Composable
private fun Sparkle(finish: CharacterManifest.Finish) {
    val colors = AingTheme.colors
    val solid = TileSparkle.solid(colors, finish)
    if (solid != null) {
        AingIcon(AppIcon.AutoAwesome, contentDescription = null, size = 12.dp, tint = solid)
    } else {
        // 다크 무지개: 기호 모양 안에만 무지개를 칠한다(오프스크린 합성 + SrcIn).
        AingIcon(
            AppIcon.AutoAwesome,
            contentDescription = null,
            size = 12.dp,
            tint = colors.label,
            modifier = Modifier
                .graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen)
                .drawWithContent {
                    drawContent()
                    drawRect(Brush.linearGradient(colors.rainbowStops), blendMode = BlendMode.SrcIn)
                },
        )
    }
}

/**
 * 캐릭터 그림: 이 빌드가 아는 캐릭터는 공용 초상 원본(전신 — 무대·위젯과 같은 그림). 그림이 없으면 물음표 자리표시
 * (아잉으로 **지어내지 않는다** — 서버가 새 캐릭터를 주면 이름은 id, 그림은 물음표).
 */
@Composable
fun MeCharacterArt(id: String, size: Int, modifier: Modifier = Modifier) {
    val art = LocalScreenArt.current.portrait(id, null)
    if (art != null) {
        CharacterPortrait(art, CharacterMood.Plain, size.dp, modifier, framed = false)
    } else {
        Box(modifier.size(size.dp).semantics {}, contentAlignment = Alignment.Center) {
            AingIcon(AppIcon.ContactSupport, contentDescription = null, size = (size * 0.7f).dp, tint = AingTheme.colors.label2)
        }
    }
}
