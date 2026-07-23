import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../constants/business_constants.dart';

/// Authentification locale par schéma, PIN et biométrie système.
///
/// Le PIN et le schéma ne sont jamais conservés en clair. Les anciennes
/// installations sont migrées automatiquement vers un hash salé lors de la
/// première authentification réussie. Le compteur d'échecs et le délai de
/// verrouillage sont persistants afin qu'un redémarrage de l'application ne
/// contourne pas la protection anti-bruteforce.
class AuthNotifier extends StateNotifier<bool> {
  AuthNotifier({
    FlutterSecureStorage storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
    ),
    LocalAuthentication? localAuthentication,
  })  : _storage = storage,
        _auth = localAuthentication ?? LocalAuthentication(),
        super(false);

  static const _pinKey = 'pin';
  static const _patternKey = 'pattern_lock';
  static const _setupKey = 'setup_done';
  static const _biometricEnabledKey = 'biometric_enabled';
  static const _attemptsKey = 'auth_failed_attempts';
  static const _lockedUntilKey = 'auth_locked_until';
  static const _hashIterations = 120000;

  final FlutterSecureStorage _storage;
  final LocalAuthentication _auth;
  int _tentatives = 0;
  DateTime? _lockedUntil;
  Future<bool>? _setupCompleteFuture;

  DateTime? get lockedUntil => _lockedUntil;
  bool get isLockedOut =>
      _lockedUntil != null && DateTime.now().isBefore(_lockedUntil!);

  Future<bool> isSetupComplete() => _setupCompleteFuture ??=
      _storage.read(key: _setupKey).then((value) => value == 'true');

  Future<void> markSetupComplete() async {
    await _storage.write(key: _setupKey, value: 'true');
    _setupCompleteFuture = Future<bool>.value(true);
  }

  Future<bool> hasPin() async => (await _storage.read(key: _pinKey)) != null;

  Future<void> setPin(String pin) async {
    final value = pin.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(value)) {
      throw const FormatException('Le PIN doit contenir exactement 4 chiffres.');
    }
    await _storage.write(key: _pinKey, value: _hashSecret(value));
    await _effacerEchecs();
  }

  Future<bool> hasPattern() async =>
      (await _storage.read(key: _patternKey)) != null;

  Future<void> setPattern(List<int> nodes) async {
    if (nodes.length < 4 || nodes.toSet().length != nodes.length) {
      throw const FormatException(
        'Le schéma doit contenir au moins 4 nœuds distincts.',
      );
    }
    await _storage.write(
      key: _patternKey,
      value: _hashSecret(_encodePattern(nodes)),
    );
    await _effacerEchecs();
  }

  Future<void> setPatternFromString(String pattern) async {
    final nodes = _decodePattern(pattern);
    await setPattern(nodes);
  }

  Future<bool> verifyPin(String pin) async {
    await _chargerEtatVerrouillage();
    if (isLockedOut) return false;
    final candidate = pin.trim();
    final stored = await _storage.read(key: _pinKey);
    if (stored == null) return false;
    final ok = _verifySecret(stored, candidate);
    if (ok && !_isHashV2(stored)) {
      await _storage.write(key: _pinKey, value: _hashSecret(candidate));
    }
    return _finaliserTentative(ok);
  }

  Future<bool> verifyPattern(List<int> nodes) async {
    await _chargerEtatVerrouillage();
    if (isLockedOut || nodes.length < 4) return false;
    final stored = await _storage.read(key: _patternKey);
    if (stored == null) return false;
    final candidate = _encodePattern(nodes);
    final ok = _verifySecret(stored, candidate);
    if (ok && !_isHashV2(stored)) {
      await _storage.write(
        key: _patternKey,
        value: _hashSecret(candidate),
      );
    }
    return _finaliserTentative(ok);
  }

  Future<void> completeSetup({
    required String pin,
    required List<int> pattern,
    bool biometricEnabled = true,
  }) async {
    await setPin(pin);
    await setPattern(pattern);
    await setBiometricEnabled(biometricEnabled);
    await markSetupComplete();
    state = true;
  }

  Future<void> _chargerEtatVerrouillage() async {
    final attempts = await _storage.read(key: _attemptsKey);
    _tentatives = int.tryParse(attempts ?? '') ?? 0;
    final rawUntil = await _storage.read(key: _lockedUntilKey);
    final milliseconds = int.tryParse(rawUntil ?? '');
    _lockedUntil = milliseconds == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(milliseconds);
    if (_lockedUntil != null && !isLockedOut) {
      await _effacerEchecs();
    }
  }

  Future<void> _effacerEchecs() async {
    _tentatives = 0;
    _lockedUntil = null;
    await _storage.delete(key: _attemptsKey);
    await _storage.delete(key: _lockedUntilKey);
  }

  Future<bool> _finaliserTentative(bool ok) async {
    if (ok) {
      await _effacerEchecs();
      state = true;
      return true;
    }
    _tentatives++;
    if (_tentatives >= BusinessConstants.maxTentativesPin) {
      _lockedUntil = DateTime.now().add(
        const Duration(
          seconds: BusinessConstants.dureeVerrouillageSecondes,
        ),
      );
      _tentatives = 0;
      await _storage.write(
        key: _lockedUntilKey,
        value: '${_lockedUntil!.millisecondsSinceEpoch}',
      );
      await _storage.delete(key: _attemptsKey);
    } else {
      await _storage.write(key: _attemptsKey, value: '$_tentatives');
    }
    return false;
  }

  bool _isHashV2(String value) => value.startsWith(r'v2$');

  String _hashSecret(String secret) {
    final random = Random.secure();
    final saltBytes = List<int>.generate(24, (_) => random.nextInt(256));
    final salt = base64UrlEncode(saltBytes);
    var digest = sha256.convert(utf8.encode('$salt:$secret')).bytes;
    for (var i = 1; i < _hashIterations; i++) {
      digest = sha256.convert(<int>[...digest, ...saltBytes]).bytes;
    }
    return 'v2\$$_hashIterations\$$salt\$${base64UrlEncode(digest)}';
  }

  bool _verifySecret(String stored, String candidate) {
    if (!_isHashV2(stored)) {
      // Compatibilité temporaire avec les versions qui stockaient les
      // secrets en clair dans le coffre sécurisé.
      return _constantTimeEquals(stored, candidate);
    }
    final parts = stored.split(r'$');
    if (parts.length != 4) return false;
    final iterations = int.tryParse(parts[1]);
    if (iterations == null || iterations < 1 || iterations > 200000) {
      return false;
    }
    try {
      final saltBytes = base64Url.decode(parts[2]);
      var digest = sha256
          .convert(utf8.encode('${parts[2]}:$candidate'))
          .bytes;
      for (var i = 1; i < iterations; i++) {
        digest = sha256.convert(<int>[...digest, ...saltBytes]).bytes;
      }
      return _constantTimeEquals(base64UrlEncode(digest), parts[3]);
    } catch (_) {
      return false;
    }
  }

  bool _constantTimeEquals(String left, String right) {
    final a = utf8.encode(left);
    final b = utf8.encode(right);
    var difference = a.length ^ b.length;
    final length = max(a.length, b.length);
    for (var i = 0; i < length; i++) {
      final av = i < a.length ? a[i] : 0;
      final bv = i < b.length ? b[i] : 0;
      difference |= av ^ bv;
    }
    return difference == 0;
  }

  Future<List<BiometricType>> biometriesDisponibles() async {
    try {
      if (!await _auth.isDeviceSupported() ||
          !await _auth.canCheckBiometrics) {
        return const [];
      }
      return _auth.getAvailableBiometrics();
    } catch (error, stackTrace) {
      developer.log(
        'Impossible de lire les capacités biométriques',
        name: 'coldroom.auth',
        error: error,
        stackTrace: stackTrace,
      );
      return const [];
    }
  }

  Future<bool> isBiometricSupported() async =>
      (await biometriesDisponibles()).isNotEmpty;

  Future<bool> isFaceRecognitionSupported() async {
    final biometrics = await biometriesDisponibles();
    return biometrics.contains(BiometricType.face) ||
        biometrics.contains(BiometricType.strong);
  }

  Future<void> setBiometricEnabled(bool enabled) => _storage.write(
        key: _biometricEnabledKey,
        value: enabled ? 'true' : 'false',
      );

  Future<bool> isBiometricEnabled() async =>
      (await _storage.read(key: _biometricEnabledKey)) != 'false';

  Future<bool> faceRecognition({
    String reason = 'Déverrouiller ColdRoom ERP avec le visage',
  }) async {
    if (!await isFaceRecognitionSupported()) return false;
    return biometric(reason: reason);
  }

  Future<bool> biometric({
    String reason = 'Déverrouiller ColdRoom ERP',
  }) async {
    try {
      if (!await isBiometricEnabled() ||
          (await biometriesDisponibles()).isEmpty) {
        return false;
      }
      final ok = await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: true,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
      if (ok) state = true;
      return ok;
    } catch (error, stackTrace) {
      developer.log(
        'Échec de l’authentification biométrique',
        name: 'coldroom.auth',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  Future<bool> stopAuthentication() => _auth.stopAuthentication();

  Future<void> logout() async {
    state = false;
  }

  String _encodePattern(List<int> nodes) => nodes.join('-');

  List<int> _decodePattern(String pattern) => pattern
      .split('-')
      .map((value) => int.tryParse(value.trim()))
      .whereType<int>()
      .toList(growable: false);
}

final authProvider = StateNotifierProvider<AuthNotifier, bool>(
  (ref) => AuthNotifier(),
);
