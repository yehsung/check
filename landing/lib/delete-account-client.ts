// 원본: Sources/CheckMobileKit/Session/MobileSessionStore.swift @ 1b8260d (deleteAccount 순서 — 290–345)
// 원본: Sources/CheckCore/SupabaseWorkService.swift @ 1b8260d (signIn 92–104 · deleteAvatarFile 429–457 · signOut 459–470 · deleteMyAccount 472–498 · 재설정 OTP 1320–1370)
// 원본: Sources/CheckCore/SupabaseWorkHTTP.swift @ 1b8260d (요청 머리 apikey·Authorization — 55–80)
// 원본: Sources/CheckMobileKit/Session/MobilePasswordResetStore.swift @ 1b8260d (코드 받기 왕복 전후 requestCode — 139–178)
// 원본: Sources/CheckCore/AvatarFolder.swift @ a1f720d7b (AvatarPath.ownedFolderObject 52–58 · deleteFolderAvatarIfAny 179–187) ·
//       Sources/check/WorkTimerStoreMacEdition.swift @ a1f720d7b (finishAccountDeletion 순서 — 옛 사진 → 폴더 사진 → RPC, 339–344)
//
// 웹 계정 삭제의 **왕복** — 브라우저가 Supabase 를 직접 부른다(E§9.6). Vercel 서버를 거치지 않는 이유: 모든 요청이 Vercel IP 하나로
// 보이면 GoTrue 의 IP 기준 제한이 전원을 한꺼번에 막는다. fetch 는 주입받는다(시험은 가짜 fetch 로 순서·머리·본문을 잰다).
//
// 순서가 계약이다(앱 MobileSessionStore.deleteAccount 그대로):
//   1. 본인 확인 — 비밀번호(`/auth/v1/token?grant_type=password`) 또는 메일 코드(`/auth/v1/verify`, type recovery).
//      실패하면 **삭제 RPC 를 부르지 않는다**.
//   2. 프로필 사진 지우기 — 결과를 보지 않는다(최선 노력). 서버 함수는 Storage 표에 직접 못 써서 사진만 남긴다(2026-09-18 실측).
//      사진 한 장 때문에 계정 삭제가 막히면 안 된다.
//      2a. 옛 경로 `DELETE /storage/v1/object/avatars/<uid>.jpg`(옛 판 그대로 — 12-01 뒤 정책이 없어 지워지지 않지만 요청은 남긴다).
//      2b. 새 경로(12-01 뒤 모든 사진) — `GET /rest/v1/profiles?select=avatar_url&id=eq.<uid>` 로 지금 사진 주소를 읽고, 그것이
//          내 폴더 `avatars/<uid 소문자>/<이름>.jpg` 이면 그 파일만 `DELETE`(D01 — 맥·아이폰·안드로이드와 같은 순서). 남는 파일은
//          서버 매일 청소(storage-purge, 04:17 KST)가 치운다 — 지금 운영은 최대 약 이틀 걸리고 실패 경보가 없다(서버 초안
//          20261218013200 이 들어가면 바로 청소). 여기서 먼저 지우는 것은 지운 사람의 얼굴이 공개 주소로 그동안 보이지 않게 하는 것이다.
//   3. `POST /rest/v1/rpc/delete_my_account` 본문 `{}` — 1 에서 받은 **새 토큰**으로.
//   4. 3 이 실패했을 때만 그 세션을 `logout?scope=local` 로 닫는다(성공했으면 cascade 로 세션이 이미 없다).
// 토큰은 이 함수들의 지역 변수로만 산다 — 화면 상태·저장소·로그 어디에도 남기지 않는다.
// 맨 아래 흐름 섬 손잡이(browserFetchFrom · requestCodeFlow · submitFlow)는 화면이 부른다 — 이벤트 ↔ 왕복 사상도 여기서 잰다.

import {
  classifyHttpFailure,
  deletionRequest,
  type CallKind,
  type DeleteAccountConfig,
  type DeleteAccountEvent,
  type DeleteAccountState,
  type DeletionRequest,
  type Failure,
  type Stage,
} from './delete-account.ts';

