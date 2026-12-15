import { Hono } from "hono";
import type { AppEnv } from "../env.js";

export const wellKnownRoutes = new Hono<{ Bindings: AppEnv }>();

wellKnownRoutes.get("/.well-known/assetlinks.json", (c) => {
  const packageName = (c.env.ANDROID_APP_PACKAGE || "io.openvault.app").trim();
  const fingerprints = (c.env.ANDROID_APP_SHA256 || "")
    .split(",")
    .map((s) => s.trim())
    .filter((s) => s.length > 0);

  const payload =
    fingerprints.length > 0
      ? [
          {
            relation: [
              "delegate_permission/common.handle_all_urls",
              "delegate_permission/common.get_login_creds",
            ],
            target: {
              namespace: "android_app",
              package_name: packageName,
              sha256_cert_fingerprints: fingerprints,
            },
          },
        ]
      : [];

  c.header("Cache-Control", "public, max-age=3600");
  return c.json(payload, 200);
});

wellKnownRoutes.get("/.well-known/apple-app-site-association", (c) => {
  const teamId = (c.env.APPLE_TEAM_ID || "").trim();
  const bundleId = (c.env.APPLE_BUNDLE_ID || "io.openvault.app").trim();
  const appId = teamId ? `${teamId}.${bundleId}` : "";
  const apps = appId ? [appId] : [];

  c.header("Cache-Control", "public, max-age=3600");
  return c.json(
    {
      webcredentials: { apps },
      applinks: {
        apps: [],
        details: appId
          ? [
              {
                appID: appId,
                paths: ["*"],
              },
            ]
          : [],
      },
    },
    200,
  );
});
