import 'dart:typed_data';
import '../../domain/entities/entities.dart';
import '../../domain/repositories/repositories.dart';
import '../services/api_client.dart';

class ApiCareRepository implements CareRepository {
  ApiCareRepository(this._api);
  final ApiClient _api;

  static Json _map(dynamic body) => Json.from(body as Map);

  @override
  Future<List<Hospital>> hospitals() async => listOf(await _api.get('/hospitals'), Hospital.fromJson);
  @override
  Future<Trip> requestAmbulance(
    Place pickup,
    Place destination, {
    String? hospitalId,
    String? patientName,
  }) async => Trip.fromJson(
    _map(
      await _api.post('/trips', {
        'pickup': pickup.toJson(),
        'destination': destination.toJson(),
        'hospitalId': ?hospitalId,
        'patientName': ?patientName,
      }),
    ),
  );
  @override
  Future<List<Trip>> trips() async => listOf(await _api.get('/trips'), Trip.fromJson);
  @override
  Future<TripDetails> trip(String id) async => TripDetails.fromJson(_map(await _api.get('/trips/$id')));
  @override
  Future<void> retryTrip(String id) => _api.post('/trips/$id/retry');
  @override
  Future<void> cancelTrip(String id) => _api.post('/trips/$id/cancel');

  Vehicle? _vehicle(dynamic body) {
    final v = (body as Map)['vehicle'];
    return v == null ? null : Vehicle.fromJson(_map(v));
  }

  @override
  Future<Vehicle?> vehicle() async => _vehicle(await _api.get('/driver/vehicle'));
  @override
  Future<Vehicle?> setDuty(bool available, {double? lat, double? lng}) async =>
      _vehicle(await _api.post('/driver/status', {'available': available, 'lat': ?lat, 'lng': ?lng}));
  @override
  Future<void> answerTrip(String id, bool accept) => _api.post('/trips/$id/${accept ? 'accept' : 'decline'}');
  @override
  Future<void> advanceTrip(String id, String to) => _api.post('/trips/$id/advance', {'to': to});
  @override
  Future<void> sendFixes(String id, List<LocationFix> fixes) => _api.post('/trips/$id/fixes', {
    'fixes': [for (final f in fixes) f.toJson()],
  });

  @override
  Future<BankSearch> searchBanks(
    String group,
    int units,
    double lat,
    double lng, {
    bool wider = false,
  }) async => BankSearch.fromJson(
    _map(
      await _api.get('/banks/search', {
        'group': group,
        'units': '$units',
        'lat': '$lat',
        'lng': '$lng',
        'wider': '$wider',
      }),
    ),
  );

  @override
  Future<String> uploadRequisition(String name, Uint8List bytes) async {
    final type = switch (name.split('.').last.toLowerCase()) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      _ => 'image/jpeg',
    };
    return _map(await _api.upload('/uploads', name, bytes, type))['id'] as String;
  }

  @override
  Future<Uint8List?> requisitionImage(String id) async {
    final file = await _api.file('/uploads/$id');
    return file.mime.startsWith('image/') ? file.bytes : null;
  }

  @override
  Future<OrderDetails> placeOrder(Json fields) async =>
      OrderDetails.fromJson(_map(await _api.post('/orders', fields)));
  @override
  Future<void> payInTestGateway(String ref, String result) =>
      _api.post('/sandbox/${Uri.encodeComponent(ref)}/authorise', {'result': result});
  @override
  Future<List<BloodOrder>> orders() async => listOf(await _api.get('/orders'), BloodOrder.fromJson);
  @override
  Future<OrderDetails> order(String id) async => OrderDetails.fromJson(_map(await _api.get('/orders/$id')));
  @override
  Future<void> orderAction(String id, String action, [Json body = const {}]) =>
      _api.post('/orders/$id/$action', body);

  @override
  Future<RequestDetails> askDonors(Json fields) async =>
      RequestDetails.fromJson(_map(await _api.post('/donor-requests', fields)));
  @override
  Future<List<DonorRequest>> donorRequests() async =>
      listOf(await _api.get('/donor-requests'), DonorRequest.fromJson);
  @override
  Future<RequestDetails> donorRequest(String id) async =>
      RequestDetails.fromJson(_map(await _api.get('/donor-requests/$id')));
  @override
  Future<void> donorRequestAction(String id, String action, [Json body = const {}]) =>
      _api.post('/donor-requests/$id/$action', body);
  @override
  Future<DonorBoard> donorBoard() async => DonorBoard.fromJson(_map(await _api.get('/donor/offers')));
  @override
  Future<void> answerOffer(String id, bool accept) =>
      _api.post('/donor/offers/${Uri.encodeComponent(id)}/respond', {'accept': accept});

  @override
  Future<Stock> stock() async => Stock.fromJson(_map(await _api.get('/bank/stock')));
  @override
  Future<void> addLot(String group, int units, String expiry, int fee) =>
      _api.post('/bank/lots', {'group': group, 'units': units, 'expiry': expiry, 'fee': fee});

  @override
  Future<AssistantReply> ask(String question) async =>
      AssistantReply.fromJson(_map(await _api.post('/assistant', {'question': question})));
}
