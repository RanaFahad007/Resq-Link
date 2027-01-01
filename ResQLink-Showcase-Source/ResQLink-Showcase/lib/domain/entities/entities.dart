/// The records the app works with. Names match the API's own.
library;

typedef Json = Map<String, dynamic>;

List<T> listOf<T>(Object? value, T Function(Json) make) => [
  for (final item in (value as List? ?? const [])) make(Json.from(item as Map)),
];
DateTime _at(Object? value) => DateTime.parse(value as String);
DateTime? _maybeAt(Object? value) => value == null ? null : _at(value);
double _num(Object? value) => (value as num).toDouble();

class Place {
  const Place(this.address, this.lat, this.lng);
  Place.fromJson(Json j)
    : address = j['address'] as String? ?? '',
      lat = _num(j['lat']),
      lng = _num(j['lng']);

  final String address;
  final double lat;
  final double lng;

  Json toJson() => {'address': address, 'lat': lat, 'lng': lng};
}

enum AppRole {
  patient('Patient', 'Request an ambulance or find blood.'),
  donor('Voluntary donor', 'Answer requests near you.'),
  driver('Driver', 'Receive trips and share your location.'),
  bank('Blood bank', 'Manage stock and orders.'),
  hospital('Hospital staff', 'Use the hospital website.'),
  admin('Administrator', 'Use the administration website.');

  const AppRole(this.label, this.subtitle);
  final String label;
  final String subtitle;

  static const signUp = [patient, donor, driver, bank];
  bool get usesApp => signUp.contains(this);
}

class Account {
  Account.fromJson(Json j)
    : id = j['id'] as String,
      name = j['name'] as String,
      email = j['email'] as String,
      phone = j['phone'] as String? ?? '',
      role = AppRole.values.byName(j['role'] as String),
      verified = j['verified'] as bool? ?? false,
      profileComplete = j['profileComplete'] as bool? ?? false,
      bankId = j['bankId'] as String?,
      profile = Json.from(j['profile'] as Map? ?? const {});

  final String id;
  final String name;
  final String email;
  final String phone;
  final AppRole role;
  final bool verified;
  final bool profileComplete;
  final String? bankId;
  final Json profile;

  String text(String key) => profile[key] as String? ?? '';
  String get firstName => name.split(' ').first;
  Place? get home => profile['lat'] == null || profile['lng'] == null
      ? null
      : Place(text('address'), _num(profile['lat']), _num(profile['lng']));
}

class BloodBank {
  BloodBank.fromJson(Json j)
    : id = j['id'] as String,
      name = j['name'] as String,
      place = Place.fromJson(j),
      phone = j['phone'] as String? ?? '',
      status = j['status'] as String? ?? 'verified',
      reason = j['statusReason'] as String?,
      deliveryFee = (j['deliveryFee'] as num? ?? 0).toInt();

  final String id;
  final String name;
  final Place place;
  final String phone;
  final String status;
  final String? reason;
  final int deliveryFee;
}

class BankResult {
  BankResult.fromJson(Json j)
    : bank = BloodBank.fromJson(Json.from(j['bank'] as Map)),
      available = (j['available'] as num).toInt(),
      feePerUnit = (j['feePerUnit'] as num).toInt(),
      total = (j['total'] as num).toInt(),
      nextExpiry = _at(j['nextExpiry']),
      distanceKm = _num(j['distanceKm']);

  final BloodBank bank;
  final int available;
  final int feePerUnit;
  final int total;
  final DateTime nextExpiry;
  final double distanceKm;
}

class BankSearch {
  BankSearch.fromJson(Json j)
    : radiusKm = _num(j['radiusKm']),
      canWiden = j['canWiden'] as bool,
      results = listOf(j['results'], BankResult.fromJson);

  final double radiusKm;
  final bool canWiden;
  final List<BankResult> results;
}

class StockRow {
  StockRow.fromJson(Json j)
    : group = j['group'] as String,
      available = (j['available'] as num).toInt(),
      held = (j['held'] as num).toInt(),
      status = j['status'] as String,
      nextExpiry = _maybeAt(j['nextExpiry']);

  final String group;
  final int available;
  final int held;
  final String status;
  final DateTime? nextExpiry;
}

