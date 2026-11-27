import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:surgo/data/db_models.dart';
import 'package:surgo/data/db_service.dart';
import 'package:surgo/repositories/backend.dart';
import 'package:surgo/repositories/repository_failure.dart';
import 'package:surgo/repositories/repository_registry.dart';
import 'package:surgo/repositories/vehicle_repository.dart';
import 'package:surgo/screens/vehicle_form_screen.dart';
import 'package:surgo/state/app_state.dart';

/// Owner vehicle writes and the shared Add/Edit form.
///
/// The repository tests record the exact RPC parameters and storage calls, so a
/// hosted build is proven to upload first, call the owner RPC, read the row back
/// and clean up an upload that never committed. The widget tests drive the one
/// form against the seeded repository, which is the path the app uses offline.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('vehicle photo upload', () {
    test('accepted extensions map to the bucket MIME types', () {
      expect(_upload('cover.JPG').contentType, 'image/jpeg');
      expect(_upload('cover.jpeg').contentType, 'image/jpeg');
      expect(_upload('cover.png').contentType, 'image/png');
      expect(_upload('cover.webp').contentType, 'image/webp');
    });

    test('an unsupported extension is refused before any upload', () {
      expect(
        () => _upload('cover.gif').contentType,
        throwsA(
          isA<RepositoryFailure>().having(
            (failure) => failure.message,
            'message',
            contains('JPG, PNG or WebP'),
          ),
        ),
      );
    });
  });

  group('SupabaseVehicleRepository writes', () {
    test(
      'create uploads photos, calls the RPC and reads the row back',
      () async {
        final backend = _RecordingWriter();
        final repository = SupabaseVehicleRepository(
          backend,
          writer: backend,
          storage: backend,
        );

        final record = await repository.createVehicle(
          ownerProfileId: 'owner-1',
          draft: const VehicleDraft(
            name: 'Honda Click 125i',
            vehicleType: 'motorcycle',
            category: '2-Wheel',
            plateNumber: 'TST 001',
            pricePerDayCentavos: 50000,
            make: 'Honda',
            model: 'Click',
            modelYear: 2023,
            color: 'Black',
          ),
          photos: [_upload('one.jpg'), _upload('two.png')],
        );

        expect(backend.uploads, hasLength(2));
        expect(backend.uploads.first.path, startsWith('owner-1/vehicles/'));
        expect(backend.uploads.first.contentType, 'image/jpeg');
        expect(backend.uploads.last.contentType, 'image/png');
        expect(backend.rpcCalls, ['create_vehicle']);
        expect(backend.rpcParams.single['p_name'], 'Honda Click 125i');
        expect(backend.rpcParams.single['p_plate_number'], 'TST 001');
        expect(backend.rpcParams.single['p_photo_paths'], [
          for (final upload in backend.uploads) upload.path,
        ]);
        expect(record.id, 'veh-1');
        expect(record.status, 'active');
        expect(record.photoPaths, [
          for (final upload in backend.uploads) upload.path,
        ]);
      },
    );

    test(
      'update replaces the photo list and deletes removed objects',
      () async {
        final backend = _RecordingWriter()
          ..seed(
            _vehicleRow(id: 'veh-1', photoPaths: ['owner-1/vehicles/old.jpg']),
          );
        final repository = SupabaseVehicleRepository(
          backend,
          writer: backend,
          storage: backend,
        );

        final record = await repository.updateVehicle(
          ownerProfileId: 'owner-1',
          vehicleId: 'veh-1',
          draft: const VehicleDraft(
            name: 'Honda Click 160',
            vehicleType: 'motorcycle',
            category: '2-Wheel',
            plateNumber: 'TST 001',
            pricePerDayCentavos: 60000,
            listed: false,
          ),
          photos: [_upload('new.webp')],
          removePhotoPaths: const ['owner-1/vehicles/old.jpg'],
        );

        expect(backend.rpcCalls, ['update_vehicle']);
        expect(backend.rpcParams.single['p_listed'], false);
        expect(backend.rpcParams.single['p_photo_paths'], [
          backend.uploads.single.path,
        ]);
        expect(backend.removed, [
          (bucket: 'vehicle-photos', path: 'owner-1/vehicles/old.jpg'),
        ]);
        expect(record.name, 'Honda Click 160');
        expect(record.status, 'inactive');
        expect(record.photoPaths, [backend.uploads.single.path]);
      },
    );

    test('update with no photo changes sends a null list', () async {
      final backend = _RecordingWriter()
        ..seed(
          _vehicleRow(id: 'veh-1', photoPaths: ['owner-1/vehicles/old.jpg']),
        );
      final repository = SupabaseVehicleRepository(
        backend,
        writer: backend,
        storage: backend,
      );

      final record = await repository.updateVehicle(
        ownerProfileId: 'owner-1',
        vehicleId: 'veh-1',
        draft: const VehicleDraft(
          name: 'Honda Click',
          vehicleType: 'motorcycle',
          category: '2-Wheel',
          plateNumber: 'TST 001',
          pricePerDayCentavos: 50000,
        ),
      );

      expect(backend.uploads, isEmpty);
      expect(backend.removed, isEmpty);
      expect(backend.rpcParams.single['p_photo_paths'], isNull);
      expect(record.photoPaths, ['owner-1/vehicles/old.jpg']);
    });

    test('a failed create removes the objects it uploaded', () async {
      final backend = _RecordingWriter()
        ..rpcError = RepositoryFailure.unavailable();
      final repository = SupabaseVehicleRepository(
        backend,
        writer: backend,
        storage: backend,
      );

      await expectLater(
        repository.createVehicle(
          ownerProfileId: 'owner-1',
          draft: const VehicleDraft(
            name: 'Honda Click',
            vehicleType: 'motorcycle',
            category: '2-Wheel',
            plateNumber: 'TST 001',
            pricePerDayCentavos: 50000,
          ),
          photos: [_upload('one.jpg')],
        ),
        throwsA(isA<RepositoryFailure>()),
      );

      expect(backend.uploads, hasLength(1));
      expect(backend.removed, [
        (bucket: 'vehicle-photos', path: backend.uploads.single.path),
      ]);
    });

    test('a failed update removes only the new upload', () async {
      final backend = _RecordingWriter()
        ..seed(
          _vehicleRow(id: 'veh-1', photoPaths: ['owner-1/vehicles/old.jpg']),
        )
        ..rpcError = RepositoryFailure.unavailable();
      final repository = SupabaseVehicleRepository(
        backend,
        writer: backend,
        storage: backend,
      );

      await expectLater(
        repository.updateVehicle(
          ownerProfileId: 'owner-1',
          vehicleId: 'veh-1',
          draft: const VehicleDraft(
            name: 'Honda Click',
            vehicleType: 'motorcycle',
            category: '2-Wheel',
            plateNumber: 'TST 001',
            pricePerDayCentavos: 50000,
          ),
          photos: [_upload('new.jpg')],
          removePhotoPaths: const ['owner-1/vehicles/old.jpg'],
        ),
        throwsA(isA<RepositoryFailure>()),
      );

      expect(backend.removed, [
        (bucket: 'vehicle-photos', path: backend.uploads.single.path),
      ]);
    });

    test(
      'a committed create keeps its photos when the read-back fails',
      () async {
        final backend = _RecordingWriter()..failRowAfterRpc = true;
        final repository = SupabaseVehicleRepository(
          backend,
          writer: backend,
          storage: backend,
        );

        await expectLater(
          repository.createVehicle(
            ownerProfileId: 'owner-1',
            draft: const VehicleDraft(
              name: 'Honda Click',
              vehicleType: 'motorcycle',
              category: '2-Wheel',
              plateNumber: 'TST 001',
              pricePerDayCentavos: 50000,
            ),
            photos: [_upload('one.jpg')],
          ),
          throwsA(isA<RepositoryFailure>()),
        );

        expect(backend.uploads, hasLength(1));
        expect(
          backend.removed,
          isEmpty,
          reason: 'the committed row still points at the uploaded photo',
        );
      },
    );

    test('a committed update removes old photos but keeps new ones', () async {
      final backend = _RecordingWriter()
        ..seed(
          _vehicleRow(id: 'veh-1', photoPaths: ['owner-1/vehicles/old.jpg']),
        )
        ..failRowAfterRpc = true;
      final repository = SupabaseVehicleRepository(
        backend,
        writer: backend,
        storage: backend,
      );

      await expectLater(
        repository.updateVehicle(
          ownerProfileId: 'owner-1',
          vehicleId: 'veh-1',
          draft: const VehicleDraft(
            name: 'Honda Click',
            vehicleType: 'motorcycle',
            category: '2-Wheel',
            plateNumber: 'TST 001',
            pricePerDayCentavos: 50000,
          ),
          photos: [_upload('new.jpg')],
          removePhotoPaths: const ['owner-1/vehicles/old.jpg'],
        ),
        throwsA(isA<RepositoryFailure>()),
      );

      expect(backend.removed, [
        (bucket: 'vehicle-photos', path: 'owner-1/vehicles/old.jpg'),
      ]);
      expect(
        backend.removed,
        isNot(
          contains((
            bucket: 'vehicle-photos',
            path: backend.uploads.single.path,
          )),
        ),
      );
    });

    test(
      'the listing toggle calls its own RPC and reads the row back',
      () async {
        final backend = _RecordingWriter()
          ..seed(_vehicleRow(id: 'veh-1', status: 'active'));
        final repository = SupabaseVehicleRepository(
          backend,
          writer: backend,
          storage: backend,
        );

        final record = await repository.setListingStatus(
          vehicleId: 'veh-1',
          listed: false,
        );

        expect(backend.rpcCalls, ['set_vehicle_listing']);
        expect(backend.rpcParams.single, {
          'p_vehicle_id': 'veh-1',
          'p_listed': false,
        });
        expect(record.status, 'inactive');
      },
    );

    test('a signed photo URL comes from the private bucket', () async {
      final backend = _RecordingWriter();
      final repository = SupabaseVehicleRepository(
        backend,
        writer: backend,
        storage: backend,
      );

      final url = await repository.signedPhotoUrl('owner-1/vehicles/one.jpg');

      expect(url, 'https://signed/owner-1/vehicles/one.jpg');
      expect(backend.signed, ['vehicle-photos:owner-1/vehicles/one.jpg']);
    });
  });

  group('VehicleFormScreen', () {
    final state = AppState.instance;
    final db = DbService.instance;
    late List<OwnedVehicle> fleet;

    Future<void> settle() async {
      for (var turn = 0; turn < 12; turn++) {
        await Future<void>.value();
      }
    }

    setUpAll(() async => db.load());

    setUp(() async {
      fleet = [...db.ownerVehicles];
      state.configureRepositories(RepositoryRegistry.mock(db));
      state.cache.restart();
      await settle();
    });

    tearDown(() async {
      db.ownerVehicles
        ..clear()
        ..addAll(fleet);
      state.configureRepositories(RepositoryRegistry.mock(db));
      state.cache.restart();
      await settle();
    });

    Future<void> open(WidgetTester tester, Widget screen) async {
      await tester.binding.setSurfaceSize(const Size(900, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(home: screen));
      await tester.pumpAndSettle();
    }

    testWidgets('add saves a new vehicle through the mock repository', (
      tester,
    ) async {
      await open(tester, const VehicleFormScreen());

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Yamaha NMAX');
      await tester.enterText(fields.at(1), 'TST 900');
      await tester.enterText(fields.at(6), '750');
      await tester.tap(find.text('Add Vehicle'));
      await tester.pumpAndSettle();

      final added = db.ownerVehicles.last;
      expect(added.name, 'Yamaha NMAX');
      expect(added.plate, 'TST 900');
      expect(added.pricePerDay, 75000);
      expect(added.category, OwnedVehicle.categories.first);
      expect(added.status, 'Listed');
    });

    testWidgets('edit saves changed details through the same form', (
      tester,
    ) async {
      final existing = db.ownerVehicles.first;
      final record = await state.repositories.vehicles.fetchVehicle(
        existing.id,
      );
      expect(record, isNotNull);

      await open(tester, VehicleFormScreen(vehicle: record));

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Edited Fleet Vehicle');
      await tester.enterText(fields.at(6), '999');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      final updated = db.ownerVehicles.firstWhere((v) => v.id == existing.id);
      expect(updated.name, 'Edited Fleet Vehicle');
      expect(updated.pricePerDay, 99900);
    });

    testWidgets('an empty name is refused and nothing is saved', (
      tester,
    ) async {
      await open(tester, const VehicleFormScreen());

      await tester.tap(find.text('Add Vehicle'));
      await tester.pumpAndSettle();

      expect(find.text('Enter the vehicle name.'), findsOneWidget);
      expect(db.ownerVehicles, hasLength(fleet.length));
    });
  });
}

