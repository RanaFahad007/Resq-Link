import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:resqlink/core/widgets/live_map.dart';
import 'package:resqlink/data/services/location_service.dart';
import 'package:resqlink/domain/entities/entities.dart';
import 'package:resqlink/domain/repositories/repositories.dart';
import 'package:resqlink/main.dart';
import 'package:resqlink/presentation/app_scope.dart';
import 'package:resqlink/presentation/viewmodels/driver_view_model.dart';
import 'package:resqlink/presentation/viewmodels/session_view_model.dart';

const _now = '2027-01-01T10:00:00.000Z';
final soon = DateTime.now().add(const Duration(minutes: 9)).toUtc().toIso8601String();
const home = {
  'address': 'House 12, Block C, Model Town, near the park gate, Lahore',
  'lat': 31.48,
  'lng': 74.32,
};
const hospital = {'address': 'City General Hospital, Jail Road, Lahore', 'lat': 31.54, 'lng': 74.33};

Json accountJson(String role, {bool verified = true, bool complete = true}) => {
  'id': 'u1',
  'name': 'Areeba Khan',
  'email': '$role@example.com',
  'phone': '+923001234567',
  'role': role,
  'verified': verified,
  'profileComplete': complete,
  if (role == 'bank') 'bankId': 'b1',
  'profile': {...home, 'city': 'Lahore', 'bloodGroup': 'AB-', 'licence': 'LHR-1234', 'available': true},
};
Json tripJson(String state, {String kind = 'ambulance'}) => {
  'id': 'RQ-1001',
  'kind': kind,
  'patientName': 'Areeba Khan',
  'pickup': home,
  'destination': hospital,
  'state': state,
  'driverName': 'Usman Ali',
  'driverPhone': '+923000000020',
  'plate': 'LEA-1122',
  if (state == 'offered') 'offer': {'expiresAt': soon, 'distanceKm': 1.4},
  'lastFix': {'lat': 31.5, 'lng': 74.325, 'at': _now},
  'route': [
    [31.48, 74.32],
    [31.5, 74.325],
    [31.54, 74.33],
  ],
  'etaMin': 7,
  'etaSource': 'road',
  'createdAt': _now,
};
Json orderJson(String state, {String method = 'pickup', String? stage}) => {
  'id': 'OR-1001',
  'patientName': 'Areeba Khan',
  'bankId': 'b1',
  'bankName': 'Lahore Blood Centre',
  'group': 'AB-',
  'units': 2,
  'method': method,
  if (method == 'delivery') 'destination': home,
  'requisitionId': 'f1',
  'amount': 13600,
  'state': state,
  'deliveryStage': ?stage,
  'paymentRef': 'p1',
  'reservations': [
    {'expiresAt': soon},
  ],
  'createdAt': _now,
};
Json paymentJson(String status) => {
  'ref': 'p1',
  'txnId': 'TXN-90001',
  'amount': 13600,
  'method': 'easypaisa',
  'status': status,
  if (status == 'paid') 'receiptNo': 'RC-90001',
  'createdAt': _now,
};
Json requestJson(String state) => {
  'id': 'DR-1001',
  'group': 'AB-',
  'units': 2,
  'place': hospital,
  'urgent': true,
  'state': state,
  'radiusKm': 10,
  'accepted': 1,
  'createdAt': _now,
};
const events = [
  {'text': 'Areeba Khan requested an ambulance', 'at': _now},
];

class FakeRealtime implements Realtime {
  final _events = StreamController<LiveEvent>.broadcast();
  @override
  bool connected = false;
  @override
  Stream<LiveEvent> get events => _events.stream;
  void emit(String name, [Json data = const {}]) => _events.add(LiveEvent(name, data));
  @override
  void connect(String token) => connected = true;
  @override
  void disconnect() => connected = false;
}

class FakeAuth implements AuthRepository {
  FakeAuth([this.stored]);
  Json? stored;
  Failure? failure;
  Json? saved;
  final calls = <String>[];
  @override
  String? token = 'token';

  Account? get _account => stored == null ? null : Account.fromJson(stored!);
  @override
  Future<Account?> restore() async => failure != null ? throw failure! : _account;
  @override
  Future<Account> signIn(String email, String password) async {
    calls.add('signIn $email');
    if (failure != null) throw failure!;
    return _account!;
  }

  @override
  Future<Account> register(Json fields) async {
    saved = fields;
    stored = accountJson(fields['role'] as String, verified: false, complete: false);
    return _account!;
  }

