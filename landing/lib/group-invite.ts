// 그룹 초대 링크 페이지(/g/<코드>)의 **순수** 부분 — 코드 정규화 · 서버 응답 해석 · 기기별 행동 · 문구.
// 네트워크는 fetch 를 주입받아 한다(시험은 가짜 fetch 로 잰다).
//
// 근거: 구조 개편 결정 DV-14(초대 링크는 랜딩 주소의 페이지 하나로 열고, 폰은 앱을 열거나 스토어로, 맥은 코드를 보여 줌) ·
//       서버 계약 판 1 §3-2 `team_preview(p_code)` (anon·읽기만·pg_sleep 0.3) · §7-3 A 허용 경로 · §9 랜딩 칸.
// 응답: `{status, team:{name, name_hidden, member_count, weekly_goal_hours, join_policy, visibility, photo_path}}`
//       name — 운영자가 이름을 가렸으면 null + name_hidden:true(g1_04b) → '이름을 가린 그룹'으로 그린다(실패로 보지 않는다).
//       photo_path — team-photos 안 이름, 가렸으면 null(그룹 사진 CONTRACT §2-4). 옛 서버는 이 키가 없다 → 사진 없음.
//       status ∈ ok · not_found · expired · used_up · full · not_enabled
//
// 사생활: 그룹 이름은 링크를 받은 사람에게만 보이도록 페이지 본문에만 쓰고, 미리보기(OG)·제목에는 넣지 않는다.
// 페이지는 검색에 올리지 않는다(noindex + robots 에서 /g/ 막기).

import type { DeleteAccountConfig } from './delete-account';

/** 초대 코드 정규화 — 서버 `lookup_team_by_code`·`join_team` 과 같다: 공백·하이픈을 지우고 대문자로. */
export function normalizeInviteCode(raw: string): string {
  let decoded = raw;
  try {
    decoded = decodeURIComponent(raw);
  } catch {
    // 잘못된 % 인코딩은 그대로 둔다 — 아래 모양 검사에서 걸러진다.
  }
  return decoded.replace(/[\s-]/g, '').toUpperCase();
}

/** 서버에 물을 만한 모양인지 — 영문·숫자 4~32자. 아니면 서버를 부르지 않고 '없는 코드'로 본다(pg_sleep 을 헛되이 태우지 않음). */
export function isPlausibleInviteCode(code: string): boolean {
  return /^[A-Z0-9]{4,32}$/.test(code);
}

export type PreviewStatus = 'ok' | 'not_found' | 'expired' | 'used_up' | 'full' | 'not_enabled';
/** 서버까지 가지 못했거나 알아볼 수 없는 답. */
export type PreviewFailure = 'unavailable';

export interface GroupPreview {
  /** 그룹 이름. 운영자가 가렸으면 null(nameHidden). */
  readonly name: string | null;
  /** 운영자가 이름을 가린 그룹 — 이름 대신 INVITE_COPY.hiddenName 을 그린다. */
  readonly nameHidden: boolean;
  readonly memberCount: number;
  readonly weeklyGoalHours: number | null;
  /** 'approval' 이면 들어가기를 누른 뒤 그룹장 승인을 기다린다. */
  readonly needsApproval: boolean;
  /** 그룹 사진 공개 주소(없거나 꼴이 틀리면 null) — 본문에만, 제목·OG에는 쓰지 않는다. */
  readonly photoUrl: string | null;
}

export type PreviewResult =
  | { readonly status: 'ok'; readonly group: GroupPreview }
  | { readonly status: Exclude<PreviewStatus, 'ok'> | PreviewFailure };

const KNOWN: ReadonlySet<string> = new Set(['ok', 'not_found', 'expired', 'used_up', 'full', 'not_enabled']);

/** 그룹 사진 이름 꼴 — 서버 team_photo_path_pattern() 과 한 글자도 다르지 않게(그룹 사진 CONTRACT §2-1). 평평한 uuid v4 + .jpg */
export const TEAM_PHOTO_PATH = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.jpg$/;
/** 공개 주소. 설정이 없거나 꼴이 틀리면 null — 지어내지 않는다. */
export function groupPhotoUrl(base: string | null, path: unknown): string | null {
  if (!base || typeof path !== 'string' || !TEAM_PHOTO_PATH.test(path)) return null;
  return `${base}/storage/v1/object/public/team-photos/${path}`;
}

