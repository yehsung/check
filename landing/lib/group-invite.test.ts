// node --experimental-strip-types --test lib/group-invite.test.ts
// 그룹 초대 링크 페이지(/g/<코드>)의 순수 부분: 코드 정규화 · 응답 해석 · 서버 부르기(가짜 fetch) · 기기별 행동 · 문구 · 페이지 배선.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {
  INVITE_COPY,
  androidIntentUrl,
  fetchGroupPreview,
  firstGrapheme,
  groupPhotoUrl,
  IOS_LINK_HOSTS,
  iosAppUrl,
  iosOpenUrl,
  isPlausibleInviteCode,
  normalizeInviteCode,
  parsePreview,
  playStoreInviteUrl,
  showsCode,
  smartBannerAppId,
  type PreviewFetch,
} from './group-invite.ts';

const CONFIG = { url: 'https://example.supabase.co', anonKey: 'anon-key' };
const src = (rel: string) => readFileSync(new URL(rel, import.meta.url), 'utf8');

test('코드 정규화: 서버 lookup_team_by_code 와 같게 공백·하이픈을 지우고 대문자로, % 인코딩을 푼다', () => {
  assert.equal(normalizeInviteCode('ab-cd 12'), 'ABCD12');
  assert.equal(normalizeInviteCode('ab%20cd'), 'ABCD');
  assert.equal(normalizeInviteCode('%E0%A4%A'), '%E0%A4%A'); // 잘못된 인코딩은 그대로 → 모양 검사에서 걸림
  assert.equal(isPlausibleInviteCode('ABCD12'), true);
  assert.equal(isPlausibleInviteCode('ABC'), false);
  assert.equal(isPlausibleInviteCode('ABCD12%'), false);
  assert.equal(isPlausibleInviteCode('가나다라'), false);
  assert.equal(isPlausibleInviteCode('A'.repeat(33)), false);
});

test('응답 해석: ok 는 이름·인원·목표·승인제, 나머지 상태는 그대로, 모양이 틀리면 unavailable', () => {
  assert.deepEqual(parsePreview({ status: 'ok', team: { name: ' 파도 커피단 ', member_count: 7, weekly_goal_hours: 40, join_policy: 'approval', visibility: 'public' } }), {
    status: 'ok',
    group: { name: '파도 커피단', nameHidden: false, memberCount: 7, weeklyGoalHours: 40, needsApproval: true, photoUrl: null },
  });
  assert.deepEqual(parsePreview({ status: 'ok', team: { name: '종이 공방', member_count: 3, weekly_goal_hours: 0, join_policy: 'open' } }), {
    status: 'ok',
    group: { name: '종이 공방', nameHidden: false, memberCount: 3, weeklyGoalHours: null, needsApproval: false, photoUrl: null },
  });
  for (const s of ['not_found', 'expired', 'used_up', 'full', 'not_enabled'] as const) assert.deepEqual(parsePreview({ status: s }), { status: s });
  assert.deepEqual(parsePreview({ status: 'ok', team: { name: '', member_count: 2 } }), { status: 'unavailable' });
  assert.deepEqual(parsePreview({ status: 'ok' }), { status: 'unavailable' });
  assert.deepEqual(parsePreview({ status: 'weird' }), { status: 'unavailable' });
  assert.deepEqual(parsePreview(null), { status: 'unavailable' });
  assert.deepEqual(parsePreview([{ status: 'ok' }]), { status: 'unavailable' });
});

const V4 = '3f2b8c1e-9d4a-4c7b-8e21-5a6b7c8d9e0f.jpg';

test('그룹 사진: 꼴이 맞으면 공개 주소, 아니면 null(상태는 ok 그대로)', () => {
  const team = (photo_path: unknown) => ({ status: 'ok', team: { name: '파도 커피단', member_count: 7, photo_path } });
  const ok = parsePreview(team(V4), CONFIG.url);
  assert.equal(ok.status, 'ok');
  assert.equal(ok.status === 'ok' && ok.group.photoUrl, `https://example.supabase.co/storage/v1/object/public/team-photos/${V4}`);
  const bad: unknown[] = [
    null, '', 123,
    V4.toUpperCase(), V4.replace('.jpg', '.png'), V4.replace('.jpg', '.jpeg'),
    `0b1c2d3e-4f5a-4b6c-8d7e-9f0a1b2c3d4e/${V4}`, `../${V4}`,
    V4.replace('-4c7b-', '-1c7b-'), V4.replace('-8e21-', '-ce21-'),
    `${V4}\n`, ` ${V4}`,
  ];
  for (const p of bad) {
    const r = parsePreview(team(p), CONFIG.url);
    assert.equal(r.status, 'ok', JSON.stringify(p));
    assert.equal(r.status === 'ok' && r.group.photoUrl, null, JSON.stringify(p));
  }
  const noBase = parsePreview(team(V4));
  assert.equal(noBase.status === 'ok' && noBase.group.photoUrl, null, '서버 주소 없음 → 사진 없음');
  assert.equal(groupPhotoUrl(null, V4), null);
});