VehiclePhotoUpload _upload(String name) => VehiclePhotoUpload(
  fileName: name,
  bytes: Uint8List.fromList(const [1, 2, 3]),
);

Map<String, dynamic> _vehicleRow({
  required String id,
  String status = 'active',
  List<String> photoPaths = const [],
}) => {
  'id': id,
  'owner_profile_id': 'owner-1',
  'service_area_id': 'sa-1',
  'name': 'Honda Click',
  'vehicle_type': 'motorcycle',
  'category': '2-Wheel',
  'make': 'Honda',
  'model': 'Click',
  'model_year': 2023,
  'color': 'Black',
  'plate_number': 'TST 001',
  'price_per_day_centavos': 50000,
  'status': status,
  'rating': 5,
  'total_rentals': 0,
  'photo_paths': photoPaths,
};

/// A backend that records the write surface and keeps a tiny vehicle table so
/// the repository's read-after-write can be checked.
class _RecordingWriter
    implements SurgoBackend, SurgoWriteBackend, SurgoStorageBackend {
  final Map<String, Map<String, dynamic>> vehicles = {};
  final List<String> rpcCalls = [];
  final List<Map<String, dynamic>> rpcParams = [];
  final List<
    ({String bucket, String path, Uint8List bytes, String contentType})
  >
  uploads = [];
  final List<({String bucket, String path})> removed = [];
  final List<String> signed = [];
  Object? rpcError;
  bool failRowAfterRpc = false;
  Object? _pendingRowError;

  void seed(Map<String, dynamic> row) {
    vehicles[row['id'] as String] = Map<String, dynamic>.of(row);
  }

  @override
  Future<List<Map<String, dynamic>>> rows({
    required String table,
    String columns = '*',
    Map<String, Object> eq = const {},
    Map<String, List<Object>> whereIn = const {},
    List<String> whereNull = const [],
    String? orderBy,
    bool ascending = false,
    int? limit,
  }) async {
    final id = eq['id'];
    if (id is String) {
      final row = vehicles[id];
      return row == null ? const [] : [row];
    }
    return vehicles.values.toList();
  }

  @override
  Future<Map<String, dynamic>?> row({
    required String table,
    String columns = '*',
    Map<String, Object> eq = const {},
  }) async {
    final pending = _pendingRowError;
    if (pending != null) {
      _pendingRowError = null;
      throw pending;
    }
    final id = eq['id'];
    return id is String ? vehicles[id] : null;
  }

  @override
  Future<dynamic> rpc({
    required String function,
    Map<String, dynamic> params = const {},
  }) async {
    rpcCalls.add(function);
    rpcParams.add(Map<String, dynamic>.of(params));
    final error = rpcError;
    if (error != null) throw error;
    if (failRowAfterRpc) {
      _pendingRowError = RepositoryFailure.unavailable();
    }

    switch (function) {
      case 'create_vehicle':
        final id = 'veh-${vehicles.length + 1}';
        final paths =
            (params['p_photo_paths'] as List?)?.cast<String>() ??
            const <String>[];
        vehicles[id] = _vehicleRow(id: id, photoPaths: paths)
          ..addAll({
            'name': params['p_name'],
            'vehicle_type': params['p_vehicle_type'],
            'category': params['p_category'],
            'plate_number': params['p_plate_number'],
            'price_per_day_centavos': params['p_price_per_day_centavos'],
            'make': params['p_make'],
            'model': params['p_model'],
            'model_year': params['p_model_year'],
            'color': params['p_color'],
          });
        return id;
      case 'update_vehicle':
        final row = vehicles[params['p_vehicle_id']]!;
        row.addAll({
          'name': params['p_name'],
          'vehicle_type': params['p_vehicle_type'],
          'category': params['p_category'],
          'plate_number': params['p_plate_number'],
          'price_per_day_centavos': params['p_price_per_day_centavos'],
          'make': params['p_make'],
          'model': params['p_model'],
          'model_year': params['p_model_year'],
          'color': params['p_color'],
        });
        if (params['p_listed'] == true) row['status'] = 'active';
        if (params['p_listed'] == false) row['status'] = 'inactive';
        final paths = params['p_photo_paths'];
        if (paths is List) row['photo_paths'] = paths.cast<String>();
        return null;
      case 'set_vehicle_listing':
        final row = vehicles[params['p_vehicle_id']]!;
        row['status'] = params['p_listed'] == true ? 'active' : 'inactive';
        return null;
    }
    return null;
  }

  @override
  Future<void> uploadObject({
    required String bucket,
    required String path,
    required Uint8List bytes,
    required String contentType,
  }) async {
    uploads.add((
      bucket: bucket,
      path: path,
      bytes: bytes,
      contentType: contentType,
    ));
  }

  @override
  Future<void> removeObject({
    required String bucket,
    required String path,
  }) async {
    removed.add((bucket: bucket, path: path));
  }

  @override
  Future<String> signedObjectUrl({
    required String bucket,
    required String path,
    Duration expiresIn = const Duration(minutes: 5),
  }) async {
    signed.add('$bucket:$path');
    return 'https://signed/$path';
  }
}
