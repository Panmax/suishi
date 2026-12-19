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