class Lot {
  Lot.fromJson(Json j)
    : id = j['id'] as String,
      group = j['group'] as String,
      units = (j['units'] as num).toInt(),
      held = (j['held'] as num).toInt(),
      available = (j['available'] as num).toInt(),
      expired = j['expired'] as bool,
      expiry = _at(j['expiry']),
      fee = (j['fee'] as num).toInt();

  final String id;
  final String group;
  final int units;
  final int held;
  final int available;
  final bool expired;
  final DateTime expiry;
  final int fee;
}

class Stock {
  Stock.fromJson(Json j)
    : bank = BloodBank.fromJson(Json.from(j['bank'] as Map)),
      summary = listOf(j['summary'], StockRow.fromJson),
      lots = listOf(j['lots'], Lot.fromJson);

  final BloodBank bank;
  final List<StockRow> summary;
  final List<Lot> lots;
}

class CaseEvent {
  CaseEvent.fromJson(Json j) : text = j['text'] as String, at = _at(j['at']);

  final String text;
  final DateTime at;
}

class BloodOrder {
  BloodOrder.fromJson(Json j)
    : id = j['id'] as String,
      patientName = j['patientName'] as String,
      bankId = j['bankId'] as String,
      bankName = j['bankName'] as String,
      group = j['group'] as String,
      units = (j['units'] as num).toInt(),
      delivery = j['method'] == 'delivery',
      destination = j['destination'] == null ? null : Place.fromJson(Json.from(j['destination'] as Map)),
      requisitionId = j['requisitionId'] as String,
      amount = (j['amount'] as num).toInt(),
      state = j['state'] as String,
      stage = j['deliveryStage'] as String?,
      paymentRef = j['paymentRef'] as String,
      receiptNo = j['receiptNo'] as String?,
      remarks = j['remarks'] as String?,
      receivedBy = j['receivedBy'] as String?,
      tripId = j['tripId'] as String?,
      payBefore = _maybeAt(((j['reservations'] as List?)?.firstOrNull as Map?)?['expiresAt']),
      createdAt = _at(j['createdAt']);

  final String id;
  final String patientName;
  final String bankId;
  final String bankName;
  final String group;
  final int units;
  final bool delivery;
  final Place? destination;
  final String requisitionId;
  final int amount;
  final String state;
  final String? stage;
  final String paymentRef;
  final String? receiptNo;
  final String? remarks;
  final String? receivedBy;
  final String? tripId;
  final DateTime? payBefore;
  final DateTime createdAt;

  bool get open => const {'awaiting_payment', 'paid', 'confirmed', 'refund_pending'}.contains(state);
  String get label => switch (state) {
    'awaiting_payment' => 'Waiting for payment',
    'closed_unpaid' => 'Closed, not paid',
    'paid' => 'Paid, bank is checking',
    'confirmed' => switch (stage) {
      'preparing' => 'Approved, preparing',
      'out_for_delivery' => 'Out for delivery',
      _ => 'Ready to collect',
    },
    'fulfilled' => delivery ? 'Delivered' : 'Collected',
    'refund_pending' => 'Refund in progress',
    'refunded' => 'Refunded',
    _ => state,
  };
}

class Payment {
  Payment.fromJson(Json j)
    : ref = j['ref'] as String,
      txnId = j['txnId'] as String,
      amount = (j['amount'] as num).toInt(),
      method = j['method'] as String,
      status = j['status'] as String,
      receiptNo = j['receiptNo'] as String?,
      createdAt = _at(j['createdAt']);

  final String ref;
  final String txnId;
  final int amount;
  final String method;
  final String status;
  final String? receiptNo;
  final DateTime createdAt;

  String get methodLabel => switch (method) {
    'jazzcash' => 'JazzCash',
    'easypaisa' => 'Easypaisa',
    _ => 'Card',
  };
  String get label => switch (status) {
    'pending' => 'Not paid yet',
    'uncertain' => 'Waiting for the provider',
    'paid' => 'Paid',
    'failed' => 'Failed',
    'reconciliation' => 'Paid late, bank is checking',
    'refund_pending' => 'Refund in progress',
    'refunded' => 'Refunded',
    _ => status,
  };
}

