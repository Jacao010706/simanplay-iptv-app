import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/m3u_service.dart';
import '../models/app_session.dart';
import '../models/channel.dart';
import '../models/movie.dart';
import '../models/series.dart';
import '../services/favoritos_service.dart';
import '../services/xtream_service.dart';
import '../widgets/banner_background.dart';
import '../widgets/grade_capas.dart';
import '../widgets/tv_focus.dart';
import 'live_tv_screen.dart';
import 'movies_screen.dart';
import 'series_detail_screen.dart';

enum _Tipo {
  todos('Todos', Icons.favorite),
  canais('Canais', Icons.live_tv),
  filmes('Filmes', Icons.movie),
  series('Séries', Icons.video_library);

  const _Tipo(this.nome, this.icone);
  final String nome;
  final IconData icone;
}

class _Item {
  const _Item({required this.tipo, required this.id, required this.nome, required this.capa, required this.abrir});
  final _Tipo tipo;
  final String id;
  final String nome;
  final String? capa;
  final Future<void> Function() abrir;
}

/// Favoritos: canais, filmes e séries na mesma grade, com filtro por tipo em cima.
/// OK abre a mesma janela de detalhes das outras telas (onde dá para assistir ou remover).
class FavoritosScreen extends StatefulWidget {
  final AppSession session;

  /// Só para testes: canais da lista, no lugar de acessar a rede.
  @visibleForTesting
  final Future<List<Channel>> Function()? debugCanais;

  const FavoritosScreen({super.key, required this.session, this.debugCanais});

  @override
  State<FavoritosScreen> createState() => _FavoritosScreenState();
}

class _FavoritosScreenState extends State<FavoritosScreen> {
  _Tipo _filtro = _Tipo.todos;
  bool _loading = true;
  bool _erroCanais = false;
  bool _carregandoCanais = false;
  List<Channel>? _lista; // todos os canais da lista (baixada só se houver canal favorito)
  Set<String> _idsCanais = const {};
  List<Movie> _filmes = const [];
  List<Series> _series = const [];
  final _focoFiltro = FocusNode(debugLabel: 'favoritos-filtro');

  @override
  void initState() {
    super.initState();
    Favoritos.mudou.addListener(_carregar);
    _carregar();
  }

  @override
  void dispose() {
    Favoritos.mudou.removeListener(_carregar);
    _focoFiltro.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    final ids = await Favoritos.canais();
    final filmes = await Favoritos.filmes(widget.session);
    final series = await Favoritos.series(widget.session);
    if (!mounted) return;
    setState(() {
      _idsCanais = ids;
      _filmes = filmes;
      _series = series;
      _loading = false;
    });
    if (ids.isNotEmpty && _lista == null) _carregarCanais();
  }

  // O favorito do canal guarda só o id: nome, logo e endereço vêm da lista atual.
  Future<void> _carregarCanais() async {
    if (_carregandoCanais) return;
    setState(() {
      _carregandoCanais = true;
      _erroCanais = false;
    });
    try {
      final lista = await (widget.debugCanais ?? _baixarCanais)();
      if (mounted) setState(() => _lista = lista);
    } catch (_) {
      if (mounted) setState(() => _erroCanais = true);
    } finally {
      if (mounted) setState(() => _carregandoCanais = false);
    }
  }

  // Mesma origem da tela TV ao Vivo, para os ids baterem
  Future<List<Channel>> _baixarCanais() {
    final s = widget.session;
    if (s.isXtream) {
      return XtreamService(
        host: s.xtreamHost!,
        username: s.effectiveXtreamUsername!,
        password: s.effectiveXtreamPassword!,
      ).getAllLiveStreams();
    }
    return M3uService().fetchAndParse(s.primaryM3uUrl ?? '');
  }

