"use client";
import { Shell } from "@/components/shell";
import { sections } from "@/views/hospital";

export default function Page() {
  return <Shell role="hospital" sections={sections} />;
}
