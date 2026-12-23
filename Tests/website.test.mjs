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

test('官网说明翻月等高、待办与提醒，并提供对应的实机截图', () => {
  assert.doesNotMatch(html, /固定\s*[六6]\s*行/);
  assert.match(html, /四至六行/);
  assert.match(html, /备忘当天提醒[^<]*跳过已完成的待办/);
  assert.match(html, /顺延/);
  assert.match(html, /<kbd>⇧<\/kbd><kbd>⌘<\/kbd><kbd>L<\/kbd>/);
  const gallery = html.slice(html.indexOf('<div class="gallery">'), html.indexOf('<section id="install"'));
  assert.ok(gallery.includes('img/note.webp') && gallery.includes('待办'));
  const shots = [...gallery.matchAll(/<a class="zoom" href="([^"]+)"><img [^>]*src="([^"]+)"/g)];
  assert.equal(shots.length, (gallery.match(/<figure>/g) ?? []).length);
  for (const [, link, image] of shots) assert.equal(link, image);
});

test('官网提供 Homebrew Tap 一键安装命令与首次打开两步图文指引', () => {
  assert.match(html, /brew install --cask panmax\/tap\/suishi/);
  assert.match(html, /data-copy="brew install --cask panmax\/tap\/suishi"/);
  const gk = html.slice(html.indexOf('id="first-open"'), html.indexOf('</section>', html.indexOf('id="first-open"')));
  assert.ok(gk.includes('未打开“岁时”') && gk.includes('完成'));
  assert.ok(gk.includes('隐私与安全性') && gk.includes('仍要打开'));
});

test('所有预览都有图片，包括各主题的深浅色和无脚本时的原图链接', () => {
  const paths = new Set([...html.matchAll(/(?:src|href)="(img\/[^"]+)"/g)].map(m => m[1]));
  const themes = [...html.matchAll(/\{id:'([a-z]+)',name:/g)];
  assert.equal(themes.length, 6);
  for (const [, id] of themes) {
    paths.add(`img/theme-${id}.webp`);
    paths.add(`img/theme-${id}-dark.webp`);
  }
  for (const path of paths) {
    const data = readFileSync(new URL('../website/' + path, import.meta.url));
    assert.ok(data.length > 0, path);
    if (path.endsWith('.webp')) assert.equal(data.toString('ascii', 8, 12), 'WEBP', path);
  }
});
