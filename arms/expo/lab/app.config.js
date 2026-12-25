// app.json plus the stamps delivery puts on a build (arms/README.md): the version and the commit, both at prebuild.
module.exports = ({ config }) => ({
  ...config,
  version: process.env.LAB_VERSION ?? config.version,
  ios: {
    ...config.ios,
    // The floor twin opens no data, so it asks for no App Group, which its App ID does not have.
    ...(process.env.LAB_HELLO === '1' && {
      bundleIdentifier: `${config.ios.bundleIdentifier}.hello`,
      entitlements: Object.fromEntries(
        Object.entries(config.ios.entitlements ?? {}).filter(([key]) => key !== 'com.apple.security.application-groups'),
      ),
    }),
    infoPlist: { ...config.ios?.infoPlist, LabSha: process.env.LAB_SHA ?? 'dev' },
  },
});
