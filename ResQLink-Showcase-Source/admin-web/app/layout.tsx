import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "ResQLink Admin | Command Center",
  description: "ResQLink emergency response and blood services administration.",
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return <html lang="en"><body>{children}</body></html>;
}
