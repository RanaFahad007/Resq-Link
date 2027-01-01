import type { Metadata } from "next";
import { Toast } from "@/components/shell";
import { SessionProvider } from "@/lib/session";
import "./globals.css";

export const metadata: Metadata = {
  title: "ResQLink",
  description: "ResQLink portals for administrators, blood banks and hospitals.",
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return <html lang="en"><body><SessionProvider>{children}<Toast /></SessionProvider></body></html>;
}