test('이름을 가린 그룹: name:null + name_hidden 이면 실패가 아니라 이름 없이 ok(F23), name_hidden 없이 비면 unavailable 그대로', () => {
  const r = parsePreview({ status: 'ok', team: { name: null, name_hidden: true, member_count: 4, join_policy: 'open', photo_path: V4 } }, CONFIG.url);
  assert.equal(r.status, 'ok');
  if (r.status !== 'ok') return;
  assert.equal(r.group.name, null);
  assert.equal(r.group.nameHidden, true);
  assert.equal(r.group.memberCount, 4);
  assert.ok(r.group.photoUrl, '사진은 이름과 따로(가리지 않았으면 보임)');
  assert.deepEqual(parsePreview({ status: 'ok', team: { name: null, member_count: 4 } }), { status: 'unavailable' });
  assert.deepEqual(parsePreview({ status: 'ok', team: { name: '', name_hidden: 'true', member_count: 4 } }), { status: 'unavailable' });
  const named = parsePreview({ status: 'ok', team: { name: '파도 커피단', name_hidden: false, member_count: 7 } });
  assert.equal(named.status === 'ok' && named.group.nameHidden, false);
  assert.equal(INVITE_COPY.hiddenName, '이름을 가린 그룹');
});

test('첫 글자 · 읽는 말: 세 앱과 같은 "<그룹 이름> 그룹 사진", 이름을 가렸으면 "그룹 사진"', () => {
  assert.equal(firstGrapheme('알고리즘'), '알');
  assert.equal(firstGrapheme('abc'), 'a');
  assert.equal(firstGrapheme('👨‍👩‍👧 가족'), '👨‍👩‍👧');
  assert.equal(firstGrapheme('   '), '');
  assert.equal(firstGrapheme(null), '');
  assert.equal(INVITE_COPY.photoLabel('파도 커피단'), '파도 커피단 그룹 사진');
  assert.equal(INVITE_COPY.photoLabel(null), '그룹 사진');
});

test('소마 두 상태: 깃발이 켜진 동안은 expired(이름·사진 없음), 끄면 다른 비공개 그룹처럼 ok — 랜딩은 서버 응답대로', async () => {
  assert.deepEqual(parsePreview({ status: 'expired' }, CONFIG.url), { status: 'expired' });
  assert.equal(showsCode('expired'), false);
  const off: PreviewFetch = async () => ({
    status: 200,
    json: async () => ({ status: 'ok', team: { name: '비공개 그룹', member_count: 30, weekly_goal_hours: 40, join_policy: 'approval', visibility: 'private', photo_path: V4 } }),
  });
  const r = await fetchGroupPreview(off, CONFIG, 'ABCD12');
  assert.equal(r.status, 'ok');
  if (r.status !== 'ok') return;
  assert.equal(r.group.needsApproval, true);
  assert.ok(r.group.photoUrl?.startsWith(CONFIG.url), '서버 주소로 시작하는 사진 주소');
  const strip = (s: string) => s.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\{\/\*[\s\S]*?\*\/\}/g, '').replace(/(^|[^:])\/\/.*$/gm, '$1');
  for (const f of ['./group-invite.ts', '../app/g/[code]/page.tsx', '../app/g/[code]/InvitePhoto.tsx']) {
    const body = strip(src(f));
    for (const w of ['admin_managed', 'soma', '소마']) assert.equal(body.includes(w), false, `${f}: ${w}`);
  }
});

