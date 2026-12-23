import "./globals.css";

export const metadata = {
  title: "Bantay Pamilya · Sama-samang pag-aalaga",
  description: "Prototype for E-Konsulta Christmas Hackathon '26. Synthetic data only.",
};

export default function RootLayout({ children }) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
