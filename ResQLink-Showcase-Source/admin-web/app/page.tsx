"use client";
import { useRouter } from "next/navigation";
import { useEffect } from "react";
import { homeOf } from "@/components/shell";
import { useSession } from "@/lib/session";

export default function Home() {
  const { user, ready } = useSession();
  const router = useRouter();
  useEffect(() => { if (ready) router.replace(user?.verified ? homeOf(user.role) : "/login"); }, [ready, user, router]);
  return <main className="center empty" role="status"><span className="spinner" /> Loading…</main>;
}