class OrderDetails {
  OrderDetails.fromJson(Json j)
    : order = BloodOrder.fromJson(Json.from(j['order'] as Map)),
      payment = Payment.fromJson(Json.from(j['payment'] as Map)),
      events = listOf(j['events'], CaseEvent.fromJson);

  final BloodOrder order;
  final Payment payment;
  final List<CaseEvent> events;
}

class LocationFix {
  const LocationFix(this.lat, this.lng, this.at);
  LocationFix.fromJson(Json j) : lat = _num(j['lat']), lng = _num(j['lng']), at = _at(j['at']);

  final double lat;
  final double lng;
  final DateTime at;

  Json toJson() => {
    'lat': lat,
    'lng': lng,
    // Always three decimals, because the API compares these as text.
    'at': DateTime.fromMillisecondsSinceEpoch(at.millisecondsSinceEpoch, isUtc: true).toIso8601String(),
  };
}

class Trip {
  Trip.fromJson(Json j)
    : id = j['id'] as String,
      delivery = j['kind'] == 'delivery',
      patientName = j['patientName'] as String,
      pickup = Place.fromJson(Json.from(j['pickup'] as Map)),
      destination = Place.fromJson(Json.from(j['destination'] as Map)),
      state = j['state'] as String,
      driverName = j['driverName'] as String?,
      driverPhone = j['driverPhone'] as String?,
      plate = j['plate'] as String?,
      offerExpires = _maybeAt((j['offer'] as Map?)?['expiresAt']),
      offerKm = ((j['offer'] as Map?)?['distanceKm'] as num?)?.toDouble(),
      lastFix = j['lastFix'] == null ? null : LocationFix.fromJson(Json.from(j['lastFix'] as Map)),
      route = [for (final p in (j['route'] as List? ?? const [])) (_num((p as List)[0]), _num(p[1]))],
      etaMin = (j['etaMin'] as num?)?.round(),
      onRoad = j['etaSource'] == 'road',
      createdAt = _at(j['createdAt']);

  final String id;
  final bool delivery;
  final String patientName;
  final Place pickup;
  final Place destination;
  final String state;
  final String? driverName;
  final String? driverPhone;
  final String? plate;
  final DateTime? offerExpires;
  final double? offerKm;
  final LocationFix? lastFix;
  final List<(double, double)> route;
  final int? etaMin;
  final bool onRoad;
  final DateTime createdAt;

  bool get open => !const {'completed', 'cancelled'}.contains(state);
  bool get moving => const {'assigned', 'at_pickup', 'on_the_way'}.contains(state);
  int get step => switch (state) {
    'assigned' => 1,
    'at_pickup' => 2,
    'on_the_way' => 3,
    'completed' => 5,
    _ => 0,
  };
  String get label => switch (state) {
    'searching' || 'offered' => delivery ? 'Finding a courier' : 'Finding a driver',
    'assigned' => 'Driver is coming',
    'at_pickup' => 'At the pickup point',
    'on_the_way' => 'On the way',
    'completed' => delivery ? 'Delivered' : 'Arrived',
    'cancelled' => 'Cancelled',
    'no_vehicle' => 'No vehicle is free',
    _ => state,
  };
}

class TripDetails {
  TripDetails.fromJson(Json j)
    : trip = Trip.fromJson(Json.from(j['trip'] as Map)),
      events = listOf(j['events'], CaseEvent.fromJson);

  final Trip trip;
  final List<CaseEvent> events;
}

class DonorRequest {
  DonorRequest.fromJson(Json j)
    : id = j['id'] as String,
      group = j['group'] as String,
      units = (j['units'] as num).toInt(),
      place = Place.fromJson(Json.from(j['place'] as Map)),
      urgent = j['urgent'] as bool? ?? false,
      state = j['state'] as String,
      radiusKm = _num(j['radiusKm']),
      accepted = (j['accepted'] as num).toInt(),
      createdAt = _at(j['createdAt']);

  final String id;
  final String group;
  final int units;
  final Place place;
  final bool urgent;
  final String state;
  final double radiusKm;
  final int accepted;
  final DateTime createdAt;

