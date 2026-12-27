import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class SecurityService {
  SecurityService._();
  static final SecurityService instance = SecurityService._();

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(),
  );
  final LocalAuthentication _localAuth = LocalAuthentication();

  static const _dbKeyName = 'srm_db_encryption_key_v1';
  static const _pinHashKey = 'srm_pin_hash_v1';
  static const _pinSaltKey = 'srm_pin_salt_v1';
  static const _pinEnabledKey = 'srm_pin_enabled_v1';
  static const _biometricEnabledKey = 'srm_biometric_enabled_v1';
  static const _recoveryHashKey = 'srm_recovery_hash_v1';

  final Random _secureRandom = Random.secure();

  Future<String> getOrCreateDatabaseKey() async {
    final existing = await _storage.read(key: _dbKeyName);
    if (existing != null && existing.length >= 32) return existing;
    final bytes = List<int>.generate(32, (_) => _secureRandom.nextInt(256));
    final key = base64UrlEncode(bytes);
    await _storage.write(key: _dbKeyName, value: key);
    return key;
  }

  String _hashWithSalt(String secret, String salt) {
    final digest = sha256.convert(utf8.encode('$salt::$secret'));
    return digest.toString();
  }

  Future<bool> isPinEnabled() async {
    return (await _storage.read(key: _pinEnabledKey)) == 'true';
  }

  Future<bool> isBiometricEnabled() async {
    return (await _storage.read(key: _biometricEnabledKey)) == 'true';
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    await _storage.write(key: _biometricEnabledKey, value: enabled ? 'true' : 'false');
  }

  Future<bool> canUseBiometrics() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      return supported && canCheck;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateWithBiometrics({required String reason}) async {
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  /// Sets a 4-digit PIN and generates a new 8-character offline Recovery Code.
  /// Returns the plain recovery code once so the teacher can write it down.
  Future<String> setPinAndGenerateRecovery(String pin) async {
    final saltBytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    final salt = base64UrlEncode(saltBytes);
    final pinHash = _hashWithSalt(pin.trim(), salt);

    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final recoveryCode = List.generate(
      8,
      (_) => chars[_secureRandom.nextInt(chars.length)],
    ).join();
    final recoveryHash = _hashWithSalt(recoveryCode.toUpperCase(), salt);

    await _storage.write(key: _pinSaltKey, value: salt);
    await _storage.write(key: _pinHashKey, value: pinHash);
    await _storage.write(key: _recoveryHashKey, value: recoveryHash);
    await _storage.write(key: _pinEnabledKey, value: 'true');
    return recoveryCode;
  }

  Future<bool> verifyPin(String pin) async {
    final salt = await _storage.read(key: _pinSaltKey);
    final storedHash = await _storage.read(key: _pinHashKey);
    if (salt == null || storedHash == null) return false;
    return _hashWithSalt(pin.trim(), salt) == storedHash;
  }

  Future<bool> verifyRecoveryCode(String code) async {
    final salt = await _storage.read(key: _pinSaltKey);
    final storedHash = await _storage.read(key: _recoveryHashKey);
    if (salt == null || storedHash == null) return false;
    final cleaned = code.trim().toUpperCase().replaceAll('-', '').replaceAll(' ', '');
    return _hashWithSalt(cleaned, salt) == storedHash;
  }

  Future<void> disablePinLock() async {
    await _storage.write(key: _pinEnabledKey, value: 'false');
    await _storage.write(key: _biometricEnabledKey, value: 'false');
    await _storage.delete(key: _pinHashKey);
    await _storage.delete(key: _recoveryHashKey);
  }
}
