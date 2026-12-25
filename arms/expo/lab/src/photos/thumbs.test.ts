import { describe, expect, test } from 'bun:test';

import { createThumbs, edge } from './thumbs';

function slow() {
  const asked: string[] = [];
  const answers = new Map<string, (uri: string) => void>();
  const resolve = (id: string) =>
    new Promise<string>((done) => {
      asked.push(id);
      answers.set(id, done);
    });
  const answer = async (id: string) => {
    answers.get(id)!(`file:///${id}`);
    await Promise.resolve();
  };
  return { asked, resolve, answer };
}

describe('thumbnails off the JavaScript thread', () => {
  test('a late thumbnail does not land in a recycled cell', async () => {
    const core = slow();
    const thumbs = createThumbs(core.resolve);
    const shown: (string | undefined)[] = [];
    const recycle = thumbs.request('a', 291, (uri) => shown.push(uri));
    recycle();
    thumbs.request('b', 291, (uri) => shown.push(uri));
    await core.answer('b');
    await core.answer('a');
    expect(shown).toEqual(['file:///b']);
    // The late answer is kept for the next cell that shows that photo.
    expect(thumbs.peek('a', 291)).toBe('file:///a');
  });

  test('a visible cell goes before the overscan, and a cancelled one is never asked', async () => {
    const core = slow();
    const thumbs = createThumbs(core.resolve, 1);
    thumbs.request('first', 291, () => {});
    thumbs.request('overscan', 291, () => {}, () => false);
    const cancel = thumbs.request('gone', 291, () => {});
    thumbs.request('visible', 291, () => {});
    cancel();
    await core.answer('first');
    await core.answer('visible');
    expect(core.asked).toEqual(['first', 'visible', 'overscan']);
  });

  test('the edge is rounded up', () => {
    expect(edge(96.67, 3)).toBe(291);
    expect(edge(56, 3)).toBe(168);
  });
});