  bool get open => !const {'fulfilled', 'cancelled'}.contains(state);
  String get label => switch (state) {
    'open' => 'Asking donors',
    'matched' => 'Donors found',
    'no_match' => 'No donor nearby yet',
    'fulfilled' => 'Completed',
    'cancelled' => 'Cancelled',
    _ => state,
  };
}

class DonorReply {
  DonorReply.fromJson(Json j)
    : id = j['id'] as String,
      state = j['state'] as String,
      name = j['donorName'] as String?,
      phone = j['donorPhone'] as String?,
      distanceKm = _num(j['distanceKm']);

  final String id;
  final String state;
  final String? name;
  final String? phone;
  final double distanceKm;
}

class RequestDetails {
  RequestDetails.fromJson(Json j)
    : request = DonorRequest.fromJson(Json.from(j['request'] as Map)),
      replies = listOf(j['offers'], DonorReply.fromJson),
      events = listOf(j['events'], CaseEvent.fromJson);

  final DonorRequest request;
  final List<DonorReply> replies;
  final List<CaseEvent> events;
}

class DonationOffer {
  DonationOffer.fromJson(Json j)
    : id = j['id'] as String,
      requestId = j['requestId'] as String,
      state = j['state'] as String,
      requestState = j['requestState'] as String?,
      group = j['group'] as String,
      place = Place.fromJson(Json.from(j['place'] as Map)),
      urgent = j['urgent'] as bool? ?? false,
      distanceKm = _num(j['distanceKm']),
      expiresAt = _at(j['expiresAt']),
      requesterName = j['requesterName'] as String?,
      requesterPhone = j['requesterPhone'] as String?,
      createdAt = _at(j['createdAt']);

  final String id;
  final String requestId;
  final String state;
  final String? requestState;
  final String group;
  final Place place;
  final bool urgent;
  final double distanceKm;
  final DateTime expiresAt;
  final String? requesterName;
  final String? requesterPhone;
  final DateTime createdAt;

  bool get waiting => state == 'sent' && expiresAt.isAfter(DateTime.now());
  bool get active => state == 'accepted' && !const {'fulfilled', 'cancelled'}.contains(requestState);
  String get label => switch (state) {
    'sent' => waiting ? 'Waiting for your answer' : 'Expired',
    'accepted' => switch (requestState) {
      'fulfilled' => 'Completed',
      'cancelled' => 'Request cancelled',
      _ => 'You accepted',
    },
    'declined' => 'You declined',
    _ => 'Expired',
  };
}

class DonorBoard {
  DonorBoard.fromJson(Json j)
    : issues = [for (final i in j['eligibility'] as List) '$i'],
      offers = listOf(j['offers'], DonationOffer.fromJson);

  final List<String> issues;
  final List<DonationOffer> offers;
}

class Vehicle {
  Vehicle.fromJson(Json j)
    : plate = j['plate'] as String,
      courier = j['kind'] == 'courier',
      status = j['status'] as String;

  final String plate;
  final bool courier;
  final String status;
}

class Hospital {
  Hospital.fromJson(Json j)
    : id = j['id'] as String,
      name = j['name'] as String,
      place = Place('${j['name']}, ${j['address']}', _num(j['lat']), _num(j['lng']));

  final String id;
  final String name;
  final Place place;
}

class Notice {
  Notice.fromJson(Json j)
    : title = j['title'] as String,
      body = j['body'] as String,
      read = j['read'] as bool? ?? false,
      entity = j['entity'] as String?,
      entityId = j['entityId'] as String?,
      createdAt = _at(j['createdAt']);

  final String title;
  final String body;
  final bool read;
  final String? entity;
  final String? entityId;
  final DateTime createdAt;
}

class AssistantReply {
  AssistantReply.fromJson(Json j)
    : text = j['reply'] as String,
      urgent = j['urgent'] as bool? ?? false,
      actions = [
        for (final a in j['actions'] as List? ?? const [])
          (label: (a as Map)['label'] as String, screen: a['screen'] as String),
      ],
      choices = [for (final c in j['choices'] as List? ?? const []) '$c'];

  final String text;
  final bool urgent;
  final List<({String label, String screen})> actions;
  final List<String> choices;
}
