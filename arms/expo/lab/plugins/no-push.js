// expo-notifications asks for the push entitlement at prebuild; the arm schedules local notifications alone, and its App
// ID has no Push capability.
const { withEntitlementsPlist } = require('expo/config-plugins');

module.exports = (config) =>
  withEntitlementsPlist(config, (mod) => {
    delete mod.modResults['aps-environment'];
    return mod;
  });