/** 브라우저 fetch 중 이 파일이 쓰는 모양만. */
export type FetchLike = (url: string, init: { method: string; headers: Record<string, string>; body?: string }) => Promise<{
  readonly status: number;
  text(): Promise<string>;
}>;

export interface AuthSession {
  readonly accessToken: string;
  readonly userId: string;
}

export type Result<T> = { readonly ok: true; readonly value: T } | { readonly ok: false; readonly failure: Failure };

type Raw = { readonly status: number; readonly text: string } | null;

/**
 * 요청 하나. 머리는 앱(SupabaseWorkHTTP.send)과 같다 — `apikey` 는 늘 anon 키, `Authorization` 은 로그인 토큰이 있으면 그것,
 * 없으면 anon 키. 연결 자체가 실패하면(CORS 거절 포함) null.
 */
async function send(fetchFn: FetchLike, config: DeleteAccountConfig, path: string, method: string, accessToken: string | null, body: unknown): Promise<Raw> {
  const headers: Record<string, string> = {
    apikey: config.anonKey,
    Authorization: `Bearer ${accessToken ?? config.anonKey}`,
    Accept: 'application/json',
  };
  const init: { method: string; headers: Record<string, string>; body?: string } = { method, headers };
  if (body !== undefined) {
    headers['Content-Type'] = 'application/json';
    init.body = JSON.stringify(body);
  }
  try {
    const res = await fetchFn(`${config.url}${path}`, init);
    let text = '';
    try {
      text = await res.text();
    } catch {
      text = '';
    }
    return { status: res.status, text };
  } catch {
    return null;
  }
}

function failed<T>(raw: Raw, call: CallKind): Result<T> {
  if (raw === null) return { ok: false, failure: { kind: 'network' } };
  return { ok: false, failure: classifyHttpFailure(raw.status, raw.text, call) };
}

const ok2xx = (raw: Raw): raw is { status: number; text: string } => raw !== null && raw.status >= 200 && raw.status < 300;

/** 로그인·코드 검증 응답(같은 봉투 `{access_token, user:{id}}`) → 세션. 모양이 다르면 거절로 본다(빈 토큰으로 삭제를 부르지 않는다). */
function sessionFrom(raw: { status: number; text: string }): Result<AuthSession> {
  try {
    const parsed = JSON.parse(raw.text) as { access_token?: unknown; user?: { id?: unknown } };
    const accessToken = typeof parsed.access_token === 'string' ? parsed.access_token : '';
    const userId = parsed.user && typeof parsed.user.id === 'string' ? parsed.user.id : '';
    if (accessToken && userId) return { ok: true, value: { accessToken, userId } };
  } catch {
    // 아래로
  }
  return { ok: false, failure: { kind: 'rejected', status: raw.status } };
}

export async function signInWithPassword(fetchFn: FetchLike, config: DeleteAccountConfig, email: string, password: string): Promise<Result<AuthSession>> {
  const raw = await send(fetchFn, config, '/auth/v1/token?grant_type=password', 'POST', null, { email, password });
  return ok2xx(raw) ? sessionFrom(raw) : failed(raw, 'password');
}

/** 재설정 코드 메일. **계정이 없어도 200** 이다(GoTrue 가 계정 유무를 흘리지 않는다) — 화면 문구도 성공/실패로 유무를 말하지 않는다. */
export async function sendRecoveryCode(fetchFn: FetchLike, config: DeleteAccountConfig, email: string): Promise<Result<null>> {
  const raw = await send(fetchFn, config, '/auth/v1/recover', 'POST', null, { email });
  return ok2xx(raw) ? { ok: true, value: null } : failed(raw, 'recovery');
}