test('서버 부르기: team_preview 에 anon 머리·{p_code}·no-store, 쿠키·사용자 토큰 없음', async () => {
  const calls: { url: string; init: Parameters<PreviewFetch>[1] }[] = [];
  const fake: PreviewFetch = async (url, init) => {
    calls.push({ url, init });
    return { status: 200, json: async () => ({ status: 'ok', team: { name: '아잉 데모팀', member_count: 5, weekly_goal_hours: 40, join_policy: 'open' } }) };
  };
  const r = await fetchGroupPreview(fake, CONFIG, 'ABCD12');
  assert.equal(r.status, 'ok');
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, 'https://example.supabase.co/rest/v1/rpc/team_preview');
  assert.equal(calls[0].init.method, 'POST');
  assert.equal(calls[0].init.cache, 'no-store');
  assert.deepEqual(JSON.parse(calls[0].init.body), { p_code: 'ABCD12' });
  assert.equal(calls[0].init.headers.apikey, 'anon-key');
  assert.equal(calls[0].init.headers.Authorization, 'Bearer anon-key');
  assert.equal(Object.keys(calls[0].init.headers).some((k) => k.toLowerCase() === 'cookie'), false);
});

test('서버 부르기: 모양이 틀린 코드는 부르지 않고 not_found, 설정이 없으면 unavailable, HTTP 실패·예외도 unavailable', async () => {
  let n = 0;
  const counting: PreviewFetch = async () => {
    n++;
    return { status: 200, json: async () => ({ status: 'ok' }) };
  };
  assert.deepEqual(await fetchGroupPreview(counting, CONFIG, 'AB'), { status: 'not_found' });
  assert.deepEqual(await fetchGroupPreview(counting, null, 'ABCD12'), { status: 'unavailable' });
  assert.equal(n, 0);
  assert.deepEqual(await fetchGroupPreview(async () => ({ status: 404, json: async () => ({}) }), CONFIG, 'ABCD12'), { status: 'unavailable' });
  assert.deepEqual(await fetchGroupPreview(async () => { throw new Error('net'); }, CONFIG, 'ABCD12'), { status: 'unavailable' });
  // 서버가 아직 team_preview 를 모르면(켜는 날 전 배포) 404 → unavailable(코드는 보여 줌)
  assert.equal(showsCode('unavailable'), true);
});

test('코드를 보여 줄지: 쓸 수 있는 코드만(없음·만료·횟수 끝·가득 참은 숨김)', () => {
  assert.equal(showsCode('ok'), true);
  assert.equal(showsCode('not_enabled'), true);
  for (const s of ['not_found', 'expired', 'used_up', 'full'] as const) assert.equal(showsCode(s), false, s);
});

test('안드로이드 intent: https 로 이 주소를 우리 패키지에 넘기고, 앱이 없으면 Play 스토어로', () => {
  const u = androidIntentUrl('aing-check.vercel.app', 'ABCD12', 'https://play.google.com/store/apps/details?id=com.yehsung.aingcheck');
  assert.equal(
    u,
    'intent://aing-check.vercel.app/g/ABCD12#Intent;scheme=https;package=com.yehsung.aingcheck;S.browser_fallback_url=https%3A%2F%2Fplay.google.com%2Fstore%2Fapps%2Fdetails%3Fid%3Dcom.yehsung.aingcheck;end',
  );
});

test('Play 주소에 초대 싣기: referrer=aing_invite%3D<코드> · 원래 id 그대로 · 앱이 꺼내는 글은 aing_invite=<코드>', () => {
  const store = 'https://play.google.com/store/apps/details?id=com.yehsung.aingcheck';
  const u = playStoreInviteUrl(store, 'AB12CD');
  assert.equal(u, 'https://play.google.com/store/apps/details?id=com.yehsung.aingcheck&referrer=aing_invite%3DAB12CD');
  // Play 가 referrer 값을 한 번 풀어 앱에 넘긴다 → 앱(InstallReferrerInvite.code)이 '&' 로 나눠 aing_invite 를 찾는다
  const handed = new URL(u).searchParams.get('referrer');
  assert.equal(handed, 'aing_invite=AB12CD');
  assert.equal(new URL(u).searchParams.get('id'), 'com.yehsung.aingcheck');
  // 앱이 없을 때 intent 가 가는 곳에도 그대로 실린다(한 번 더 인코딩 — 브라우저가 풀어 이 주소로 간다)
  const intent = androidIntentUrl('aing-check.vercel.app', 'AB12CD', u);
  const fb = /S\.browser_fallback_url=([^;]+);/.exec(intent)?.[1];
  assert.equal(decodeURIComponent(fb ?? ''), u);
});

