// app.json plus the stamps delivery puts on a build (arms/README.md): the version and the commit, both at prebuild.
module.exports = ({ config }) => ({
  ...config,
  version: process.env.LAB_VERSION ?? config.version,
  ios: {
    ...config.ios,
    ...(process.env.LAB_HELLO === '1' && { bundleIdentifier: `${config.ios.bundleIdentifier}.hello` }),
    infoPlist: { ...config.ios?.infoPlist, LabSha: process.env.LAB_SHA ?? 'dev' },
  },
});