  List<_Item> _itens(_Tipo filtro) {
    bool quer(_Tipo t) => filtro == _Tipo.todos || filtro == t;
    return [
      if (quer(_Tipo.canais))
        for (final c in _lista ?? const <Channel>[])
          if (_idsCanais.contains(c.id))
            _Item(
                tipo: _Tipo.canais,
                id: c.id,
                nome: c.name,
                capa: c.logoUrl,
                abrir: () => abrirDetalheCanal(context, channel: c, session: widget.session, isFav: true)),
      if (quer(_Tipo.filmes))
        for (final m in _filmes)
          _Item(
              tipo: _Tipo.filmes,
              id: m.id,
              nome: m.name,
              capa: m.posterUrl,
              abrir: () => abrirDetalheFilme(context, movie: m, session: widget.session)),
      if (quer(_Tipo.series))
        for (final s in _series)
          _Item(
              tipo: _Tipo.series,
              id: s.id,
              nome: s.name,
              capa: s.posterUrl,
              abrir: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => SeriesDetailScreen(session: widget.session, series: s)))),
    ];
  }

  Future<void> _abrir(_Item item) async {
    final antes = _itens(_filtro).length;
    await item.abrir();
    // Item removido na janela: o foco dele sumiu junto, então volta para os filtros
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
      if (_itens(_filtro).length < antes) _focoFiltro.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    const primary = Color(AppConfig.primaryColor);
    return Scaffold(
      backgroundColor: const Color(AppConfig.backgroundColor),
      appBar: AppBar(
        backgroundColor: const Color(AppConfig.surfaceColor),
        elevation: 0,
        foregroundColor: Colors.white,
        title: const Row(children: [
          Icon(Icons.favorite, color: Color(0xFFff6b6b), size: 22),
          SizedBox(width: 8),
          Text('Favoritos', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
        ]),
      ),
      body: BannerBackground(
        child: _loading ? const Center(child: CircularProgressIndicator(color: primary)) : _corpo(primary),
      ),
    );
  }

  Widget _corpo(Color primary) {
    final itens = _itens(_filtro);
    final mostraCanais = _filtro == _Tipo.todos || _filtro == _Tipo.canais;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Row(children: [for (final t in _Tipo.values) _chip(t, primary)]),
      ),
      if (mostraCanais && _carregandoCanais)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text('Carregando canais...', style: TextStyle(color: Colors.white54)),
        ),
      if (mostraCanais && _erroCanais)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: TextButton.icon(
            onPressed: _carregarCanais,
            icon: const Icon(Icons.refresh, color: Colors.white70),
            label: const Text('Não foi possível carregar os canais. Tentar novamente',
                style: TextStyle(color: Colors.white70)),
          ),
        ),
      Expanded(
        child: itens.isEmpty
            ? (mostraCanais && (_carregandoCanais || _erroCanais) ? const SizedBox() : _vazio())
            : GradeCapas(itemCount: itens.length, itemBuilder: (_, i) => _capa(itens[i], primary)),
      ),
    ]);
  }

  Widget _vazio() => const Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.star_border, color: Colors.white24, size: 48),
            SizedBox(height: 12),
            Text('Nenhum favorito aqui ainda.\nAbra um canal, filme ou série e aperte a estrela ☆ para salvar.',
                style: TextStyle(color: Colors.white54), textAlign: TextAlign.center),
          ]),
        ),
      );

  Widget _chip(_Tipo t, Color primary) {
    final sel = t == _filtro;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: TvTap(
        key: ValueKey('filtro-${t.name}'),
        // Sem nenhum favorito, o foco do controle remoto começa aqui
        autofocus: t == _Tipo.todos,
        focusNode: t == _Tipo.todos ? _focoFiltro : null,
        onTap: () => setState(() => _filtro = t),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: sel ? primary : const Color(0xFF1a1625),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: sel ? primary : const Color(0xFF2a2538)),
          ),
          child: Text(t.nome,
              style: TextStyle(
                  color: sel ? Colors.white : Colors.white54,
                  fontSize: 12,
                  fontWeight: sel ? FontWeight.w600 : FontWeight.normal)),
        ),
      ),
    );
  }

  Widget _capa(_Item item, Color primary) {
    final vazia = Center(child: Icon(item.tipo.icone, color: primary.withValues(alpha: 0.4), size: 32));
    final capa = item.capa ?? '';
    return TvTap(
      key: ValueKey('fav-${item.tipo.name}-${item.id}'),
      onTap: () => _abrir(item),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Stack(fit: StackFit.expand, children: [
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: const Color(0xFF1a1625), borderRadius: BorderRadius.circular(8)),
              child: capa.isEmpty
                  ? vazia
                  : Image.network(capa,
                      // Logo de canal é quadrado: aparece inteiro
                      fit: item.tipo == _Tipo.canais ? BoxFit.contain : BoxFit.cover,
                      errorBuilder: (_, __, ___) => vazia),
            ),
            Positioned(
              top: 4,
              left: 4,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(4)),
                child: Icon(item.tipo.icone, color: Colors.white70, size: 12),
              ),
            ),
          ]),
        ),
        GradeCapas.titulo(item.nome),
      ]),
    );
  }
}
