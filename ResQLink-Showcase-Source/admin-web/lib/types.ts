// The records the API returns. Names match backend/src/types.ts.
export const GROUPS = ["A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-"] as const;
export type Group = (typeof GROUPS)[number];
export type Role = "patient" | "donor" | "driver" | "bank" | "hospital" | "admin";
export type Place = { address: string; lat: number; lng: number };

export type User = {
  id: string; name: string; email: string; phone: string; role: Role; verified: boolean;
  status: "active" | "suspended"; profileComplete: boolean; createdAt: string;
  bankId?: string; hospitalId?: string;
  profile: { city?: string; address?: string; cnic?: string; licence?: string; bloodGroup?: Group; lat?: number; lng?: number };
};
export type StockRow = { group: Group; available: number; held: number; expired: number; nextExpiry: string | null; fee: number | null; status: "ok" | "low" | "out" };
export type Bank = Place & { id: string; name: string; city: string; phone: string; licenceNo: string; status: "pending" | "verified" | "rejected"; statusReason?: string; createdAt: string; stock?: StockRow[] };
export type Lot = { id: string; group: Group; units: number; held: number; available: number; expired: boolean; expiry: string; fee: number };
export type Stock = { bank: Bank; summary: StockRow[]; lots: Lot[] };
export type Hospital = Place & { id: string; name: string; city: string; phone: string };
export type Vehicle = Place & { id: string; plate: string; kind: "ambulance" | "courier"; status: "available" | "busy" | "offline"; driverId?: string | null; driverName: string | null; lastFixAt?: string };
export type Order = {
  id: string; patientName: string; bankName: string; group: Group; units: number; method: "pickup" | "delivery"; destination?: Place;
  requisitionId: string; amount: number; state: string; paymentRef: string; receiptNo?: string; remarks?: string; tripId?: string;
  deliveryStage?: "preparing" | "out_for_delivery" | "delivered"; receivedBy?: string; createdAt: string; updatedAt: string;
};
export type Payment = { ref: string; txnId: string; orderId: string; patientName: string; amount: number; method: string; status: string; receiptNo?: string; reason?: string; createdAt: string };
export type Fix = { lat: number; lng: number; at: string };
export type Trip = {
  id: string; kind: "ambulance" | "delivery"; patientName: string; orderId?: string; pickup: Place; destination: Place; state: string;
  driverName?: string; driverPhone?: string; plate?: string; lastFix?: Fix | null; route?: [number, number][]; distanceKm?: number;
  etaMin?: number; etaSource?: "road" | "estimate"; createdAt: string; updatedAt: string;
};
export type DonorRequest = { id: string; requesterName: string; group: Group; units: number; place: Place; urgent: boolean; caseRef?: string; state: string; radiusKm: number; accepted: number; createdAt: string };
export type Offer = { id: string; donorName?: string; donorPhone?: string; state: string; distanceKm: number; respondedAt?: string };
export type AuditEvent = { id: string; at: string; action: string; text: string; actorName: string; actorRole: string; caseId?: string };
export type Receipt = { id: string; reference: string; kind: "patient" | "blood"; receivedBy: string; note?: string; state: "matched" | "unreconciled"; createdAt: string };
export type ForecastGroup = { group: Group; status: string; days: number; forecast?: number; mae?: number; baselineMae?: number; stock: number; gap: number | null; risk: "high" | "medium" | "low" | "unknown" };
export type Forecast = { bankId: string; bankName?: string; at: string; horizonDays: number; usesSampleHistory: boolean; groups: ForecastGroup[] };
export type Notice = { id: string; title: string; body: string; read: boolean; createdAt: string };
export type Overview = { members: number; activeMembers: number; pendingBanks: number; verifiedBanks: number; openOrders: number; activeTrips: number; openDonorRequests: number; stock: StockRow[] };
export type Report = {
  from: string; to: string; days: { date: string; ambulance: number; blood: number; donor: number }[];
  orders: Record<string, number>; trips: Record<string, number>; donorRequests: Record<string, number>;
  newMembers: number; paid: number; refunded: number; medianSecondsToDriver: number | null;
};
