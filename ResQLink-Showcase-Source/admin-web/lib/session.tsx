"use client";
import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from "react";
import { io, type Socket } from "socket.io-client";
import { ApiError, SOCKET_URL, call, get, token } from "./api";
import type { Bank, User } from "./types";

type Listener = (event: string, payload: { entity?: string; id?: string; tripId?: string }) => void;
type Session = {
  user: User | null; bank: Bank | null; ready: boolean; error: string; live: boolean;
  start(token: string): Promise<User>; refresh(): Promise<User | null>; signOut(): Promise<void>;
  listen(fn: Listener): () => void;
  toast(message: string, bad?: boolean): void; notice: { message: string; bad: boolean } | null;
};
const Context = createContext<Session | null>(null);
export const useSession = () => useContext(Context)!;

export function SessionProvider({ children }: { children: React.ReactNode }) {
  const [user, setUser] = useState<User | null>(null);
  const [bank, setBank] = useState<Bank | null>(null);
  const [ready, setReady] = useState(false);
  const [error, setError] = useState("");
  const [live, setLive] = useState(false);
  const [notice, setNotice] = useState<Session["notice"]>(null);
  const listeners = useRef(new Set<Listener>());
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined);

  const toast = useCallback((message: string, bad = false) => {
    clearTimeout(timer.current);
    setNotice({ message, bad });
    timer.current = setTimeout(() => setNotice(null), bad ? 7000 : 4000);
  }, []);
  const clear = useCallback(() => { token.clear(); setUser(null); setBank(null); }, []);
  const refresh = useCallback(async () => {
    if (!token.get()) { setReady(true); return null; }
    try {
      const me = await get<{ user: User; bank: Bank | null }>("/me");
      setUser(me.user); setBank(me.bank); setError("");
      return me.user;
    } catch (e) {
      if (e instanceof ApiError && (e.status === 401 || e.code === "suspended")) clear();
      setError((e as Error).message);
      return null;
    } finally { setReady(true); }
  }, [clear]);

  useEffect(() => { void refresh(); }, [refresh]);
  useEffect(() => {
    const out = () => { clear(); toast("Your session has ended. Sign in again.", true); };
    window.addEventListener("resqlink:signed-out", out);
    return () => window.removeEventListener("resqlink:signed-out", out);
  }, [clear, toast]);

  // A new blood bank joins its own room only on the next connection, hence bankId below.
  const userId = user?.id, bankId = user?.bankId;
  useEffect(() => {
    if (!userId) return;
    const socket: Socket = io(SOCKET_URL ?? window.location.origin, { auth: { token: token.get() } });
    socket.on("connect", () => { setLive(true); listeners.current.forEach((fn) => fn("reconnect", {})); });
    socket.on("disconnect", (reason) => { setLive(false); if (reason === "io server disconnect") void refresh(); });
    socket.onAny((event, payload) => listeners.current.forEach((fn) => fn(event, payload ?? {})));
    return () => { socket.disconnect(); setLive(false); };
  }, [userId, bankId, refresh]);

  // Must stay the same function: a new one makes every page re-subscribe and lose a waiting reload.
  const listen = useCallback((fn: Listener) => { listeners.current.add(fn); return () => { listeners.current.delete(fn); }; }, []);

  const value = useMemo<Session>(() => ({
    user, bank, ready, error, live, notice, toast, refresh,
    async start(value) { token.set(value); const me = await refresh(); if (!me) throw new Error("Sign-in could not be completed."); return me; },
    async signOut() { await call("/auth/logout").catch(() => {}); clear(); },
    listen,
  }), [user, bank, ready, error, live, notice, toast, refresh, clear, listen]);
  return <Context.Provider value={value}>{children}</Context.Provider>;
}

/** Loads a path, and loads it again when one of `entities` changes on the server. */
export function useLive<T>(path: string | null, entities: string[] = []) {
  const { listen } = useSession();
  const [state, setState] = useState<{ path: string | null; data: T | null; error: string }>({ path: null, data: null, error: "" });
  const latest = useRef(0);
  const reload = useCallback(async () => {
    if (!path) return;
    const turn = ++latest.current;
    try {
      const data = await get<T>(path);
      if (turn === latest.current) setState({ path, data, error: "" });
    } catch (e) {
      if (turn === latest.current) setState((s) => ({ path, data: s.path === path ? s.data : null, error: (e as Error).message }));
    }
  }, [path]);
  useEffect(() => { void reload(); return () => { latest.current++; }; }, [reload]);
  const watched = entities.join();
  useEffect(() => {
    let timer: ReturnType<typeof setTimeout>;
    const stop = listen((event, payload) => {
      if (event !== "reconnect" && !(event === "changed" && watched.split(",").includes(payload.entity ?? ""))) return;
      clearTimeout(timer);
      timer = setTimeout(() => void reload(), 250);
    });
    return () => { clearTimeout(timer); stop(); };
  }, [listen, reload, watched]);
  const current = state.path === path;
  return { data: current ? state.data : null, error: current ? state.error : "", reload };
}

/** Runs a change, reports the outcome, and returns whether it worked. */
export function useAction() {
  const { toast } = useSession();
  const [busy, setBusy] = useState(false);
  const run = useCallback(async (work: () => Promise<unknown>, done?: string) => {
    setBusy(true);
    try { await work(); if (done) toast(done); return true; }
    catch (e) { toast((e as Error).message, true); return false; }
    finally { setBusy(false); }
  }, [toast]);
  return { busy, run };
}
