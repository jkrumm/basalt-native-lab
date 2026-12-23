const path = require('node:path');
const { getDefaultConfig } = require('expo/metro-config');
const { withUniwindConfig } = require('uniwind/metro');

const root = path.resolve(__dirname, '../../..');
const config = getDefaultConfig(__dirname);
// global.css imports the generated themes by path, outside this project.
config.watchFolders = [...(config.watchFolders ?? []), path.join(root, 'tokens/out')];

module.exports = withUniwindConfig(config, {
  cssEntryFile: './src/global.css',
  dtsFile: './src/uniwind-types.d.ts',
  extraThemes: ['light-contrast', 'dark-contrast'],
});