/** 6자리 코드 → 세션. type 은 반드시 "recovery"(다른 값은 서버가 같은 403 으로 되돌려 "코드가 틀렸다"고 거짓말하게 된다). */
export async function verifyRecoveryCode(fetchFn: FetchLike, config: DeleteAccountConfig, email: string, code: string): Promise<Result<AuthSession>> {
  const raw = await send(fetchFn, config, '/auth/v1/verify', 'POST', null, { email, token: code, type: 'recovery' });
  return ok2xx(raw) ? sessionFrom(raw) : failed(raw, 'recovery');
}

/** 프로필 사진 파일 — 결과를 버리는 것이 이 경로의 계약이다(없던 사람의 404 도 정상). */
export async function deleteAvatarIfAny(fetchFn: FetchLike, config: DeleteAccountConfig, session: AuthSession): Promise<void> {
  await send(fetchFn, config, `/storage/v1/object/avatars/${encodeURIComponent(session.userId)}.jpg`, 'DELETE', session.accessToken, undefined);
}

/** 공개 주소에서 버킷 안 경로가 시작하는 표지(CheckCore AvatarPath.publicMarker 와 같다). */
const AVATAR_PUBLIC_MARKER = '/storage/v1/object/public/avatars/';
/** 서버 올리기 정책의 파일 이름 모양(AvatarPath.isServerFileName — `[A-Za-z0-9][A-Za-z0-9_-]{0,63}\.jpg`). */
const AVATAR_FILE_NAME = /^[A-Za-z0-9][A-Za-z0-9_-]{0,63}\.jpg$/;
/** 폴더 이름으로 쓸 수 있는 uid(소문자 · 숫자 · `-` 만, 비지 않음 — AvatarPath.isSafeOwner). */
const SAFE_OWNER = /^[a-z0-9-]+$/;

/** ASCII 대문자만 소문자로(로캘 규칙을 타지 않게 — AvatarPath.asciiLowercase). 정책이 `auth.uid()::text`(소문자)와 글자 그대로 견준다. */
const asciiLowercase = (text: string): string => text.replace(/[A-Z]/g, (c) => String.fromCharCode(c.charCodeAt(0) + 32));

/**
 * avatar_url 이 **내 폴더**(`<uid 소문자>/`) 안 서버 모양 파일을 가리키면 버킷 안 경로(`<uid>/<이름>.jpg`), 아니면 null
 * (CheckCore AvatarPath.ownedFolderObject 이식 — 지워도 되는 것은 이것뿐). 내 폴더 밖 · 옛 `<uid>.jpg` · 경로 거슬러 오르기(`..`) ·
 * 퍼센트 글자 · 하위 폴더 · 표지 없는 주소는 모두 null. 순수 함수.
 */