test('초대 페이지 안드로이드 칸: 앱에서 열기의 Play 길과 Play 배지가 같은 초대 실은 주소 · 쓸 수 없는 코드면 맨 주소', () => {
  const ui = src('../app/g/[code]/InviteActions.tsx');
  assert.match(ui, /const playUrl = showCode \? playStoreInviteUrl\(LINKS\.androidStore, code\) : LINKS\.androidStore;/);
  const android = ui.slice(ui.indexOf('data-invite-device="android"'), ui.indexOf('data-invite-device="desktop"'));
  assert.match(android, /androidIntentUrl\(siteHost, code, playUrl\)/);
  assert.match(android, /<PlayStoreBadge[^>]*placement="invite-android"[^>]*href=\{playUrl\}/);
  // 아이폰·컴퓨터 칸은 그대로(컴퓨터 Play 웹은 다른 기기에 깔아 설치 출처가 이어지지 않는다)
  const desk = ui.slice(ui.indexOf('data-invite-device="desktop"'));
  assert.equal(desk.includes('playUrl'), false);
  const badge = src('../components/ui/PlayStoreBadge.tsx');
  assert.match(badge, /href=\{href \?\? LINKS\.androidStore\}/);
});

test('안내 글: 안드로이드 칸은 가입 뒤 바로 그 그룹(판 16~) · 아이폰 칸은 앱 받기 · 코드 넣기 · 한 줄', () => {
  const ui = src('../app/g/[code]/InviteActions.tsx');
  const ios = ui.slice(ui.indexOf('data-invite-device="ios"'), ui.indexOf('data-invite-device="android"'));
  const android = ui.slice(ui.indexOf('data-invite-device="android"'), ui.indexOf('data-invite-device="desktop"'));
  assert.match(ios, /\{noApp \? INVITE_COPY\.phoneNoApp : INVITE_COPY\.phoneHow\}/);
  assert.equal(INVITE_COPY.phoneNoApp, "앱을 받은 뒤 여기로 돌아와 '이미 앱이 있어요'를 눌러 주세요.");
  assert.ok(INVITE_COPY.openHaveApp.startsWith('이미 앱이 있어요'));
  assert.match(android, /\{INVITE_COPY\.androidHow\}/);
  assert.equal(android.includes('phoneHow'), false);
  assert.equal(INVITE_COPY.androidHow, '앱을 받아 가입하면 이 그룹 들어가기 화면이 바로 열려요.');
  assert.equal(INVITE_COPY.phoneHow, "앱이 없으면 먼저 받아 주세요. 앱에서 '초대 코드 넣기'를 눌러 이 코드를 넣어도 돼요.");
  // 글 속 단추 이름은 아이폰 앱의 실제 이름과 같다
  assert.match(src('../../Sources/CheckMobileKit/Groups/GroupsText.swift'), /enterCode = "초대 코드 넣기"/);
});

test('아이폰 앱에서 열기: 지금 화면과 다른 도메인의 같은 초대 링크 · 두 주소 모두 앱이 받고 연결 파일에 있다', () => {
  assert.equal(iosOpenUrl('aing-check.com', 'AB12CD34'), 'https://aing-check.vercel.app/g/AB12CD34?app=none');
  assert.equal(iosOpenUrl('aing-check.vercel.app', 'AB12CD34'), 'https://aing-check.com/g/AB12CD34?app=none');
  assert.equal(iosOpenUrl('AING-CHECK.vercel.app:443', 'AB12CD34'), 'https://aing-check.com/g/AB12CD34?app=none');
  // 모르는 화면(미리보기 배포 · 로컬)이면 옛 판 앱도 받는 주소
  assert.equal(iosOpenUrl(null, 'AB12CD34'), 'https://aing-check.vercel.app/g/AB12CD34?app=none');
  // 운영 바탕의 앱 소스는 1.0.27 앞이라 새 주소가 없을 수 있다 — 옛 주소만 여기서 잰다(둘째는 시뮬레이터로 확인)
  assert.ok(src('../../Sources/CheckMobileShared/AingRoute.swift').includes(IOS_LINK_HOSTS[0]));
  const page = src('../app/g/[code]/page.tsx');
  assert.match(page, /iosOpenUrl\(\(await headers\(\)\)\.get\("host"\), code\)/);
  assert.match(page, /const noApp = \(await searchParams\)\[NO_APP_PARAM\] === NO_APP_VALUE;/);
});

