import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../config/app_config.dart';
import '../contracts/contracts.dart';

/// Gerçek GPS ya da Sunum Modu'nda seçilen sabit nokta. İlk ölçüme kadar konum
/// yayınlanmaz; GPS hatası dinleyiciye iletilir, konum uydurulmaz.
class CampusLocationSource implements LocationSource {
  CampusLocationSource([Stream<LatLng> gps = const Stream.empty()]) {
    _gps = gps.listen(
      (position) {
        _real = position;
        _error = null;
        if (_simulated == null) _changes.add(position);
      },
      onError: (Object error) {
        // GPS sinyali kesilirse son bilinen konumla devam edilir.
        if (_real != null) return;
        _error = error;
        if (_simulated == null) _changes.addError(error);
      },
    );
  }

  late final StreamSubscription<LatLng> _gps;
  final _changes = StreamController<LatLng>.broadcast();
  LatLng? _real;
  LatLng? _simulated;
  Object? _error;

  LatLng? get _position => _simulated ?? _real;

  @override
  Stream<LatLng> watchPosition() => Stream.multi((out) {
    if (_position case final position?) {
      out.add(position);
    } else if (_error case final error?) {
      out.addError(error);
    }
    final sub = _changes.stream.listen(
      out.add,
      onError: out.addError,
      onDone: out.close,
    );
    out.onCancel = () {
      sub.cancel();
    };
  });

  /// null verilirse Sunum Modu kapanır ve gerçek konuma dönülür.
  void setSimulatedWaypoint(DemoWaypoint? waypoint) {
    if (_changes.isClosed) return;
    _simulated = waypoint?.position;
    if (_position case final position?) {
      _changes.add(position);
    } else if (_error case final error?) {
      _changes.addError(error);
    }
  }

  Future<void> dispose() async {
    await _gps.cancel();
    await _changes.close();
  }
}
