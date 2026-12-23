import "./globals.css";

export const metadata = {
  title: "Bantay Pamilya · Sama-samang pag-aalaga",
  description: "Prototype for E-Konsulta Christmas Hackathon '26. Synthetic data only.",
  applicationName: "Bantay Pamilya",
  appleWebApp: { capable: true, title: "Bantay Pamilya", statusBarStyle: "default" },
  formatDetection: { telephone: false },
};

export const viewport = {
  themeColor: "#e9eef6",
  width: "device-width",
  initialScale: 1,
  viewportFit: "cover", // full screen when installed; globals.css keeps content clear of the notch
};

export default function RootLayout({ children }) {
  return (
    <html lang="fil">
      <body>{children}</body>
    </html>
  );
}
