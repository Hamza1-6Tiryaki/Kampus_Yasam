import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../contracts/contracts.dart';

/// Telefonun GPS konumu. İlk ölçüme kadar konum yayınlanmaz; GPS hatası
/// dinleyiciye iletilir, konum uydurulmaz.
class CampusLocationSource implements LocationSource {
  CampusLocationSource([Stream<LatLng> gps = const Stream.empty()]) {
    _gps = gps.listen(
      (position) {
        _position = position;
        _error = null;
        _changes.add(position);
      },
      onError: (Object error) {
        // GPS sinyali kesilirse son bilinen konumla devam edilir.
        if (_position != null) return;
        _error = error;
        _changes.addError(error);
      },
    );
  }

  late final StreamSubscription<LatLng> _gps;
  final _changes = StreamController<LatLng>.broadcast();
  LatLng? _position;
  Object? _error;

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

  Future<void> dispose() async {
    await _gps.cancel();
    await _changes.close();
  }
}
