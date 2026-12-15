// Synchronous external script (MV3 CSP-compliant, zero inline JS) preventing color-scheme/accent FOUC
try {
  const stored = localStorage.getItem("openvault-color-scheme");
  const meta = document.querySelector('meta[name="color-scheme"]');
  if (meta) {
    meta.setAttribute("content", stored === "dark" ? "dark" : "light");
  }
  const accent = localStorage.getItem("openvault-accent-preset");
  if (accent) {
    document.documentElement.dataset.accent = accent;
  }
} catch {
  // Ignore storage restrictions and keep Wave 1 Light default
}
