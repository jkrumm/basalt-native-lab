// The jest run of headless.sh: the app's own routes under jest-expo, the harness file beside this one. Run from ../lab.
const path = require('node:path');

const lab = path.resolve(__dirname, '../lab');

// Spread, not `preset`: jest resolves a preset from the root directory, and the package is the app's.
const preset = require(path.join(lab, 'node_modules/jest-expo/ios/jest-preset'));

module.exports = {
  ...preset,
  rootDir: path.resolve(__dirname, '..'),
  testMatch: ['<rootDir>/testability/headless.test.js'],
  // The harness file sits outside the app's directory: its imports and its Babel setup are the app's.
  // Uniwind compiles the stylesheet in Metro; jest has no use for it.
  moduleNameMapper: { ...preset.moduleNameMapper, '\\.css$': path.join(__dirname, 'empty.js') },
  // Reanimated's own resolver: its JavaScript build under jest, not the native one the iOS platform would pick.
  resolver: path.join(lab, 'node_modules/react-native-reanimated/jest/resolver.js'),
  // The packages that ship untranspiled ESM.
  transformIgnorePatterns: [
    '/node_modules/(?!((jest-)?react-native|@react-native|expo|@expo|@ubjs|@shopify|standard-navigation|victory-native|uniwind|fuzzysort)[^/]*/)',
  ],
  moduleDirectories: ['node_modules', path.join(lab, 'node_modules')],
  transform: { ...preset.transform, '\\.[jt]sx?$': ['babel-jest', { cwd: lab, presets: [require.resolve('babel-preset-expo', { paths: [lab] })] }] },
};
