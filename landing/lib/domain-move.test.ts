// node --experimental-strip-types --test lib/domain-move.test.ts
// 주소 옮김(2026-12-17 · aing-check.vercel.app → aing-check.com): 옛 주소에서 새 주소로 넘기되, 지금 나간 폰 앱이
// 옛 주소만 알아서 옛 주소에 그대로 남겨야 하는 것(앱 열기 파일 · 초대 링크 /g 와 그 페이지가 부르는 파일)은 넘기지 않는다.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { APP_LINK_HOST } from './site.ts';

const read = (rel: string) => readFileSync(new URL(rel, import.meta.url), 'utf8');
const CONFIG = read('../next.config.ts');

/** next.config.ts 의 넘김 규칙 source 에서 경로 정규식을 꺼내 실제 경로에 대 본다(path-to-regexp 의 /:path(<re>) 꼴). */
function redirectMatcher(): RegExp {
  const m = /source:\s*"\/:path\((.*)\)",/.exec(CONFIG);
  assert.ok(m, 'next.config.ts 에 /:path(<re>) 넘김 규칙이 있다');
  const re = m[1].replace(/\\\\/g, '\\');
  return new RegExp(`^/(${re})$`);
}

test('옛 주소의 페이지는 새 주소로 넘기고, 앱 열기 파일·초대 링크·그 페이지의 파일은 옛 주소에 둔다', () => {
  const re = redirectMatcher();
  for (const p of ['/', '/delete-account', '/licenses', '/sitemap.xml', '/robots.txt', '/llms.txt', '/opengraph-image.png', '/api/download', '/g'])
    assert.ok(re.test(p), `${p} 는 넘긴다`);
  for (const p of [
    '/.well-known/apple-app-site-association',
    '/.well-known/assetlinks.json',
    '/g/ABCD12',
    '/_next/static/chunks/main.js',
    '/assets/brand/app-store-badge.svg',
    '/fonts/pretendard.woff2',
  ])
    assert.ok(!re.test(p), `${p} 는 옛 주소에 그대로`);
});

test('넘김은 옛 주소로 온 요청에만, 새 주소로 영구(308)', () => {
  assert.match(CONFIG, /const OLD_HOST = "aing-check\.vercel\.app";/);
  assert.match(CONFIG, /const NEW_HOST = "aing-check\.com";/);
  assert.match(CONFIG, /has: \[\{ type: "host", value: OLD_HOST \}\]/);
  assert.match(CONFIG, /destination: `https:\/\/\$\{NEW_HOST\}\/:path`/);
  assert.match(CONFIG, /permanent: true/);
});

test('초대 링크 페이지가 앱에 넘기는 주소는 아이폰 앱이 받아 주는 주소다', () => {
  assert.equal(APP_LINK_HOST, 'aing-check.vercel.app');
  const ent = read('../../ios/App/AingCheck.entitlements');
  assert.ok(ent.includes(`applinks:${APP_LINK_HOST}`), '아이폰 연결 도메인에 APP_LINK_HOST 가 있다');
  const page = read('../app/g/[code]/page.tsx');
  assert.ok(!/\bSITE_URL\b/.test(page), '/g 페이지는 SITE_URL(새 주소)로 앱 주소를 만들지 않는다');
  assert.match(page, /const siteHost = APP_LINK_HOST;/);
  assert.match(page, /const pageUrl = `https:\/\/\$\{APP_LINK_HOST\}\/g\//);
});
