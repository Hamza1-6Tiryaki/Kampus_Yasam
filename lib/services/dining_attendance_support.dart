/// Yemekhane israf önleme ("Bugün yemekhaneye gideceğim") sayacı arayüzü.
/// Hem yerel [CampusPlaceRepository] hem sunuculu [LivePlaceRepository] uygular.
abstract interface class DiningAttendanceSupport {
  /// Bugün (UTC) ilgili yemekhaneye gideceğini bildiren tekil öğrenci sayısı.
  Stream<int> watchDiningAttendance(String placeId);

  /// Mevcut kullanıcı bugün bu yemekhane için bildirim yaptı mı?
  bool hasMarkedDiningAttendance(String placeId);

  /// Kullanıcının bugünkü katılımını kaydeder ve güncel sayıyı döner.
  Future<int> markDiningAttendance(String placeId);
}
