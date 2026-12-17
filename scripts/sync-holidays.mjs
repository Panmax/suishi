#!/usr/bin/env node
// Sync China's official public-holiday arrangements into data/holidays.json.
// Source: NateScarlet/holiday-cn (MIT), which is generated from 国务院办公厅 notices on www.gov.cn.
// Usage: node scripts/sync-holidays.mjs [--from 2024]
import { writeFileSync, readFileSync, existsSync } from 'node:fs';

const OUT = new URL('../data/holidays.json', import.meta.url);
const from = Number(process.argv[process.argv.indexOf('--from') + 1]) || 2024;
const thisYear = new Date().getUTCFullYear();
const MIRRORS = [
  y => `https://raw.githubusercontent.com/NateScarlet/holiday-cn/master/${y}.json`,
  y => `https://cdn.jsdelivr.net/gh/NateScarlet/holiday-cn@master/${y}.json`,
];

// null = every mirror says 404 (not published yet); throws if a mirror failed in any other way.
async function fetchYear(y) {
  let notFound = 0;
  for (const url of MIRRORS) {
    try {
      const r = await fetch(url(y), { signal: AbortSignal.timeout(20000) });
      if (r.status === 404) { notFound++; continue; }
      if (!r.ok) throw new Error(`HTTP ${r.status}`);
      return await r.json();
    } catch (e) { console.warn(`  ${url(y)}: ${e.message}`); }
  }
  if (notFound === MIRRORS.length) return null;
  throw new Error(`all mirrors failed for ${y}`);
}

const years = {};
for (let y = from; y <= thisYear + 2; y++) {
  const j = await fetchYear(y);
  if (!j || !Array.isArray(j.days) || !j.days.length) { console.log(`${y}: not published`); continue; }
  years[y] = { papers: j.papers || [], days: [] };
  for (const d of j.days) years[y].days.push({ date: d.date, name: d.name, off: !!d.isOffDay });
}

// Re-home entries by calendar year (e.g. a 2019 file may contain 2018-12-29); keep only years we fully have.
const byYear = {};
for (const [y, v] of Object.entries(years)) for (const d of v.days) {
  const dy = d.date.slice(0, 4);
  if (!years[dy]) continue;
  (byYear[dy] ||= { papers: years[dy].papers, days: [] }).days.push(d);
}
for (const v of Object.values(byYear)) v.days.sort((a, b) => a.date.localeCompare(b.date));

// Sanity checks — refuse to publish suspicious data.
for (const [y, v] of Object.entries(byYear)) {
  const off = v.days.filter(d => d.off).length;
  if (off < 15 || off > 45) throw new Error(`${y}: suspicious off-day count ${off}`);
  for (const d of v.days) if (!/^\d{4}-\d{2}-\d{2}$/.test(d.date) || isNaN(Date.parse(d.date))) throw new Error(`bad date ${d.date}`);
  if (!v.days.some(d => d.off && d.date.slice(5) === '10-01')) throw new Error(`${y}: no 国庆 on 10-01`);
}

const prev = existsSync(OUT) ? JSON.parse(readFileSync(OUT, 'utf8')) : {};

// Never publish less than we already have (e.g. the upstream repo moved its files and everything 404s).
const got = Object.keys(byYear).map(Number);
if (!got.length) throw new Error('no holiday data fetched at all — refusing to publish an empty file');
const lost = Object.keys(prev.years || {}).filter(y => +y >= from && !byYear[y]);
if (lost.length) throw new Error(`years missing compared with the current file: ${lost.join(', ')}`);
if (prev.coverage && Math.max(...got) < prev.coverage) throw new Error(`coverage would drop from ${prev.coverage} to ${Math.max(...got)}`);
const sameYears = JSON.stringify(prev.years) === JSON.stringify(byYear);
const out = {
  version: 1,
  updated: sameYears && prev.updated ? prev.updated : new Date().toISOString().slice(0, 10),
  source: '国务院办公厅节假日安排通知（经 github.com/NateScarlet/holiday-cn 整理）',
  coverage: Math.max(...Object.keys(byYear).map(Number)),
  years: byYear,
};
writeFileSync(OUT, JSON.stringify(out, null, 1) + '\n');
console.log(`years: ${Object.keys(byYear).join(', ')} → coverage ${out.coverage}${sameYears ? ' (unchanged)' : ' (updated)'}`);
