import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_config.dart';

/// Situação da licença de uso do app neste aparelho.
class LicenseState {
  final String deviceCode; // código interno (credencial do app no /check)
  final String mac; // ex.: 7A:3F:91:C2:0B:E4 — mostrado ao cliente
  final String deviceKey; // 6 dígitos: com o MAC, libera o cadastro de listas no site
  final String status; // trial | active | expired
  final bool allowed;
  final int daysLeft;
  final DateTime? until;
  final String payUrl;
  final String? plan; // último plano pago (null = nunca pagou)
  final bool offline; // resposta veio do cache (sem internet)

  const LicenseState({
    required this.deviceCode,
    this.mac = '',
    this.deviceKey = '',
    required this.status,
    required this.allowed,
    required this.daysLeft,
    required this.until,
    required this.payUrl,
    this.plan,
    this.offline = false,
  });

  factory LicenseState.fromJson(Map<String, dynamic> j, {bool offline = false}) {
    return LicenseState(
      deviceCode: (j['device_code'] ?? '').toString(),
      mac: (j['mac'] ?? '').toString(),
      deviceKey: (j['device_key'] ?? '').toString(),
      status: (j['status'] ?? 'expired').toString(),
      allowed: j['allowed'] == true,
      daysLeft: (j['days_left'] is int) ? j['days_left'] as int : int.tryParse('${j['days_left']}') ?? 0,
      until: j['until'] != null ? DateTime.tryParse(j['until'].toString()) : null,
      payUrl: (j['pay_url'] ?? '').toString(),
      plan: j['plan']?.toString(),
      offline: offline,
    );
  }

  bool get isTrial => status == 'trial';

  /// Identificação para mostrar ao cliente (MAC; código antigo se o servidor ainda não mandou).
  String get displayId => mac.isNotEmpty ? mac : deviceCode;
}

/// Teste grátis de 7 dias + planos pagos no site (PIX). O app só consulta o servidor.
class LicenseService {
  static const _kCode = 'license_device_code';
  static const _kCache = 'license_last_state';
  static const _kMigrar = 'license_migrar_pendente';
  static const _channel = MethodChannel('primetv/device');
  static const _timeout = Duration(seconds: 15);

  /// Última situação conhecida (a tela inicial usa o MAC e a chave daqui).
  static LicenseState? current;

  static String get _platform {
    if (kIsWeb) return 'web';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'macos';
    return 'outro';
  }

  static Future<String?> _hardwareId() async {
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      return await _channel.invokeMethod<String>('androidId');
    } catch (_) {
      return null;
    }
  }

  static Future<LicenseState> _post(String path, Map<String, dynamic> body) async {
    final res = await http
        .post(Uri.parse('${AppConfig.backendUrl}$path'),
            headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
        .timeout(_timeout);
    if (res.statusCode == 404) throw const _NotFound();
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    return LicenseState.fromJson(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
  }

  static Future<LicenseState> _register(SharedPreferences prefs) async {
    final st = await _post('/license/register', {
      'hw_id': await _hardwareId(),
      'platform': _platform,
      'app_version': AppConfig.appVersion,
    });
    await prefs.setString(_kCode, st.deviceCode);
    return st;
  }

  /// Aberto pelo app ponte: adota a licença dele (código + chave) e SUBSTITUI o código salvo.
  /// Os extras chegam uma vez só; ficam pendentes nas prefs apenas até o servidor responder.
  static Future<LicenseState?> _adotarDaPonte(SharedPreferences prefs) async {
    try {
      final extras = await _channel.invokeMethod<Map>('getMigrarExtras');
      final code = extras?['migrar_device_code']?.toString() ?? '';
      final key = extras?['migrar_device_key']?.toString() ?? '';
      if (code.isNotEmpty && key.isNotEmpty) {
        await prefs.setStringList(_kMigrar, [code, key]);
      }
    } catch (_) {}
    final pend = prefs.getStringList(_kMigrar);
    if (pend == null || pend.length != 2) return null;
    final http.Response res;
    try {
      res = await http
          .post(Uri.parse('${AppConfig.backendUrl}/license/adotar'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'device_code': pend[0],
                'device_key': pend[1],
                'hw_id': await _hardwareId(),
                'platform': _platform,
                'app_version': AppConfig.appVersion,
              }))
          .timeout(_timeout);
    } catch (_) {
      return null; // sem internet: tenta de novo na próxima abertura
    }
    if (res.statusCode == 429 || res.statusCode >= 500) return null;
    await prefs.remove(_kMigrar);
    if (res.statusCode != 200) return null; // 401/409: segue com a licença atual
    final st = LicenseState.fromJson(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
    await prefs.setString(_kCode, st.deviceCode);
    return st;
  }

  /// Consulta (ou cria) a licença deste aparelho.
  /// Sem internet, usa a última resposta salva enquanto ela ainda estiver válida.
  static Future<LicenseState> check() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      var st = await _adotarDaPonte(prefs);
      if (st == null) {
        final code = prefs.getString(_kCode);
        if (code == null || code.isEmpty) {
          st = await _register(prefs);
        } else {
          try {
            st = await _post('/license/check', {
              'device_code': code,
              'platform': _platform,
              'app_version': AppConfig.appVersion,
            });
          } on _NotFound {
            st = await _register(prefs);
          }
        }
      }
      await prefs.setString(_kCache, jsonEncode({
        'device_code': st.deviceCode,
        'mac': st.mac,
        'device_key': st.deviceKey,
        'status': st.status,
        'allowed': st.allowed,
        'days_left': st.daysLeft,
        'until': st.until?.toIso8601String(),
        'pay_url': st.payUrl,
        'plan': st.plan,
      }));
      return current = st;
    } catch (_) {
      return current = _fromCache(prefs);
    }
  }

  static LicenseState _fromCache(SharedPreferences prefs) {
    final raw = prefs.getString(_kCache);
    if (raw == null) {
      // Primeiro uso sem internet: deixa abrir (as listas também precisam de internet)
      return LicenseState(
        deviceCode: prefs.getString(_kCode) ?? '',
        status: 'trial',
        allowed: true,
        daysLeft: 0,
        until: null,
        payUrl: '',
        offline: true,
      );
    }
    final cached = LicenseState.fromJson(jsonDecode(raw) as Map<String, dynamic>, offline: true);
    final stillValid = cached.until != null && cached.until!.isAfter(DateTime.now().toUtc());
    return LicenseState(
      deviceCode: cached.deviceCode,
      mac: cached.mac,
      deviceKey: cached.deviceKey,
      status: stillValid ? cached.status : 'expired',
      allowed: cached.allowed && stillValid,
      daysLeft: cached.daysLeft,
      until: cached.until,
      payUrl: cached.payUrl,
      plan: cached.plan,
      offline: true,
    );
  }
}

class _NotFound implements Exception {
  const _NotFound();
}
