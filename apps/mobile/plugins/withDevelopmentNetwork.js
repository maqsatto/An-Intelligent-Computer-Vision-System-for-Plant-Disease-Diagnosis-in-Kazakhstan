const { withAndroidManifest } = require("expo/config-plugins");

module.exports = function withDevelopmentNetwork(config, options = {}) {
  const enabled =
    options.enabled ??
    (process.env.EXPO_PUBLIC_ALLOW_CLEARTEXT === "1" ||
      process.env.EXPO_PUBLIC_AUTH_MODE === "development");
  return withAndroidManifest(config, (config) => {
    const application = config.modResults.manifest.application?.[0];
    if (application)
      application.$["android:usesCleartextTraffic"] = enabled
        ? "true"
        : "false";
    return config;
  });
};
