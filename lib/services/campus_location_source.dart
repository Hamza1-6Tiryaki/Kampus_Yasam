import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../config/app_config.dart';
import '../contracts/contracts.dart';

/// Konumun Atatürk Üniversitesi kampüs sınırları içinde olup olmadığını belirten
/// geofence doğrulama sonucu.
class GeofenceCheckResult {
  const GeofenceCheckResult({
    required this.allowed,
    required this.position,
    this.message,
  });

  /// Konum kampüs sınırları içindeyse `true`.
  final bool allowed;

  /// Kontrol edilen konum.
  final LatLng position;

  /// Kampüs dışındaysa kullanıcıya gösterilecek Türkçe açıklama; izinliyse `null`.
  final String? message;
}

/// Gerçek GPS akışı ile Sunum Modu (Demo GPS Simülatörü) arasında kesintisiz
/// geçiş yapan konum kaynağı.
///
/// - Yeni dinleyicilere [Stream.multi] ile mevcut konumu anında yayınlar.
/// - Kapalı alan sunumlarında (ör. Milli Teknoloji Atölyesi) [setSimulatedWaypoint]
///   ile [AppConfig.demoWaypoints] içindeki 6 gerçek OSM noktasına tek dokunuşla
///   ışınlanmayı sağlar.
/// - İhbar öncesi Atatürk Üniversitesi kampüs geofence doğrulaması sunar.
class CampusLocationSource implements LocationSource {
  CampusLocationSource({
    LatLng? initialPosition,
    DemoWaypoint? initialWaypoint,
    Stream<LatLng>? realGpsStream,
    this.waitForGps = false,
  }) : _fallbackPosition = initialPosition ?? AppConfig.campusCenter,
       _activeWaypoint = initialWaypoint,
       _simulatedPosition = initialWaypoint?.position {
    if (realGpsStream != null) {
      attachRealGpsStream(realGpsStream);
    }
  }

  /// `true` ise ilk gerçek ölçüme kadar konum yayınlanmaz ve GPS hatası
  /// dinleyiciye iletilir; kullanıcıya kampüs merkezi kendi konumu gibi
  /// gösterilmez.
  final bool waitForGps;

  final LatLng _fallbackPosition;
  final StreamController<LatLng> _positionController =
      StreamController<LatLng>.broadcast();
  final StreamController<DemoWaypoint?> _waypointController =
      StreamController<DemoWaypoint?>.broadcast();

  StreamSubscription<LatLng>? _realGpsSub;
  LatLng? _lastRealPosition;
  Object? _gpsError;
  LatLng? _simulatedPosition;
  DemoWaypoint? _activeWaypoint;
  bool _disposed = false;

  /// Sunum Modu için kullanılabilir gerçek OSM kampüs noktaları.
  List<DemoWaypoint> get availableWaypoints => AppConfig.demoWaypoints;

  /// Etkin konum: Sunum Modu açıksa simüle konum, değilse gerçek GPS veya
  /// başlangıç kampüs konumu.
  LatLng get currentPosition =>
      _simulatedPosition ?? _lastRealPosition ?? _fallbackPosition;

  bool get _hasPosition =>
      !waitForGps || _simulatedPosition != null || _lastRealPosition != null;

  /// Sunum Modu (simüle edilmiş konum) etkinse `true`.
  bool get isPresentationMode => _simulatedPosition != null;

  /// Sunum Modu'nda seçili kampüs noktası; gerçek GPS veya özel koordinatta `null`.
  DemoWaypoint? get activeWaypoint => _activeWaypoint;

  /// Etkin konumun Atatürk Üniversitesi kampüs sınırları içinde olup olmadığını döner.
  bool get isCurrentPositionInsideCampus =>
      AppConfig.isInsideCampusGeofence(currentPosition);

