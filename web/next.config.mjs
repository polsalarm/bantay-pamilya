/** @type {import('next').NextConfig} */
export default {
  async headers() {
    return [
      {
        // The service worker must never be cached, or a fix would take a day to reach phones.
        source: "/sw.js",
        headers: [
          { key: "Content-Type", value: "application/javascript; charset=utf-8" },
          { key: "Cache-Control", value: "no-cache, no-store, must-revalidate" },
          { key: "Service-Worker-Allowed", value: "/" },
        ],
      },
    ];
  },
};
