// Lets phones install the web app ("Add to Home Screen"). Health data is never cached: see public/sw.js.
export default function manifest() {
  return {
    name: "Bantay Pamilya",
    short_name: "Bantay Pamilya",
    description: "Sama-samang pag-aalaga ng pamilya: gamot, kumustahan at alerto. Prototype, synthetic data lamang.",
    lang: "fil",
    start_url: "/",
    scope: "/",
    display: "standalone",
    orientation: "portrait",
    background_color: "#e9eef6",
    theme_color: "#e9eef6",
    categories: ["health", "medical", "lifestyle"],
    icons: [
      { src: "/icons/icon-192.png", sizes: "192x192", type: "image/png" },
      { src: "/icons/icon-512.png", sizes: "512x512", type: "image/png" },
      { src: "/icons/maskable-512.png", sizes: "512x512", type: "image/png", purpose: "maskable" },
    ],
    shortcuts: [
      { name: "Mga gawain ko", url: "/", icons: [{ src: "/icons/icon-192.png", sizes: "192x192" }] },
      { name: "I-scan ang reseta", url: "/#scan", icons: [{ src: "/icons/icon-192.png", sizes: "192x192" }] },
    ],
  };
}
