import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Notifications locales. Aucune demande de permission n'est déclenchée
/// automatiquement : l'utilisateur doit l'autoriser explicitement dans les
/// paramètres. Les conseils importants restent disponibles dans l'interface.
class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static const _permissionKey = 'notification_permission_granted';
  static bool _initialized = false;

  static Future<void> init() async {
    try {
      const android = AndroidInitializationSettings('@drawable/ic_launcher');
      const darwin = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(const InitializationSettings(android: android, iOS: darwin));
      _initialized = true;
    } catch (error) {
      _initialized = false;
      debugPrint('Notification initialization skipped: $error');
    }
  }

  static Future<bool> permissionGranted() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_permissionKey) ?? false;
  }

  /// Active ou désactive les notifications émises par l'application. Désactiver
  /// ce réglage ne modifie pas l'autorisation du téléphone, mais ColdRoom
  /// cesse immédiatement d'envoyer des notifications système.
  static Future<void> setEnabled(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_permissionKey, enabled);
  }

  /// Seul point de l'application autorisé à demander la permission système.
  static Future<bool> requestPermission() async {
    if (!_initialized) await init();
    if (!_initialized) return false;
    var granted = true;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final plugin = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      granted = await plugin?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      final plugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      granted = await plugin?.requestNotificationsPermission() ?? true;
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_permissionKey, granted);
    return granted;
  }

  static Future<void> show(int id, String title, String body) async {
    if (!_initialized) await init();
    if (!_initialized || !await permissionGranted()) return;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'coldroom_advice',
        'Conseils et alertes métier',
        channelDescription: 'Alertes de stock, records et conseils liés aux ventes.',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    await _plugin.show(id, title, body, details);
  }

  static Future<void> alerteStock(String produitNom) =>
      show(produitNom.hashCode, 'Stock critique', '$produitNom est sous le seuil d’alerte.');

  static Future<void> alertePeremption(String produitNom, DateTime exp) =>
      show(produitNom.hashCode ^ exp.millisecondsSinceEpoch, 'Alerte péremption', '$produitNom expire le ${exp.day}/${exp.month}/${exp.year}.');

  static Future<void> notifyLowStock(String produitNom, double stockActuel) =>
      show(produitNom.hashCode, 'Stock critique', '$produitNom : ${stockActuel.toStringAsFixed(1)} kg restant(s).');

  static Future<void> notifyExpirationSoon(String produitNom, DateTime datePeremption) =>
      alertePeremption(produitNom, datePeremption);

  static Future<void> planifierResumeMatin() async {
    // Désactivé volontairement : le conseil quotidien est produit à partir des
    // données réelles lors de l'ouverture de l'application, sans réveil inutile
    // ni demande automatique de permission.
  }

  static Future<void> scheduleDaily7AM() => planifierResumeMatin();
}