  @override
  Future<Account> signInWithFirebase(String idToken, AppRole role) async => _account!;
  @override
  Future<Account> verify(String code) async {
    if (code != '123456') throw const Failure('That code is wrong or has expired. Request a new one.');
    stored = {...stored!, 'verified': true};
    return _account!;
  }

  @override
  Future<void> resendCode() async => calls.add('resend');
  @override
  Future<void> forgotPassword(String email) async => calls.add('forgot $email');
  @override
  Future<void> resetPassword(String email, String code, String password) async =>
      calls.add('reset $email $code');
  @override
  Future<void> signOut() async => stored = null;
  @override
  Future<void> forget() async => stored = null;
  @override
  Future<Account> saveProfile(Json fields) async {
    saved = fields;
    stored = {
      ...stored!,
      'profileComplete': true,
      'profile': {...stored!['profile'] as Map, ...fields},
    };
    return _account!;
  }

  @override
  Future<BloodBank?> myBank() async => null;
  @override
  Future<List<Notice>> notices() async => [
    Notice.fromJson({
      'title': 'Driver assigned',
      'body': 'Usman Ali is coming in LEA-1122.',
      'read': false,
      'entity': 'trip',
      'entityId': 'RQ-1001',
      'createdAt': _now,
    }),
  ];
  @override
  Future<void> markNoticesRead() async {}
  @override
  Future<void> savePushToken(String token) async {}
}

class FakeCare implements CareRepository {
  final calls = <String>[];
  final sent = <LocationFix>[];
  Failure? fixFailure;
  String tripState = 'on_the_way';
  String orderState = 'paid';
  String orderMethod = 'delivery';
  String? orderStage;
  String requestState = 'matched';
  String bankStatus = 'verified';
  String vehicleStatus = 'available';
  bool empty = false;
  bool noBanks = false;

  @override
  Future<List<Hospital>> hospitals() async => [
    Hospital.fromJson({
      'id': 'h1',
      'name': 'City General Hospital',
      'address': 'Jail Road, Lahore',
      'lat': 31.54,
      'lng': 74.33,
    }),
    Hospital.fromJson({
      'id': 'h2',
      'name': 'Central Medical Centre',
      'address': 'Gulberg III, Lahore',
      'lat': 31.51,
      'lng': 74.34,
    }),
  ];
  @override
  Future<Trip> requestAmbulance(
    Place pickup,
    Place destination, {
    String? hospitalId,
    String? patientName,
  }) async {
    calls.add('ambulance $hospitalId ${pickup.lat}');
    return Trip.fromJson(tripJson(tripState = 'searching'));
  }

  @override
  Future<List<Trip>> trips() async => empty ? [] : [Trip.fromJson(tripJson(tripState))];
  @override
  Future<TripDetails> trip(String id) async =>
      TripDetails.fromJson({'trip': tripJson(tripState), 'events': events});
  @override
  Future<void> retryTrip(String id) async => calls.add('retry');
  @override
  Future<void> cancelTrip(String id) async => calls.add('cancelTrip');
  @override
  Future<Vehicle?> vehicle() async =>
      Vehicle.fromJson({'plate': 'LEA-1122', 'kind': 'ambulance', 'status': vehicleStatus});
  @override
  Future<Vehicle?> setDuty(bool available, {double? lat, double? lng}) async {
    calls.add('duty $available $lat');
    return vehicle();
  }

  @override
  Future<void> answerTrip(String id, bool accept) async => calls.add('answerTrip $accept');
  @override
  Future<void> advanceTrip(String id, String to) async => calls.add('advance $to');
  @override
  Future<void> sendFixes(String id, List<LocationFix> fixes) async {
    if (fixFailure != null) throw fixFailure!;
    sent.addAll(fixes);
  }

  @override
  Future<BankSearch> searchBanks(
    String group,
    int units,
    double lat,
    double lng, {
    bool wider = false,
  }) async {
    calls.add('search $group $units $wider');
    return BankSearch.fromJson({
      'radiusKm': wider ? 100 : 25,
      'canWiden': !wider,
      'results': [
        if (!noBanks)
          for (final (i, name) in ['Lahore Blood Centre', 'City Blood Bank'].indexed)
            {
              'bank': {'id': 'b$i', 'name': name, 'phone': '+924200000000', 'deliveryFee': 400, ...home},
              'available': 12,
              'feePerUnit': 1800 - i * 300,
              'total': (1800 - i * 300) * units,
              'nextExpiry': '2027-01-20',
              'distanceKm': 2.1 + i,
            },
      ],
    });
  }