/** 첫 글자 한 덩어리(받는 중·받기 실패 때 사진 자리에 그린다) — 아이폰 prefix(1) 과 같이 대문자로 바꾸지 않는다. */
export function firstGrapheme(name: string | null): string {
  const s = (name ?? '').trim();
  if (!s) return '';
  if (typeof Intl !== 'undefined' && typeof Intl.Segmenter === 'function') {
    for (const seg of new Intl.Segmenter('ko', { granularity: 'grapheme' }).segment(s)) return seg.segment;
  }
  return Array.from(s)[0] ?? '';
}

/** RPC 응답(JSON 값) → 결과. 모양이 어긋나면 'unavailable'(지어내지 않는다). storageBase 는 사진 공개 주소의 앞부분(서버 주소). */
export function parsePreview(json: unknown, storageBase: string | null = null): PreviewResult {
  if (!json || typeof json !== 'object') return { status: 'unavailable' };
  const o = json as Record<string, unknown>;
  const status = typeof o.status === 'string' ? o.status : '';
  if (!KNOWN.has(status)) return { status: 'unavailable' };
  if (status !== 'ok') return { status: status as Exclude<PreviewStatus, 'ok'> };
  const t = o.team;
  if (!t || typeof t !== 'object') return { status: 'unavailable' };
  const team = t as Record<string, unknown>;
  const name = typeof team.name === 'string' ? team.name.trim() : '';
  const count = typeof team.member_count === 'number' && Number.isFinite(team.member_count) ? Math.max(0, Math.floor(team.member_count)) : NaN;
  // 이름을 가린 그룹(name:null + name_hidden:true)은 실패가 아니다 — 초대받은 사람이 링크가 고장 난 줄 알지 않게(F23).
  const nameHidden = !name && team.name_hidden === true;
  if ((!name && !nameHidden) || Number.isNaN(count)) return { status: 'unavailable' };
  const goal = typeof team.weekly_goal_hours === 'number' && team.weekly_goal_hours > 0 ? Math.floor(team.weekly_goal_hours) : null;
  return {
    status: 'ok',
    group: {
      name: nameHidden ? null : name,
      nameHidden,
      memberCount: count,
      weeklyGoalHours: goal,
      needsApproval: team.join_policy === 'approval',
      // 사진 꼴이 틀려도 unavailable 로 떨어뜨리지 않는다 — 사진만 없앤다.
      photoUrl: groupPhotoUrl(storageBase, team.photo_path),
    },
  };
}

/** 브라우저·서버 fetch 중 이 파일이 쓰는 모양만. */
export type PreviewFetch = (
  url: string,
  init: { method: string; headers: Record<string, string>; body: string; cache: 'no-store'; signal?: AbortSignal },
) => Promise<{ readonly status: number; json(): Promise<unknown> }>;

