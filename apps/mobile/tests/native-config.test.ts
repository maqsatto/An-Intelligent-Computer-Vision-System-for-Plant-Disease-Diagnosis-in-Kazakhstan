import { test } from "node:test";
import assert from "node:assert/strict";
const plugin = require("../plugins/withDevelopmentNetwork");
test("native HTTP access follows the explicit environment opt-in", async () => {
  const previous = process.env.EXPO_PUBLIC_ALLOW_CLEARTEXT;
  const apply = async () => {
    const config = plugin({ name: "test", slug: "test" });
    const output = await config.mods.android.manifest({
      ...config,
      modResults: { manifest: { application: [{ $: {} }] } },
      modRequest: {
        projectRoot: process.cwd(),
        platformProjectRoot: process.cwd(),
        platform: "android",
        modName: "manifest",
        introspect: true,
      },
    });
    return output.modResults.manifest.application[0].$[
      "android:usesCleartextTraffic"
    ];
  };
  try {
    process.env.EXPO_PUBLIC_ALLOW_CLEARTEXT = "1";
    assert.equal(await apply(), "true");
    process.env.EXPO_PUBLIC_ALLOW_CLEARTEXT = "0";
    assert.equal(await apply(), "false");
  } finally {
    if (previous === undefined) delete process.env.EXPO_PUBLIC_ALLOW_CLEARTEXT;
    else process.env.EXPO_PUBLIC_ALLOW_CLEARTEXT = previous;
  }
});

test("native HTTP access is disabled by default and enabled only for explicit development", async () => {
  for (const enabled of [undefined, false, true]) {
    const config = plugin({ name: "test", slug: "test" }, { enabled });
    const output = await config.mods.android.manifest({
      ...config,
      modResults: { manifest: { application: [{ $: {} }] } },
      modRequest: {
        projectRoot: process.cwd(),
        platformProjectRoot: process.cwd(),
        platform: "android",
        modName: "manifest",
        introspect: true,
      },
    });
    assert.equal(
      output.modResults.manifest.application[0].$[
        "android:usesCleartextTraffic"
      ],
      enabled === true ? "true" : "false",
    );
  }
});