test('아이폰 칸 차례: 처음엔 앱에서 열기가 먼저 · 앱이 없어 넘어오면 App Store 가 먼저 · aingcheck:// 는 이미 앱이 있어요 단추에만', () => {
  assert.equal(iosAppUrl('AB12CD34'), 'aingcheck://g/AB12CD34');
  const route = src('../../Sources/CheckMobileShared/AingRoute.swift');
  assert.match(route, /static let scheme = "aingcheck"/);
  assert.match(route, /case \("g", 1\)/);
  const ui = src('../app/g/[code]/InviteActions.tsx');
  const ios = ui.slice(ui.indexOf('data-invite-device="ios"'), ui.indexOf('data-invite-device="android"'));
  assert.match(ios, /\{showCode && !noApp \? \(\s*<a href=\{iosUrl\} data-cta="invite-open-ios" className=\{glassButtonClass\("primary", "l"\)\}>\s*\{INVITE_COPY\.openApp\}/);
  assert.match(ios, /\{showCode && noApp \? \(\s*<a href=\{iosAppUrl\(code\)\} data-cta="invite-open-ios-have" className=\{glassButtonClass\("glass", "l"\)\}>\s*\{INVITE_COPY\.openHaveApp\}/);
  const badge = ios.indexOf('<AppStoreBadge');
  assert.ok(ios.indexOf('"invite-open-ios"') < badge && badge < ios.indexOf('"invite-open-ios-have"'));
  assert.equal(ui.split('iosAppUrl(code)').length - 1, 1, '아이폰 칸에만');
  const rest = ui.slice(ui.indexOf('data-invite-device="android"'));
  assert.equal(/noApp\b|iosUrl/.test(rest.replace(/INVITE_COPY\.noApp/g, '')), false, '안드로이드·컴퓨터 칸은 그대로');
});

test('초대 페이지 메뉴바: 안드로이드 Play 스토어 버튼도 같은 초대 실은 주소(이 페이지만 · 다른 페이지 메뉴바는 맨 주소)', () => {
  const page = src('../app/g/[code]/page.tsx');
  assert.match(page, /const playUrl = showCode \? playStoreInviteUrl\(LINKS\.androidStore, code\) : undefined;/);
  assert.match(page, /<LicensesNav androidStoreHref=\{playUrl\} \/>/);
  assert.match(page, /<InviteActions code=\{code\} showCode=\{showCode\}/);
  assert.match(src('../components/site/LicensesNav.tsx'), /androidHref=\{androidStoreHref\}/);
  assert.match(src('../components/ui/DownloadCTA.tsx'), /href=\{androidHref \?\? LINKS\.androidStore\}[^>]*data-cta="nav-android"/);
});

test('아이폰 스마트 배너: App Store id 와 이 페이지 주소', () => {
  assert.equal(smartBannerAppId('https://apps.apple.com/app/id6812768622'), '6812768622');
  assert.equal(smartBannerAppId('https://apps.apple.com/app/x'), null);
  // 루트 레이아웃의 itunes 를 덮어쓴다(other 로 따로 달면 meta 가 둘이 된다)
  assert.match(src('../app/g/[code]/page.tsx'), /itunes: \{ appId, appArgument: pageUrl \}/);
});

test('문구: 상태마다 제목·본문이 있고, 랜딩 금지어가 없다', () => {
  for (const s of ['not_found', 'expired', 'used_up', 'full', 'not_enabled', 'unavailable'] as const) {
    assert.ok(INVITE_COPY.status[s].title.length > 0 && INVITE_COPY.status[s].body.length > 0, s);
  }
  const all = JSON.stringify(INVITE_COPY) + src('../app/g/[code]/page.tsx') + src('../app/g/[code]/InviteActions.tsx') + src('../app/g/[code]/InvitePhoto.tsx');
  for (const w of ['판돈', '센터', '이메일 인증', '도박']) assert.equal(all.includes(w), false, w);
});

test('페이지 배선: 검색 제외(noindex) · 그룹 이름은 제목·미리보기에 싣지 않음 · 요청마다 렌더 · 그룹 이름은 시스템 글꼴', () => {
  const page = src('../app/g/[code]/page.tsx');
  assert.match(page, /robots:\s*\{\s*index:\s*false,\s*follow:\s*false\s*\}/);
  assert.match(page, /export const dynamic = "force-dynamic"/);
  const meta = page.slice(page.indexOf('generateMetadata'), page.indexOf('const CONFIG'));
  assert.equal(meta.includes('group.name'), false, '메타에 그룹 이름 없음');
  assert.match(page, /data-group-name=""/);
  assert.match(page, /\[font-family:var\(--font-sans\)\]/);
  assert.equal(meta.includes('photo'), false, '메타에 그룹 사진 없음');
  assert.match(page, /result\.group\.photoUrl \? <InvitePhoto /);
  assert.match(page, /result\.group\.name \?\? INVITE_COPY\.hiddenName/);
  assert.equal(/from ["']next\/image["']/.test(page), false);
  const photo = src('../app/g/[code]/InvitePhoto.tsx');
  for (const must of ['size-24', 'rounded-[28%]', 'role="img"', 'aria-label={INVITE_COPY.photoLabel(name)}', 'backgroundImage']) {
    assert.ok(photo.includes(must), `InvitePhoto: ${must}`);
  }
  // 깨진 사진에 WebKit 이 '?' 표시를 그리지 않게 <img> 를 쓰지 않는다 · 리퍼러는 페이지 정책으로 막는다
  assert.equal(/<img\b/.test(photo.replace(/\/\/.*$/gm, '')), false, '<img> 없음');
  assert.match(meta, /referrer: "no-referrer"/);
  assert.equal(/from ["']next\/image["']/.test(photo), false);
  assert.equal(photo.includes('"use client"'), false, '서버 컴포넌트(JS 없음)');
  const box = photo.slice(photo.indexOf('<div'), photo.indexOf('>', photo.indexOf('data-group-photo')));
  assert.equal(box.includes('aria-hidden'), false, '표지 상자에는 aria-hidden 이 없다(읽는 말이 숨는다)');
});

test('기기별 벌: 아이폰 App Store · 안드로이드 Play + 앱에서 열기 · 컴퓨터는 Mac 다운로드와 두 스토어(짝 노출)', () => {
  const ui = src('../app/g/[code]/InviteActions.tsx');
  const block = (dev: string) => ui.slice(ui.indexOf(`data-invite-device="${dev}"`), ui.indexOf('</div>\n\n', ui.indexOf(`data-invite-device="${dev}"`)));
  assert.match(block('ios'), /<AppStoreBadge/);
  assert.equal(block('ios').includes('PlayStoreBadge'), false);
  assert.match(block('android'), /<PlayStoreBadge/);
  assert.match(block('android'), /androidIntentUrl/);
  assert.equal(block('android').includes('AppStoreBadge'), false);
  assert.match(block('desktop'), /<DownloadCTA/);
  assert.match(block('desktop'), /<AppStoreBadge/);
  assert.match(block('desktop'), /<PlayStoreBadge/);
});

test('앱 열기 파일: 아이폰 연결 도메인 파일은 /g/* 를 우리 앱(팀 ID·번들 — ios/project.yml)에 넘기고, 안드로이드 파일은 있으면 서명 값이 채워져 있다', async () => {
  const { existsSync } = await import('node:fs');
  const aasa = JSON.parse(src('../public/.well-known/apple-app-site-association'));
  const yml = src('../../ios/project.yml');
  const team = /DEVELOPMENT_TEAM:\s*(\w+)/.exec(yml)?.[1];
  assert.ok(team, 'ios/project.yml 팀 ID');
  const detail = aasa.applinks.details[0];
  assert.deepEqual(detail.appIDs, [`${team}.com.yehsung.aingcheck`]);
  assert.deepEqual(detail.components.map((c: { '/': string }) => c['/']), ['/g/*']);
  const vercel = JSON.parse(src('../vercel.json'));
  const ct = vercel.headers.find((h: { source: string }) => h.source === '/.well-known/apple-app-site-association');
  assert.equal(ct?.headers?.[0]?.value, 'application/json');
  const al = new URL('../public/.well-known/assetlinks.json', import.meta.url);
  if (existsSync(al)) {
    const links = JSON.parse(readFileSync(al, 'utf8'));
    assert.equal(links[0].target.package_name, 'com.yehsung.aingcheck');
    for (const fp of links[0].target.sha256_cert_fingerprints) assert.match(fp, /^([0-9A-F]{2}:){31}[0-9A-F]{2}$/);
  }
});
