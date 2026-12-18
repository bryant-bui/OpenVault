import { describe, expect, it } from "vitest";
import { exports } from "cloudflare:workers";
import {
  normalizePhishingDomain,
  parsePhishingDomains,
} from "../src/services/phishing.js";

describe("phishing domain list parsing", () => {
  it("normalizes plain domains, URLs, www and trailing dots", () => {
    expect(normalizePhishingDomain("Evil-Login.example.com")).toBe(
      "evil-login.example.com",
    );
    expect(normalizePhishingDomain("https://www.evil.example.com/login?x=1")).toBe(
      "evil.example.com",
    );
    expect(normalizePhishingDomain("evil.example.com.")).toBe(
      "evil.example.com",
    );
    expect(normalizePhishingDomain("  sub.evil.example.co.uk  ")).toBe(
      "sub.evil.example.co.uk",
    );
  });

  it("rejects comments, blanks, IPs-as-hosts and junk", () => {
    expect(normalizePhishingDomain("")).toBeNull();
    expect(normalizePhishingDomain("# comment")).toBeNull();
    expect(normalizePhishingDomain("not a domain")).toBeNull();
    expect(normalizePhishingDomain("localhost")).toBeNull();
    expect(normalizePhishingDomain("-bad-.example.com")).toBeNull();
  });

  it("dedupes and sorts the parsed list", () => {
    const parsed = parsePhishingDomains(
      [
        "b.example.com",
        "a.example.com",
        "www.b.example.com",
        "https://a.example.com/phish",
        "junk line",
        "",
      ].join("\n"),
    );
    expect(parsed).toEqual(["a.example.com", "b.example.com"]);
  });
});

describe("phishing-domains endpoint auth", () => {
  it("requires authentication (401 without a token)", async () => {
    if (!exports.default) {
      throw new Error("Default worker export unavailable");
    }
    const res = await exports.default.fetch(
      "https://vault.openvault.test/api/watchtower/phishing-domains",
    );
    expect(res.status).toBe(401);
  });
});
