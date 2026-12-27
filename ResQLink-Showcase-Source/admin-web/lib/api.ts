export type Role =
  | "Patient"
  | "Ambulance Driver"
  | "Voluntary Donor"
  | "Blood Bank";
export type Member = {
  id: string;
  name: string;
  email: string;
  role: Role;
  location: string;
  status: "Active" | "Pending" | "Suspended";
  joined: string;
};
export type Emergency = {
  id: string;
  kind: "Ambulance" | "Blood";
  patient: string;
  location: string;
  detail: string;
  status: string;
  time: string;
};
export type Inventory = { group: string; units: number; centre: string };
export type Audit = {
  action: string;
  actor: string;
  target: string;
  time: string;
  tone: "red" | "blue" | "green";
};
export type DashboardData = {
  members: Member[];
  requests: Emergency[];
  inventory: Inventory[];
  audit: Audit[];
};

export const demo: DashboardData = {
  members: [
    {
      id: "USR-1048",
      name: "Ayesha Noor",
      email: "ayesha.noor@example.com",
      role: "Patient",
      location: "Gulberg, Lahore",
      status: "Active",
      joined: "Dec 18, 2026",
    },
    {
      id: "USR-1047",
      name: "Usman Ali",
      email: "usman.ali@example.com",
      role: "Ambulance Driver",
      location: "Model Town, Lahore",
      status: "Active",
      joined: "Dec 18, 2026",
    },
    {
      id: "USR-1046",
      name: "Sana Malik",
      email: "sana.malik@example.com",
      role: "Voluntary Donor",
      location: "Johar Town, Lahore",
      status: "Active",
      joined: "Dec 17, 2026",
    },
    {
      id: "USR-1045",
      name: "Lahore Blood Centre",
      email: "care@lahoreblood.pk",
      role: "Blood Bank",
      location: "Garden Town, Lahore",
      status: "Pending",
      joined: "Dec 17, 2026",
    },
    {
      id: "USR-1044",
      name: "Bilal Ahmed",
      email: "bilal.ahmed@example.com",
      role: "Patient",
      location: "DHA, Lahore",
      status: "Suspended",
      joined: "Dec 15, 2026",
    },
  ],
  requests: [
    {
      id: "RQ-2048",
      kind: "Ambulance",
      patient: "Ayesha Noor",
      location: "Gulberg III, Lahore",
      detail: "City Hospital",
      status: "Driver assigned",
      time: "2 min ago",
    },
    {
      id: "RQ-2047",
      kind: "Blood",
      patient: "Hamza Tariq",
      location: "Johar Town, Lahore",
      detail: "O+ · 2 units",
      status: "Awaiting donor",
      time: "8 min ago",
    },
    {
      id: "RQ-2046",
      kind: "Ambulance",
      patient: "Mariam Shah",
      location: "Model Town, Lahore",
      detail: "Services Hospital",
      status: "On the way",
      time: "14 min ago",
    },
    {
      id: "RQ-2045",
      kind: "Blood",
      patient: "Omar Farooq",
      location: "DHA Phase 5, Lahore",
      detail: "B− · 1 unit",
      status: "Fulfilled",
      time: "31 min ago",
    },
  ],
  inventory: [
    { group: "A+", units: 218, centre: "8 centres" },
    { group: "A−", units: 42, centre: "6 centres" },
    { group: "B+", units: 176, centre: "8 centres" },
    { group: "B−", units: 28, centre: "5 centres" },
    { group: "AB+", units: 64, centre: "7 centres" },
    { group: "AB−", units: 16, centre: "3 centres" },
    { group: "O+", units: 142, centre: "8 centres" },
    { group: "O−", units: 22, centre: "4 centres" },
  ],
  audit: [
    {
      action: "Ambulance dispatched",
      actor: "System",
      target: "RQ-2048 · Ayesha Noor",
      time: "2 min ago",
      tone: "red",
    },
    {
      action: "Blood request created",
      actor: "Hamza Tariq",
      target: "RQ-2047 · O+ · 2 units",
      time: "8 min ago",
      tone: "blue",
    },
    {
      action: "Driver verified",
      actor: "Admin · Fahad",
      target: "Usman Ali · USR-1047",
      time: "1 hr ago",
      tone: "green",
    },
    {
      action: "Blood order fulfilled",
      actor: "Lahore Blood Centre",
      target: "RQ-2045 · B− · 1 unit",
      time: "31 min ago",
      tone: "green",
    },
  ],
};

const base = (process.env.NEXT_PUBLIC_RESQLINK_API_URL || "").replace(
  /\/$/,
  "",
);
async function get<T>(path: string): Promise<T> {
  const response = await fetch(`${base}${path}`, {
    credentials: "include",
    cache: "no-store",
    headers: { Accept: "application/json" },
  });
  if (!response.ok)
    throw new Error(`${response.status} ${response.statusText}`);
  return response.json() as Promise<T>;
}
async function mutate(
  path: string,
  method: string,
  body: unknown,
): Promise<void> {
  const response = await fetch(`${base}${path}`, {
    method,
    credentials: "include",
    headers: { "Content-Type": "application/json", Accept: "application/json" },
    body: JSON.stringify(body),
  });
  if (!response.ok)
    throw new Error(`${response.status} ${response.statusText}`);
}
export async function loadDashboard(): Promise<DashboardData> {
  if (!base) throw new Error("API URL is not configured");
  const [members, requests, inventory, audit] = await Promise.all([
    get<Member[]>("/admin/users"),
    get<Emergency[]>("/admin/requests"),
    get<Inventory[]>("/admin/inventory"),
    get<Audit[]>("/admin/audit"),
  ]);
  return { members, requests, inventory, audit };
}
export const updateMemberStatus = (id: string, status: Member["status"]) =>
  mutate(`/admin/users/${encodeURIComponent(id)}/status`, "PATCH", { status });
export const updateRequestStatus = (id: string, status: string) =>
  mutate(`/admin/requests/${encodeURIComponent(id)}/status`, "PATCH", {
    status,
  });
export const updateInventory = (group: string, units: number) =>
  mutate(`/admin/inventory/${encodeURIComponent(group)}`, "PUT", { units });
