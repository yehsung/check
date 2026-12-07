#!/usr/bin/env node
// 처리방침·약관 시행일을 켜는 날로 미룬다(구조 개편 W5). 순수 부분과 시험은 lib/legal-date.ts · lib/legal-date.test.ts.
//
//   node --experimental-strip-types scripts/legal-effective-date.mjs 2026-12-03 --dry-run   # 바뀔 줄만 보여 줌
//   node --experimental-strip-types scripts/legal-effective-date.mjs 2026-12-03             # 파일을 고침(커밋·푸시는 사람이)
//
// 게시는 main 푸시(GitHub Pages) — 결재 뒤에. 고친 뒤 실제 페이지에서 '시행일' 줄을 확인한다.
import { readFileSync, writeFileSync } from 'node:fs';
import { parseIsoDate, previousVersionFile, shiftEffectiveDate } from '../lib/legal-date.ts';

const args = process.argv.slice(2);
const dry = args.includes('--dry-run');
const next = parseIsoDate(args.find((a) => !a.startsWith('--')) ?? '');
if (!next) {
  console.error('쓰는 법: legal-effective-date.mjs YYYY-MM-DD [--dry-run]');
  process.exit(2);
}
const DOCS = new URL('../../docs/', import.meta.url);
const read = (f) => readFileSync(new URL(f, DOCS), 'utf8');
const PATHS = { privacy: 'privacy.md', terms: 'terms.md', privacyOld: previousVersionFile(read('privacy.md')), termsOld: previousVersionFile(read('terms.md')) };
if (!PATHS.privacyOld || !PATHS.termsOld) {
  console.error('시행일 줄에서 보관한 앞 판 파일을 찾지 못했어요');
  process.exit(1);
}
const files = Object.fromEntries(Object.entries(PATHS).map(([k, f]) => [k, read(f)]));
const r = shiftEffectiveDate(files, next);
if (!r.ok) {
  console.error(`고치지 않았어요: ${r.reason}`);
  process.exit(1);
}
for (const [k, f] of Object.entries(PATHS)) {
  const before = files[k].split('\n');
  const after = r.files[k].split('\n');
  after.forEach((line, i) => {
    if (line !== before[i]) console.log(`docs/${f}:${i + 1}\n  - ${before[i]}\n  + ${line}`);
  });
  if (!dry) writeFileSync(new URL(f, DOCS), r.files[k]);
}
console.log(dry ? '(--dry-run: 파일은 그대로)' : '고쳤어요 — git diff 로 확인한 뒤 결재받아 main 에 올리세요.');
