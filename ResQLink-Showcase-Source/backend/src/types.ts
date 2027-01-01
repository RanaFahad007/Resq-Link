export const BLOOD_GROUPS = ["A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-"] as const;
export type BloodGroup = (typeof BLOOD_GROUPS)[number];

export const ROLES = ["patient", "donor", "driver", "bank", "hospital", "admin"] as const;
export type Role = (typeof ROLES)[number];

export type Place = { address: string; lat: number; lng: number };

export type Profile = {
  dob?: string;
  gender?: string;
  cnic?: string;
  city?: string;
  address?: string;
  lat?: number;
  lng?: number;
  geohash?: string;
  bloodGroup?: BloodGroup;
  lastDonation?: string;
  healthConfirmed?: boolean;
  available?: boolean;
  licence?: string;
};

export type User = {
  id: string;
  name: string;
  email: string;
  phone: string;
  passwordHash: string;
  role: Role;
  verified: boolean;
  status: "active" | "suspended";
  profileComplete: boolean;
  profile: Profile;
  bankId?: string;
  hospitalId?: string;
  vehicleId?: string;
  pushTokens?: string[];
  createdAt: string;
};

export type Bank = Place & {
  id: string;
  name: string;
  city: string;
  phone: string;
  licenceNo: string;
  status: "pending" | "verified" | "rejected";
  statusReason?: string;
  ownerId: string;
  deliveryFee: number;
  createdAt: string;
};

export type Hospital = Place & { id: string; name: string; city: string; phone: string };

export type Vehicle = {
  id: string;
  plate: string;
  kind: "ambulance" | "courier";
  driverId?: string | null;
  status: "available" | "busy" | "offline";
  lat: number;
  lng: number;
  geohash: string;
  lastFixAt?: string;
};

export type Lot = {
  id: string;
  bankId: string;
  group: BloodGroup;
  units: number;
  held: number;
  expiry: string;
  fee: number;
  createdAt: string;
};

export type Reservation = {
  id: string;
  lotId: string;
  units: number;
  expiresAt: string;
  state: "held" | "committed" | "released" | "returned" | "discarded";
};

export type OrderState =
  | "awaiting_payment"
  | "closed_unpaid"
  | "paid"
  | "confirmed"
  | "fulfilled"
  | "refund_pending"
  | "refunded";

export type Order = {
  id: string;
  patientId: string;
  patientName: string;
  bankId: string;
  bankName: string;
  group: BloodGroup;
  units: number;
  method: "pickup" | "delivery";
  destination?: Place;
  requisitionId: string;
  amount: number;
  state: OrderState;
  reservations: Reservation[];
  paymentRef: string;
  receiptNo?: string;
  remarks?: string;
  tripId?: string;
  deliveryStage?: "preparing" | "out_for_delivery" | "delivered";
  receivedBy?: string;
  createdAt: string;
  updatedAt: string;
};

export type Payment = {
  ref: string;
  txnId: string;
  orderId: string;
  bankId: string;
  patientId: string;
  patientName: string;
  amount: number;
  method: "jazzcash" | "easypaisa" | "card";
  status:
    | "pending"
    | "uncertain"
    | "paid"
    | "failed"
    | "reconciliation"
    | "refund_pending"
    | "refunded";
  receiptNo?: string;
  reason?: string;
  createdAt: string;
  updatedAt: string;
};

export type DonorRequest = {
  id: string;
  requesterId: string;
  requesterName: string;
  hospitalId?: string;
  group: BloodGroup;
  units: number;
  place: Place;
  urgent: boolean;
  caseRef?: string;
  state: "open" | "matched" | "no_match" | "fulfilled" | "cancelled";
  radiusKm: number;
  accepted: number;
  createdAt: string;
  updatedAt: string;
};

export type Offer = {
  id: string;
  requestId: string;
  donorId: string;
  donorName: string;
  state: "sent" | "accepted" | "declined" | "expired";
  distanceKm: number;
  score: number;
  factors: Record<string, number>;
  group: BloodGroup;
  place: Place;
  urgent: boolean;
  expiresAt: string;
  respondedAt?: string;
  createdAt: string;
};

export type TripState =
  | "searching"
  | "offered"
  | "assigned"
  | "at_pickup"
  | "on_the_way"
  | "completed"
  | "cancelled"
  | "no_vehicle";

export type Fix = { lat: number; lng: number; at: string };

export type Trip = {
  id: string;
  kind: "ambulance" | "delivery";
  requesterId: string;
  patientId: string;
  patientName: string;
  hospitalId?: string;
  orderId?: string;
  bankId?: string;
  pickup: Place;
  destination: Place;
  state: TripState;
  offer?: { driverId: string; vehicleId: string; expiresAt: string; etaMin: number; distanceKm: number; score: number } | null;
  triedVehicleIds: string[];
  assignments: { driverId: string; driverName: string; vehicleId: string; plate: string; at: string; current: boolean }[];
  driverId?: string;
  driverName?: string;
  driverPhone?: string;
  plate?: string;
  lastFix?: Fix | null;
  route?: [number, number][];
  distanceKm?: number;
  etaMin?: number;
  etaSource?: "road" | "estimate";
  etaAt?: string;
  createdAt: string;
  updatedAt: string;
};

export type AuditEvent = {
  id: string;
  at: string;
  action: string;
  text: string;
  actorId: string;
  actorName: string;
  actorRole: Role | "system";
  targetId?: string;
  caseId?: string;
  bankId?: string;
  data?: Record<string, unknown>;
};
