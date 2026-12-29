import { expect, test } from 'bun:test'
import { parseLaunch } from '../src/launch'

test('both flag forms, and the system arguments ignored', () => {
  expect(parseLaunch(['-AppleLanguages', '(en)', '--lab-reset', '--lab-goto=board', '--lab-control', 'stall'])).toEqual({
    reset: true,
    goto: 'board',
    control: 'stall',
  })
})

test('an unknown screen, a missing value and a repeated flag fail', () => {
  expect(() => parseLaunch(['--lab-goto', 'files'])).toThrow('unknown value')
  expect(() => parseLaunch(['--lab-control'])).toThrow('needs a value')
  expect(() => parseLaunch(['--lab-goto', 'board', '--lab-goto', 'theme'])).toThrow('twice')
})
