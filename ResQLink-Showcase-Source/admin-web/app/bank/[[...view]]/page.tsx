"use client";
import { Shell } from "@/components/shell";
import { sections } from "@/views/bank";

export default function Page() {
  return <Shell role="bank" sections={sections} />;
}
