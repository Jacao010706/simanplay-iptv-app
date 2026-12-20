import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_config.dart';
import '../core/conta.dart';
import '../models/app_session.dart';
import '../models/movie.dart';
import '../models/series.dart';

/// Favoritos guardados no aparelho (SharedPreferences).
///
/// - Canais: lista de ids em `sp_favs`, a mesma que a tela TV ao Vivo sempre usou.
/// - Filmes e séries: dados para montar a capa, por conta (ver [chaveDaConta]). O endereço do
///   vídeo não é salvo, porque tem a senha: é refeito com a sessão atual.
class Favoritos {
  Favoritos._();

  static const _kCanais = 'sp_favs';

  /// Muda a cada favorito adicionado ou removido: as telas abertas recarregam.
  static final ValueNotifier<int> mudou = ValueNotifier<int>(0);

  /// Só para testes: força o tema.
  @visibleForTesting
  static int? debugTema;

  /// Os botões novos de favorito só aparecem onde existe o card "Favoritos" funcionando
  /// (tema 1). Nos outros temas nada muda de aparência.
  static bool get botoesVisiveis => !const {2, 3, 4, 5, 6}.contains(debugTema ?? AppConfig.appTheme);

  // ── Canais ────────────────────────────────────────────────────────────────

  static Future<Set<String>> canais() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_kCanais) ?? const <String>[]).toSet();
  }

  /// Adiciona ou remove o canal. Devolve true se ele ficou favorito.
  static Future<bool> alternarCanal(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final ids = (prefs.getStringList(_kCanais) ?? const <String>[]).toSet();
    final ficou = ids.add(id);
    if (!ficou) ids.remove(id);
    await prefs.setStringList(_kCanais, ids.toList());
    mudou.value++;
    return ficou;
  }

  // ── Filmes e séries ───────────────────────────────────────────────────────

  static Future<List<Movie>> filmes(AppSession s) async => [
        for (final j in await _ler(_kFilmes(s)))
          Movie.fromXtream(
            json: j,
            host: s.effectiveXtreamHost ?? '',
            username: s.effectiveXtreamUsername ?? '',
            password: s.effectiveXtreamPassword ?? '',
            categoryName: '',
          ),
      ];

  static Future<List<Series>> series(AppSession s) async =>
      [for (final j in await _ler(_kSeries(s))) Series.fromXtream(json: j, categoryName: '')];

  static Future<bool> ehFilme(AppSession s, String id) async =>
      (await _ler(_kFilmes(s))).any((j) => j['stream_id'] == id);

  static Future<bool> ehSerie(AppSession s, String id) async =>
      (await _ler(_kSeries(s))).any((j) => j['series_id'] == id);

  static Future<bool> alternarFilme(AppSession s, Movie m) => _alternar(_kFilmes(s), 'stream_id', {
        'stream_id': m.id,
        'name': m.name,
        'stream_icon': m.posterUrl,
        'category_id': m.categoryId,
        'rating': m.rating,
        'container_extension': m.extension,
      });

  static Future<bool> alternarSerie(AppSession s, Series x) => _alternar(_kSeries(s), 'series_id', {
        'series_id': x.id,
        'name': x.name,
        'cover': x.posterUrl,
        'category_id': x.categoryId,
        'plot': x.plot,
        'rating': x.rating,
        'releaseDate': x.releaseDate,
      });

  static String _kFilmes(AppSession s) => 'fav_filmes_${chaveDaConta(s)}';
  static String _kSeries(AppSession s) => 'fav_series_${chaveDaConta(s)}';

  static Future<List<Map<String, dynamic>>> _ler(String chave) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final lista = jsonDecode(prefs.getString(chave) ?? '[]') as List;
      return [for (final e in lista) Map<String, dynamic>.from(e as Map)];
    } catch (_) {
      return [];
    }
  }

  static Future<bool> _alternar(String chave, String campoId, Map<String, dynamic> item) async {
    final lista = await _ler(chave);
    final antes = lista.length;
    lista.removeWhere((j) => j[campoId] == item[campoId]);
    final ficou = lista.length == antes;
    if (ficou) lista.insert(0, item); // o mais recente primeiro
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(chave, jsonEncode(lista));
    mudou.value++;
    return ficou;
  }
}
