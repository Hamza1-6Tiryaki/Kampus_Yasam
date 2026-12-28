import 'dart:async';

import '../contracts/contracts.dart';

/// Bu telefondaki kullanıcı ve rolü. Sunucu varsa rol hesaptan gelir.
class LocalSession implements SessionService {
  LocalSession({required this.userId, UserRole role = UserRole.student})
    : _role = role;

  @override
  final String userId;
  UserRole _role;
  final _changes = StreamController<UserRole>.broadcast(sync: true);

  @override
  Stream<UserRole> watchRole() => Stream.multi((out) {
    out.add(_role);
    final sub = _changes.stream.listen(out.add, onDone: out.close);
    out.onCancel = () {
      sub.cancel();
    };
  });

  void setRole(UserRole role) {
    if (role == _role || _changes.isClosed) return;
    _changes.add(_role = role);
  }

  void dispose() => _changes.close();
}