/** 서버 렌더에서 부른다. 설정이 없거나(미리보기 배포) 모양이 틀리면 서버를 부르지 않는다. */
export async function fetchGroupPreview(fetchFn: PreviewFetch, config: DeleteAccountConfig | null, code: string, timeoutMs = 4000): Promise<PreviewResult> {
  if (!isPlausibleInviteCode(code)) return { status: 'not_found' };
  if (!config) return { status: 'unavailable' };
  const controller = typeof AbortController === 'function' ? new AbortController() : null;
  const timer = controller ? setTimeout(() => controller.abort(), timeoutMs) : null;
  try {
    const res = await fetchFn(`${config.url}/rest/v1/rpc/team_preview`, {
      method: 'POST',
      headers: { apikey: config.anonKey, Authorization: `Bearer ${config.anonKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ p_code: code }),
      cache: 'no-store',
      ...(controller ? { signal: controller.signal } : {}),
    });
    if (res.status < 200 || res.status >= 300) return { status: 'unavailable' };
    return parsePreview(await res.json(), config.url);
  } catch {
    return { status: 'unavailable' };
  } finally {
    if (timer) clearTimeout(timer);
  }
}

// ---------------------------------------------------------------------------------------------------------------
// 기기별 행동

export const APP_PACKAGE = 'com.yehsung.aingcheck';

/**
 * 안드로이드 '앱에서 열기' — intent 주소. 같은 도메인 안에서 누른 https 링크는 앱 링크로 열리지 않으므로 intent 로 연다.
 * 앱이 없으면 브라우저가 Play 스토어(fallback)로 간다.
 */
export function androidIntentUrl(siteHost: string, code: string, fallbackUrl: string): string {
  return `intent://${siteHost}/g/${encodeURIComponent(code)}#Intent;scheme=https;package=${APP_PACKAGE};S.browser_fallback_url=${encodeURIComponent(fallbackUrl)};end`;
}

/**
 * 아이폰 '이미 앱이 있어요 · 열기' — 앱 전용 주소 `aingcheck://g/<코드>`(대표 #d_uDZi9Cee5swo). 카카오톡 같은 앱 안 브라우저에는 Safari 스마트 배너가 없어 단추가 필요하다.
 * 앱이 없으면 Safari 가 오류 창을 띄우므로 앱이 있다고 밝힌 단추에만 쓴다(첫 단추는 iosOpenUrl).
 * 나가 있는 아이폰 앱이 이미 받는다(Sources/CheckMobileShared/AingRoute.swift 의 scheme · g).
 */
export function iosAppUrl(code: string): string {
  return `aingcheck://g/${encodeURIComponent(code)}`;
}

/** 아이폰 앱이 초대 링크로 받아 주는 두 주소(1.0.27 부터 둘 다 · 그 전 판은 앞의 것만). */
export const IOS_LINK_HOSTS = ['aing-check.vercel.app', 'aing-check.com'] as const;
/** 앱이 열리지 않아 웹으로 넘어온 사람이라는 표시. 앱은 주소 뒤 쿼리를 무시한다(AingRoute). */
export const NO_APP_PARAM = 'app';
export const NO_APP_VALUE = 'none';

/**
 * 아이폰 '앱에서 열기' — 지금 화면과 **다른 도메인**의 같은 초대 링크(유니버설 링크).
 * Safari 는 도메인이 바뀌는 링크를 누를 때 앱에 넘기고, 앱이 없으면 오류 창 없이 그 주소의 웹 페이지를 연다.
 * aingcheck:// 는 앱이 없으면 '주소가 유효하지 않기 때문에…' 창이 떠서 첫 단추로 쓰지 않는다.
 */
export function iosOpenUrl(currentHost: string | null, code: string): string {
  const here = (currentHost ?? '').toLowerCase().replace(/:\d+$/, '');
  const host = here === IOS_LINK_HOSTS[0] ? IOS_LINK_HOSTS[1] : IOS_LINK_HOSTS[0];
  return `https://${host}/g/${encodeURIComponent(code)}?${NO_APP_PARAM}=${NO_APP_VALUE}`;
}

/** Play 설치 출처(Install Referrer)에 싣는 초대 열쇠 — 안드로이드 앱(판 16~ InstallReferrerInvite.KEY)과 같은 이름. */
export const INVITE_REFERRER_KEY = 'aing_invite';

/**
 * 초대를 실은 Play 스토어 주소 — `…&referrer=aing_invite%3D<코드>`(12-18 기능 조사 18번 · 대표 #d_wbAexUbwOfSJ).
 * 앱이 없는 사람이 이 주소로 깔면 판 16 이상 앱이 설치 뒤 한 번 읽어 가입을 마치자마자 그 그룹 들어가기 화면을 연다.
 * 판 15 이하 앱은 이 값을 읽지 않는다(무시 — 깨지지 않음). 코드는 normalizeInviteCode 를 거친 영문·숫자.
 */
export function playStoreInviteUrl(storeUrl: string, code: string): string {
  const u = new URL(storeUrl);
  u.searchParams.set('referrer', `${INVITE_REFERRER_KEY}=${code}`);
  return u.toString();
}

/** 아이폰 Safari 스마트 배너의 앱 id(App Store 주소에서). 앱이 있으면 배너의 '열기'가 app-argument 주소를 앱에 넘긴다. */
export function smartBannerAppId(appStoreUrl: string): string | null {
  return /\/id(\d+)/.exec(appStoreUrl)?.[1] ?? null;
}

// ---------------------------------------------------------------------------------------------------------------
// 문구 — 랜딩 말투(해요체), 랜딩 금지어(판돈·센터 등)를 쓰지 않는다.

export const INVITE_COPY = {
  title: '아잉체크 그룹 초대',
  description: '아잉체크 그룹 초대 링크예요. 앱에서 이 코드로 그룹에 들어올 수 있어요.',
  eyebrow: '그룹 초대',
  members: (n: number) => `${n}명`,
  /** 운영자가 이름을 가린 그룹 — 이름 자리에 그린다(시스템 글꼴 h1). */
  hiddenName: '이름을 가린 그룹',
  /** 그룹 사진 표지의 읽는 말 — 세 앱과 같은 "<그룹 이름> 그룹 사진"(그룹 사진 CONTRACT §8-2-3). 이름을 가렸으면 '그룹 사진'. */
  photoLabel: (name: string | null) => (name ? `${name} 그룹 사진` : '그룹 사진'),
  goal: (h: number) => `주간 목표 1인당 ${h}시간`,
  approval: '그룹장이 승인하면 함께할 수 있어요.',
  codeLabel: '초대 코드',
  copy: '코드 복사',
  copied: '복사했어요',
  openApp: '앱에서 열기',
  /** 아이폰 칸 — '초대 코드 넣기'는 그룹 없는 사람에게 보이는 앱 단추 이름 그대로(GroupsText.enterCode). */
  phoneHow: "앱이 없으면 먼저 받아 주세요. 앱에서 '초대 코드 넣기'를 눌러 이 코드를 넣어도 돼요.",
  /** 앱이 없어 웹으로 넘어온 아이폰 칸(?app=none) — App Store 배지가 먼저, 여는 단추는 뒤. */
  openHaveApp: '이미 앱이 있어요 · 열기',
  phoneNoApp: "앱을 받은 뒤 여기로 돌아와 '이미 앱이 있어요'를 눌러 주세요.",
  /** 안드로이드 칸 — 판 16 부터 Play 설치 출처로 초대가 이어진다(가입 뒤 바로 그 그룹). 아이폰은 phoneHow. */
  androidHow: '앱을 받아 가입하면 이 그룹 들어가기 화면이 바로 열려요.',
  macHow: '맥 앱에서 그룹 → 코드로 들어가기에 이 코드를 넣어 주세요.',
  macDownload: 'Mac용 다운로드',
  noApp: '아직 앱이 없다면',
  status: {
    not_found: { title: '없는 초대 코드예요', body: '코드가 바뀌었거나 잘못 적힌 링크일 수 있어요. 그룹장에게 새 링크를 받아 주세요.' },
    expired: { title: '기간이 지난 초대예요', body: '그룹장에게 새 링크를 받아 주세요.' },
    used_up: { title: '쓸 수 있는 횟수가 다 찼어요', body: '그룹장에게 새 링크를 받아 주세요.' },
    full: { title: '그룹 인원이 가득 찼어요', body: '그룹장에게 알려 주세요.' },
    not_enabled: { title: '그룹 기능이 곧 열려요', body: '열리면 이 링크로 바로 들어올 수 있어요. 앱을 미리 받아 두세요.' },
    unavailable: { title: '그룹 정보를 지금 불러오지 못했어요', body: '앱에서 아래 코드를 넣으면 들어올 수 있어요.' },
  },
} as const;

/** 코드를 보여 줄지 — 쓸 수 없는 코드(없음·만료·횟수 끝)는 숨긴다. */
export function showsCode(status: PreviewResult['status']): boolean {
  return status === 'ok' || status === 'not_enabled' || status === 'unavailable';
}