  @override
  Future<String> uploadRequisition(String name, Uint8List bytes) async => 'f1';
  @override
  Future<Uint8List?> requisitionImage(String id) async => null;
  OrderDetails get _order => OrderDetails.fromJson({
    'order': orderJson(orderState, method: orderMethod, stage: orderStage),
    'payment': paymentJson(orderState == 'awaiting_payment' ? 'pending' : 'paid'),
    'events': events,
  });
  @override
  Future<OrderDetails> placeOrder(Json fields) async => _order;
  @override
  Future<void> payInTestGateway(String ref, String result) async {
    calls.add('pay $result');
    orderState = result == 'succeeded' ? 'paid' : 'closed_unpaid';
  }

  @override
  Future<List<BloodOrder>> orders() async => empty ? [] : [_order.order];
  @override
  Future<OrderDetails> order(String id) async => _order;
  @override
  Future<void> orderAction(String id, String action, [Json body = const {}]) async =>
      calls.add('order $action $body');

  RequestDetails get _request => RequestDetails.fromJson({
    'request': requestJson(requestState),
    'offers': [
      {
        'id': 'o1',
        'state': 'accepted',
        'donorName': 'Sana Malik',
        'donorPhone': '+923000000010',
        'distanceKm': 0.8,
      },
    ],
    'events': events,
  });
  @override
  Future<RequestDetails> askDonors(Json fields) async {
    calls.add('ask ${fields['group']} ${fields['units']}');
    return _request;
  }

  @override
  Future<List<DonorRequest>> donorRequests() async => empty ? [] : [_request.request];
  @override
  Future<RequestDetails> donorRequest(String id) async => _request;
  @override
  Future<void> donorRequestAction(String id, String action, [Json body = const {}]) async =>
      calls.add('request $action $body');
  @override
  Future<DonorBoard> donorBoard() async => DonorBoard.fromJson({
    'eligibility': ['You can donate again in 12 days.'],
    'offers': [
      for (final state in empty ? <String>[] : ['sent', 'accepted'])
        {
          'id': 'o-$state',
          'requestId': 'DR-1001',
          'state': state,
          'requestState': 'open',
          'group': 'AB-',
          'place': hospital,
          'urgent': true,
          'distanceKm': 2.4,
          'expiresAt': soon,
          if (state == 'accepted') 'requesterPhone': '+923001112222',
          'createdAt': _now,
        },
    ],
  });
  @override
  Future<void> answerOffer(String id, bool accept) async => calls.add('offer $id $accept');
  @override
  Future<Stock> stock() async => Stock.fromJson({
    'bank': {'id': 'b1', 'name': 'Lahore Blood Centre', 'status': bankStatus, ...home},
    'summary': [
      for (final g in ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'])
        {'group': g, 'available': 4, 'held': 1, 'status': 'low', 'nextExpiry': '2027-01-20'},
    ],
    'lots': <Object>[],
  });
  @override
  Future<void> addLot(String group, int units, String expiry, int fee) async =>
      calls.add('lot $group $units $fee');
  @override
  Future<AssistantReply> ask(String question) async => AssistantReply.fromJson({
    'reply': 'This sounds urgent. Call 1122 now.',
    'urgent': true,
    'actions': [
      {'label': 'Request an ambulance', 'screen': 'ambulance'},
    ],
    'choices': ['Find blood', 'Can I donate?'],
  });
}

class FakeLocation implements LocationService {
  final fixes = StreamController<LocationFix>.broadcast();
  @override
  Future<LocationFix> current() async => LocationFix(31.5, 74.3, DateTime.now());
  @override
  Stream<LocationFix> watch() => fixes.stream;
}

/// The whole app on fakes.
class TestApp {
  TestApp([Json? account]) : auth = FakeAuth(account) {
    LiveMap.showTiles = false;
  }
  final FakeAuth auth;
  final care = FakeCare();
  final live = FakeRealtime();
  final location = FakeLocation();
  late final session = SessionViewModel(auth, live);
  late final driver = DriverViewModel(care, location);

  AppScope scope(Widget child) =>
      AppScope(session: session, care: care, live: live, location: location, driver: driver, child: child);
  Widget get widget => ResQLink(session: session, scope: scope, seenTour: true);
}
