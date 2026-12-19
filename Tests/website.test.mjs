import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const html = readFileSync(new URL('../website/index.html', import.meta.url), 'utf8');

test('官网导航的落点首先显示对应栏目，不跳到前一块内容', () => {
  const nav = html.match(/<nav\b[^>]*>([\s\S]*?)<\/nav>/)[1];
  const links = [...nav.matchAll(/href="#([^"]+)"[^>]*>([^<]+)<\/a>/g)];
  assert.ok(links.some(([, id]) => id === 'shots'));
  for (const [, id, title] of links) {
    const marker = `id="${id}"`;
    const pos = html.indexOf(marker);
    assert.ok(pos >= 0 && pos === html.lastIndexOf(marker), `#${id} 应有唯一落点`);
    const target = html.slice(html.lastIndexOf('<', pos));
    const label = target.match(/class="eyebrow"[^>]*>([^<]+)</);
    assert.equal(label?.[1], title, `#${id} 首个栏目应为「${title}」`);
  }
});

test('纪念日与备忘各占一张功能卡，保留旧链接，截图独立定位', () => {
  const grid = html.slice(html.indexOf('<div class="grid">'), html.indexOf('</section>', html.indexOf('<div class="grid">')));
  for (const id of ['anniversaries', 'reminders']) {
    assert.equal(html.split('id="' + id + '"').length, 2);
    assert.match(grid, new RegExp('<div class="f" id="' + id + '">'));
  }
  assert.ok(grid.includes('农历') && grid.includes('备忘当天提醒'));
  assert.doesNotMatch(html, /reminder-(options|note)|reminderOptions|reminderNote/);
  assert.match(html.slice(html.indexOf('id="shots"')), /img\/anniversary\.webp/);
});
