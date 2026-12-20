import '../models/app_session.dart';

/// Identifica a lista/usuário logado nas chaves do SharedPreferences, para não misturar
/// contas no mesmo aparelho. Servidor + usuário; a senha nunca entra na chave.
String chaveDaConta(AppSession s) {
  final host = s.effectiveXtreamHost;
  final user = s.effectiveXtreamUsername;
  if (host != null && user != null) {
    return '${host.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '')}|$user';
  }
  // Lista M3U sem usuário no endereço: o link pode ter um token, então vai só o resumo dele.
  return 'm3u|${_resumo(s.primaryM3uUrl ?? '')}';
}

/// FNV-1a de 32 bits (estável entre execuções, ao contrário de String.hashCode).
String _resumo(String texto) {
  var h = 0x811c9dc5;
  for (final c in texto.codeUnits) {
    h ^= c;
    h = (h + (h << 1) + (h << 4) + (h << 7) + (h << 8) + (h << 24)) & 0xffffffff;
  }
  return h.toRadixString(16);
}
