import { expect, test } from 'bun:test';

import { SPRING } from './spring';

test('SPEC SH6: response 0.35 s and damping fraction 0.85 as a spring', () => {
  expect(Math.abs(SPRING.stiffness - 322.3)).toBeLessThan(0.1);
  expect(Math.abs(SPRING.damping - 30.5)).toBeLessThan(0.1);
  expect(SPRING.mass).toBe(1);
});
