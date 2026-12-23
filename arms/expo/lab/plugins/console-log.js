// Lab harness aid, not part of the app under test: a Release build has React Native's logging off, so
// `devicectl device process launch --console` sees nothing of the JS console. With a log function set, RCTLog forwards
// every console.* call to it (React/Base/RCTLog.mm, `RCT_DEBUG || logFunction != nil`). This sends them to stderr.
const { withAppDelegate } = require('expo/config-plugins');

const HOOK = '    RCTSetLogFunction { _, _, _, _, message in fputs((message ?? "") + "\\n", stderr) }\n';
const ANCHOR = '    let delegate = ReactNativeDelegate()\n';

module.exports = (config) =>
  withAppDelegate(config, (mod) => {
    if (mod.modResults.language !== 'swift') throw new Error('console-log: expected a Swift AppDelegate');
    if (!mod.modResults.contents.includes('RCTSetLogFunction')) {
      if (!mod.modResults.contents.includes(ANCHOR)) throw new Error('console-log: AppDelegate anchor not found');
      mod.modResults.contents = mod.modResults.contents.replace(ANCHOR, HOOK + ANCHOR);
    }
    return mod;
  });
