import 'dart:typed_data';
import '../entities/entities.dart';

/// A problem the person can read and act on.
class Failure implements Exception {
  const Failure(this.message, {this.code = 'error', this.status = 0});
  final String message;
  final String code;
  final int status;

  bool get offline => code == 'offline';
  @override
  String toString() => message;
}

/// A hint from the server that a record changed, or a live location.
class LiveEvent {
  const LiveEvent(this.name, this.data);
  final String name;
  final Json data;
}

abstract interface class Realtime {
  Stream<LiveEvent> get events;
  bool get connected;
  void connect(String token);
  void disconnect();
}

abstract interface class AuthRepository {
  String? get token;

  /// The signed-in account from a stored session, or null.
  Future<Account?> restore();
  Future<Account> signIn(String email, String password);
  Future<Account> register(Json fields);
  Future<Account> signInWithFirebase(String idToken, AppRole role);
  Future<Account> verify(String code);
  Future<void> resendCode();
  Future<void> forgotPassword(String email);
  Future<void> resetPassword(String email, String code, String password);
  Future<void> signOut();

  /// Forgets a session the server has already ended.
  Future<void> forget();
  Future<Account> saveProfile(Json fields);
  Future<BloodBank?> myBank();
  Future<List<Notice>> notices();
  Future<void> markNoticesRead();
  Future<void> savePushToken(String token);
}

abstract interface class CareRepository {
  // Ambulance and courier trips
  Future<List<Hospital>> hospitals();
  Future<Trip> requestAmbulance(Place pickup, Place destination, {String? hospitalId, String? patientName});
  Future<List<Trip>> trips();
  Future<TripDetails> trip(String id);
  Future<void> retryTrip(String id);
  Future<void> cancelTrip(String id);

  // Driver
  Future<Vehicle?> vehicle();
  Future<Vehicle?> setDuty(bool available, {double? lat, double? lng});
  Future<void> answerTrip(String id, bool accept);
  Future<void> advanceTrip(String id, String to);
  Future<void> sendFixes(String id, List<LocationFix> fixes);

  // Blood orders
  Future<BankSearch> searchBanks(String group, int units, double lat, double lng, {bool wider = false});
  Future<String> uploadRequisition(String name, Uint8List bytes);
  Future<Uint8List?> requisitionImage(String id);
  Future<OrderDetails> placeOrder(Json fields);
  Future<void> payInTestGateway(String ref, String result);
  Future<List<BloodOrder>> orders();
  Future<OrderDetails> order(String id);
  Future<void> orderAction(String id, String action, [Json body = const {}]);

  // Donors
  Future<RequestDetails> askDonors(Json fields);
  Future<List<DonorRequest>> donorRequests();
  Future<RequestDetails> donorRequest(String id);
  Future<void> donorRequestAction(String id, String action, [Json body = const {}]);
  Future<DonorBoard> donorBoard();
  Future<void> answerOffer(String id, bool accept);

  // Blood bank
  Future<Stock> stock();
  Future<void> addLot(String group, int units, String expiry, int fee);

  Future<AssistantReply> ask(String question);
}
