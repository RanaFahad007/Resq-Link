"use client";
import { Shell } from "@/components/shell";
import { sections } from "@/views/admin";

export default function Page() {
  return <Shell role="admin" sections={sections} />;
}
