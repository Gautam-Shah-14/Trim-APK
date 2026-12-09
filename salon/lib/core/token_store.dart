import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class TokenStore {
  Future<String?> readAccess();
  Future<String?> readRefresh();
  Future<void> save({required String access, required String refresh});
  Future<void> clear();

  /// Remember the last active salon id across launches (non-sensitive).
  Future<String?> readSalonId();
  Future<void> saveSalonId(String? id);

  /// Cache the last successful session JSON so we can restore offline.
  Future<String?> readCachedSession();
  Future<void> saveCachedSession(String? json);
}

class MemoryTokenStore implements TokenStore {
  MemoryTokenStore({this.access, this.refresh});
  String? access, refresh, salonId, _cached;

  @override
  Future<void> clear() async {
    access = null;
    refresh = null;
  }

  @override
  Future<String?> readAccess() async => access;
  @override
  Future<String?> readRefresh() async => refresh;
  @override
  Future<String?> readSalonId() async => salonId;
  @override
  Future<void> save({required String access, required String refresh}) async {
    this.access = access;
    this.refresh = refresh;
  }

  @override
  Future<void> saveSalonId(String? id) async => salonId = id;
  @override
  Future<String?> readCachedSession() async => _cached;
  @override
  Future<void> saveCachedSession(String? json) async => _cached = json;
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? s]) : _s = s ?? const FlutterSecureStorage();
  final FlutterSecureStorage _s;

  @override
  Future<void> clear() async {
    await _s.delete(key: 'access');
    await _s.delete(key: 'refresh');
  }

  @override
  Future<String?> readAccess() => _s.read(key: 'access');
  @override
  Future<String?> readRefresh() => _s.read(key: 'refresh');
  @override
  Future<String?> readSalonId() => _s.read(key: 'salonId');
  @override
  Future<void> save({required String access, required String refresh}) async {
    await _s.write(key: 'access', value: access);
    await _s.write(key: 'refresh', value: refresh);
  }

  @override
  Future<void> saveSalonId(String? id) async {
    if (id == null) {
      await _s.delete(key: 'salonId');
    } else {
      await _s.write(key: 'salonId', value: id);
    }
  }

  @override
  Future<String?> readCachedSession() => _s.read(key: 'cachedSession');
  @override
  Future<void> saveCachedSession(String? json) async {
    if (json == null) {
      await _s.delete(key: 'cachedSession');
    } else {
      await _s.write(key: 'cachedSession', value: json);
    }
  }
}
