// The API answers on the same address as these pages, whatever that address is.
const BASE = (process.env.NEXT_PUBLIC_API_URL || "/api").replace(/\/$/, "");
export const SOCKET_URL = BASE.replace(/\/api$/, "") || undefined;
const KEY = "resqlink.token";

// Kept for this browser tab only, so closing the tab on a shared PC signs out.
export const token = {
  get: () => (typeof window === "undefined" ? null : sessionStorage.getItem(KEY)),
  set: (value: string) => sessionStorage.setItem(KEY, value),
  clear: () => sessionStorage.removeItem(KEY),
};

export class ApiError extends Error {
  constructor(readonly status: number, readonly code: string, message: string) {
    super(message);
  }
}

async function send(path: string, init: RequestInit = {}) {
  const headers = new Headers(init.headers);
  const current = token.get();
  if (current) headers.set("Authorization", `Bearer ${current}`);
  let response: Response;
  try {
    response = await fetch(BASE + path, { ...init, headers, cache: "no-store" });
  } catch {
    throw new ApiError(0, "offline", "Cannot reach the ResQLink server. Check that it is running, then try again.");
  }
  if (response.ok) return response;
  const body = await response.json().catch(() => null);
  const details = body?.error?.details as { message?: string }[] | undefined;
  const message = (Array.isArray(details) && details[0]?.message) || body?.error?.message || `The server answered ${response.status}.`;
  if (response.status === 401 && current) window.dispatchEvent(new Event("resqlink:signed-out"));
  throw new ApiError(response.status, body?.error?.code ?? "error", message);
}

export async function get<T>(path: string): Promise<T> {
  return (await send(path)).json();
}
export async function call<T = unknown>(path: string, body: unknown = {}, method = "POST"): Promise<T> {
  const response = await send(path, { method, headers: { "Content-Type": "application/json" }, body: JSON.stringify(body) });
  return response.status === 204 ? (undefined as T) : response.json();
}
/** Protected files need the session header, so they are fetched and shown from memory. */
export async function file(id: string) {
  const blob = await (await send(`/uploads/${encodeURIComponent(id)}`)).blob();
  return { url: URL.createObjectURL(blob), type: blob.type };
}
