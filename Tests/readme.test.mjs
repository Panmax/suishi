import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const readme = readFileSync(new URL('../README.md', import.meta.url), 'utf8');

test('README 的本地配图能打开，并提供图片说明', () => {
  const images = new Set();
  for (const [tag, src] of readme.matchAll(/<img\b[^>]*\bsrc="((?:docs|Resources)\/[^"]+)"[^>]*>/g)) {
    assert.match(tag, /\balt="[^"]+"/, src);
    const png = readFileSync(new URL('../' + src, import.meta.url));
    assert.equal(png.subarray(0, 8).toString('hex'), '89504e470d0a1a0a', src);
    images.add(src);
  }
  for (const file of ['hero.png', 'themes.png', 'screenshots/note.png', 'screenshots/anniversary.png']) {
    assert.ok(images.has('docs/' + file), 'README 缺少 ' + file);
  }
});

test('README 截图点开后对应同一张原图', () => {
  const links = [...readme.matchAll(/\[<img src="(docs\/screenshots\/[^"]+)"[^>]*>\]\(([^)]+)\)/g)];
  assert.ok(links.length > 0);
  for (const [, preview, full] of links) assert.equal(full, preview);
});
