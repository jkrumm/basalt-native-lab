import { expect, test } from 'bun:test';

import { parseLaunch } from '../src/launch';

test('the port flags, in both forms, among the system ones', () => {
  expect(parseLaunch(['--lab-reset', '-AppleLanguages', '(en)', '--lab-goto', 'board', '--lab-control=input-delay'])).toEqual({
    reset: true,
    goto: 'board',
    control: 'input-delay',
  });
  expect(parseLaunch([])).toEqual({ reset: false });
});

test('a wrong flag value is refused', () => {
  expect(() => parseLaunch(['--lab-goto', 'nowhere'])).toThrow('unknown value nowhere');
  expect(() => parseLaunch(['--lab-control'])).toThrow('needs a value');
  expect(() => parseLaunch(['--lab-goto=board', '--lab-goto=photos'])).toThrow('given twice');
});