export function ownedFolderAvatarPath(avatarUrl: unknown, userId: string): string | null {
  const owner = asciiLowercase(userId);
  if (typeof avatarUrl !== 'string' || !SAFE_OWNER.test(owner)) return null;
  const at = avatarUrl.indexOf(AVATAR_PUBLIC_MARKER);
  if (at < 0) return null;
  const path = avatarUrl.slice(at + AVATAR_PUBLIC_MARKER.length).split(/[?#]/, 1)[0];
  const parts = path.split('/');
  if (parts.length !== 2 || parts[0] !== owner || !AVATAR_FILE_NAME.test(parts[1])) return null;
  return path;
}

/**
 * 새 경로 프로필 사진(`avatars/<uid 소문자>/<이름>.jpg`) — 최선 노력(CheckCore deleteFolderAvatarIfAny 이식, D01).
 * 지금 profiles.avatar_url 을 이 세션 토큰으로 읽어(RLS 'group: read own profile') 내 폴더 안 파일이면 그 파일만 DELETE
 * (Storage 정책 'avatar folder owner can delete'). 읽기 실패 · 행 없음 · 모양이 다름 · 지우기 실패는 모두 조용히 넘어가고 **던지지 않는다**
 * (계정 삭제를 막지 않는다). 남은 파일은 서버 매일 청소가 치운다. uid 가 폴더 이름이 될 수 없는 모양이면 읽기 요청도 보내지 않는다.
 */
export async function deleteFolderAvatarIfAny(fetchFn: FetchLike, config: DeleteAccountConfig, session: AuthSession): Promise<void> {
  try {
    if (!SAFE_OWNER.test(asciiLowercase(session.userId))) return;
    const raw = await send(fetchFn, config, `/rest/v1/profiles?select=avatar_url&id=eq.${encodeURIComponent(session.userId)}`, 'GET', session.accessToken, undefined);
    if (!ok2xx(raw)) return;
    let avatarUrl: unknown = null;
    try {
      const rows = JSON.parse(raw.text) as unknown;
      const first: unknown = Array.isArray(rows) ? rows[0] : null;
      if (first && typeof first === 'object') avatarUrl = (first as { avatar_url?: unknown }).avatar_url;
    } catch {
      return;
    }
    const path = ownedFolderAvatarPath(avatarUrl, session.userId);
    if (!path) return;
    await send(fetchFn, config, `/storage/v1/object/avatars/${path}`, 'DELETE', session.accessToken, undefined);
  } catch {
    // 최선 노력 — 어떤 실패도 삭제를 막지 않는다
  }
}

// INV-SupabaseWorkService-d348f33f 이식: delete_my_account 는 본인 계정에만 작용한다(누구를 지울지는 **토큰이** 정한다 — 인자 없음).
//   그래서 맥·폰과 같은 서버 함수를 웹도 그대로 부른다. 인자 없는 RPC 라 본문은 `{}`(PostgREST 는 본문 키 집합으로 함수를 고른다).
export async function deleteMyAccount(fetchFn: FetchLike, config: DeleteAccountConfig, session: AuthSession): Promise<Result<null>> {
  const raw = await send(fetchFn, config, '/rest/v1/rpc/delete_my_account', 'POST', session.accessToken, {});
  return ok2xx(raw) ? { ok: true, value: null } : failed(raw, 'rpc');
}

/** 이 토큰의 세션 하나만 닫는다. **scope=local 이 요점** — 기본(global)이면 같은 계정의 맥·폰 세션까지 끊긴다. */
export async function signOutLocal(fetchFn: FetchLike, config: DeleteAccountConfig, session: AuthSession): Promise<void> {
  await send(fetchFn, config, '/auth/v1/logout?scope=local', 'POST', session.accessToken, undefined);
}

export type DeletionOutcome = { readonly ok: true } | { readonly ok: false; readonly failure: Failure; readonly stage: Stage };

/** 본인 확인을 마친 세션으로 2~4 단계. 사진 둘(2a 옛 경로 → 2b 새 폴더 경로)은 결과와 상관없이 RPC 로 넘어간다. */
export async function deleteWithSession(fetchFn: FetchLike, config: DeleteAccountConfig, session: AuthSession): Promise<DeletionOutcome> {
  await deleteAvatarIfAny(fetchFn, config, session);
  await deleteFolderAvatarIfAny(fetchFn, config, session);
  const deleted = await deleteMyAccount(fetchFn, config, session);
  if (deleted.ok) return { ok: true };
  await signOutLocal(fetchFn, config, session);
  return { ok: false, failure: deleted.failure, stage: 'delete' };
}

/** 상태기계가 'deleting' 으로 넘긴 요청 하나를 끝까지. */
export async function runDeletion(fetchFn: FetchLike, config: DeleteAccountConfig, request: DeletionRequest): Promise<DeletionOutcome> {
  const auth =
    request.mode === 'password'
      ? await signInWithPassword(fetchFn, config, request.email, request.password)
      : await verifyRecoveryCode(fetchFn, config, request.email, request.code);
  if (!auth.ok) return { ok: false, failure: auth.failure, stage: request.mode === 'password' ? 'signIn' : 'verify' };
  return deleteWithSession(fetchFn, config, auth.value);
}

// ---------------------------------------------------------------------------------------------------------------
// 흐름 섬의 손잡이 — 화면(app/delete-account/DeleteAccountFlow.tsx)은 아래 셋을 부르기만 한다. 상태기계 이벤트 ↔ 왕복의 사상과
// 브라우저 fetch 옵션이 여기 있어서 가짜 fetch·가짜 시계로 잰다(화면 파일은 렌더만 남는다).

/** 브라우저 fetch 에 실제로 넘기는 옵션 — 이 흐름이 쓰는 모양만(시험이 받아 잰다). */
export interface BrowserRequestInit {
  readonly method: string;
  readonly headers: Record<string, string>;
  readonly body?: string;
  readonly mode: 'cors';
  readonly credentials: 'omit';
  readonly cache: 'no-store';
  readonly referrerPolicy: 'no-referrer';
}

export type BrowserFetch = (url: string, init: BrowserRequestInit) => Promise<{ readonly status: number; text(): Promise<string> }>;

/**
 * 브라우저 fetch → 이 흐름의 FetchLike. Supabase 는 다른 출처라 CORS 로 가고, **쿠키는 싣지 않는다**(credentials 'omit').
 * 'include' 면 Supabase 게이트웨이의 `Access-Control-Allow-Origin: *` 응답을 브라우저가 거절해 모든 왕복이 연결 실패(network)가 된다
 * (자격 증명을 실은 요청에는 와일드카드 출처가 안 된다 — Fetch 표준). 캐시·리퍼러도 남기지 않는다(토큰·비밀번호가 오가는 요청이다).
 */
export function browserFetchFrom(fetchImpl: BrowserFetch): FetchLike {
  return (url, init) => fetchImpl(url, { ...init, mode: 'cors', credentials: 'omit', cache: 'no-store', referrerPolicy: 'no-referrer' });
}

/** 이벤트 처리기가 쓰는 손잡이(렌더 밖에서 돈다 — 시각 읽기·왕복은 여기서만). */
export interface FlowContext {
  readonly config: DeleteAccountConfig;
  readonly fetch: FetchLike;
  /** 지금 시각(epoch ms). 쿨다운이 이 값으로 잠긴다. */
  readonly now: () => number;
  /** 이벤트 처리의 진실(화면의 ref) — 두 번 누르기가 렌더 사이에 끼어들어도 같은 요청이 두 번 나가지 않게 첫 누름이 곧바로 바꾼다. */
  readonly current: () => DeleteAccountState;
  readonly apply: (e: DeleteAccountEvent) => DeleteAccountState;
  /** 왕복이 끝난 시각을 화면 시계에 알린다(남은 초를 곧바로 다시 그리게). */
  readonly tick: (now: number) => void;
}

/** [코드 받기]·[다시 받기]. 형식·쿨다운은 상태기계가 왕복 전에 거르고, 보낼 주소는 상태기계가 정규화한 값이다. */
export async function requestCodeFlow(ctx: FlowContext): Promise<void> {
  if (ctx.current().phase !== 'editing') return;
  const next = ctx.apply({ type: 'requestCode', now: ctx.now() });
  if (next.phase !== 'sendingCode') return;
  const result = await sendRecoveryCode(ctx.fetch, ctx.config, next.email);
  const t = ctx.now();
  ctx.tick(t);
  ctx.apply(result.ok ? { type: 'codeSent', now: t } : { type: 'codeSendFailed', failure: result.failure, now: t });
}

/** [계정 영구 삭제](흐름 B 첫 화면의 Enter 는 [코드 받기]). 첫 누름이 곧바로 phase 를 바꿔 두 번째 누름은 아무것도 보내지 않는다. */
export async function submitFlow(ctx: FlowContext): Promise<void> {
  const s = ctx.current();
  if (s.phase !== 'editing') return;
  if (s.mode === 'code' && s.codeSentTo === null) return requestCodeFlow(ctx);
  const request = deletionRequest(ctx.apply({ type: 'submit' }));
  if (!request) return;
  const outcome = await runDeletion(ctx.fetch, ctx.config, request);
  ctx.apply(outcome.ok ? { type: 'deleted' } : { type: 'deleteFailed', failure: outcome.failure, stage: outcome.stage });
}