  @override
  Stream<LatLng> watchPosition() => Stream.multi((controller) {
    if (_hasPosition) {
      controller.add(currentPosition);
    } else if (_gpsError case final error?) {
      controller.addError(error);
    }
    if (_disposed) {
      controller.close();
      return;
    }
    final sub = _positionController.stream.listen(
      controller.add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = sub.cancel;
  });

  /// Seçili Sunum Modu noktasını canlı olarak izler; yeni dinleyiciye mevcut
  /// değeri hemen verir.
  Stream<DemoWaypoint?> watchActiveWaypoint() => Stream.multi((controller) {
    controller.add(_activeWaypoint);
    if (_disposed) {
      controller.close();
      return;
    }
    final sub = _waypointController.stream.listen(
      controller.add,
      onError: controller.addError,
      onDone: controller.close,
    );
    controller.onCancel = sub.cancel;
  });

  /// Gerçek GPS akışını (`geolocator` eklendikten sonra) bağlar veya değiştirir.
  void attachRealGpsStream(Stream<LatLng>? realGpsStream) {
    if (_disposed) return;
    _realGpsSub?.cancel();
    _realGpsSub = null;
    if (realGpsStream == null) return;

    _realGpsSub = realGpsStream.listen(
      (position) {
        if (_disposed) return;
        _lastRealPosition = position;
        _gpsError = null;
        if (!isPresentationMode) {
          _positionController.add(position);
        }
      },
      onError: (Object error) {
        // GPS sinyali kesilirse son bilinen konumla devam et.
        if (_disposed || !waitForGps || _lastRealPosition != null) return;
        _gpsError = error;
        if (!isPresentationMode) _positionController.addError(error);
      },
    );
  }

  /// Sunum Modu noktasını ayarlar. `null` verilirse Sunum Modu kapanır ve gerçek
  /// GPS konumuna (yoksa başlangıç konumuna) dönülür.
  void setSimulatedWaypoint(DemoWaypoint? waypoint) {
    if (_disposed) return;
    _activeWaypoint = waypoint;
    _simulatedPosition = waypoint?.position;
    _waypointController.add(_activeWaypoint);
    if (_hasPosition) _positionController.add(currentPosition);
  }

  /// `AppConfig.demoWaypoints` içindeki kimlikle Sunum Modu noktası seçer.
  /// Eşleşen nokta varsa `true`, yoksa `false` döner.
  bool selectWaypointById(String waypointId) {
    for (final waypoint in AppConfig.demoWaypoints) {
      if (waypoint.id == waypointId) {
        setSimulatedWaypoint(waypoint);
        return true;
      }
    }
    return false;
  }

  /// Sunum Modu için serbest bir koordinat ayarlar. `null` verilirse Sunum Modu
  /// kapatılır ve gerçek GPS akışına dönülür.
  void setSimulatedPosition(LatLng? position) {
    if (_disposed) return;
    _simulatedPosition = position;
    _activeWaypoint = position == null ? null : _matchWaypoint(position);
    _waypointController.add(_activeWaypoint);
    if (_hasPosition) _positionController.add(currentPosition);
  }

  /// Verilen konumun Atatürk Üniversitesi Erzurum kampüs geofence sınırları
  /// içinde olup olmadığını doğrular.
  GeofenceCheckResult validateGeofence(LatLng position) {
    if (AppConfig.isInsideCampusGeofence(position)) {
      return GeofenceCheckResult(allowed: true, position: position);
    }
    return GeofenceCheckResult(
      allowed: false,
      position: position,
      message:
          'Konumunuz Atatürk Üniversitesi kampüs sınırları dışında. '
          'İhbar göndermek için kampüs içinde olmalı veya Sunum Modu ile '
          'bir kampüs noktası seçmelisiniz.',
    );
  }

  /// Mevcut etkin konum için kampüs geofence kontrolü yapar.
  GeofenceCheckResult validateCurrentGeofence() =>
      validateGeofence(currentPosition);

  /// Tüm akış aboneliklerini ve denetleyicileri temiz biçimde kapatır.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _realGpsSub?.cancel();
    _realGpsSub = null;
    await _positionController.close();
    await _waypointController.close();
  }

  static DemoWaypoint? _matchWaypoint(LatLng position) {
    for (final waypoint in AppConfig.demoWaypoints) {
      if (waypoint.position.latitude == position.latitude &&
          waypoint.position.longitude == position.longitude) {
        return waypoint;
      }
    }
    return null;
  }
}
