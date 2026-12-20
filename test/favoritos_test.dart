// Favoritos: adicionar/remover, card da tela inicial (tema 1), lista com o controle remoto
// e nenhum botão novo nos outros temas.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simanplay_iptv/core/modo_tv.dart';
import 'package:simanplay_iptv/models/app_session.dart';
import 'package:simanplay_iptv/models/channel.dart';
import 'package:simanplay_iptv/models/movie.dart';
import 'package:simanplay_iptv/models/series.dart';
import 'package:simanplay_iptv/screens/favoritos_screen.dart';
import 'package:simanplay_iptv/screens/home_screen_v2.dart';
import 'package:simanplay_iptv/screens/movies_screen.dart';
import 'package:simanplay_iptv/screens/series_detail_screen.dart';
import 'package:simanplay_iptv/services/favoritos_service.dart';
import 'package:simanplay_iptv/services/posicao_service.dart';
import 'package:simanplay_iptv/widgets/player_controls.dart';
import 'package:simanplay_iptv/widgets/tv_focus.dart';

AppSession _sessao(String u) => AppSession.xtream(host: 'http://h', username: u, password: 'segredo');
final _ana = _sessao('ana');

final _filme = Movie(
    id: '7',
    name: 'Filme Sete',
    streamUrl: 'http://h/movie/ana/segredo/7.mkv',
    categoryId: '1',
    categoryName: '',
    extension: 'mkv');
final _serie = Series(id: '9', name: 'Série Nove', categoryId: '1', categoryName: '');
final _canal = Channel(id: '5', name: 'Canal Cinco', streamUrl: 'http://h/live/5', categoryId: '1', categoryName: '');

Future<void> _montar(WidgetTester tester, Widget tela) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(1920, 1080);
  ModoTv.tv = true;
  addTearDown(tester.view.reset);
  addTearDown(() => ModoTv.tv = false);
  await tester.pumpWidget(MaterialApp(
    shortcuts: appShortcuts,
    builder: (c, child) => FocusRing(child: child!),
    home: tela,
  ));
  await _espera(tester);
}

Future<void> _espera(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _tecla(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await _espera(tester);
}

Object? _chaveFocada() {
  final k = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<TvTap>()?.key;
  return k is ValueKey ? k.value : null;
}

bool _focado(Finder f) => f.evaluate().any((e) => Focus.of(_dentro(e)).hasPrimaryFocus);

// Elemento dentro do botão (o Focus do botão fica abaixo da chave)
BuildContext _dentro(Element e) {
  Element alvo = e;
  void desce(Element x) {
    alvo = x;
    x.visitChildren(desce);
  }

  e.visitChildren(desce);
  return alvo;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Favoritos.debugTema = 1;
  });
  tearDown(() => Favoritos.debugTema = null);

  group('guardar', () {
    test('canal: adiciona e remove na mesma chave que a TV ao Vivo já usava', () async {
      SharedPreferences.setMockInitialValues({
        'sp_favs': ['1']
      });
      expect(await Favoritos.alternarCanal('5'), isTrue);
      expect(await Favoritos.canais(), {'1', '5'});
      expect(await Favoritos.alternarCanal('1'), isFalse);
      expect((await SharedPreferences.getInstance()).getStringList('sp_favs'), ['5']);
    });

    test('filme: adiciona, lê com o endereço da sessão e remove', () async {
      expect(await Favoritos.alternarFilme(_ana, _filme), isTrue);
      expect(await Favoritos.ehFilme(_ana, '7'), isTrue);
      final m = (await Favoritos.filmes(_ana)).single;
      expect(m.name, 'Filme Sete');
      expect(m.streamUrl, _filme.streamUrl);
      expect(await Favoritos.alternarFilme(_ana, _filme), isFalse);
      expect(await Favoritos.filmes(_ana), isEmpty);
    });

    test('série: adiciona e remove', () async {
      expect(await Favoritos.alternarSerie(_ana, _serie), isTrue);
      expect((await Favoritos.series(_ana)).single.name, 'Série Nove');
      expect(await Favoritos.alternarSerie(_ana, _serie), isFalse);
      expect(await Favoritos.ehSerie(_ana, '9'), isFalse);
    });

    test('filmes e séries são por conta, e a senha não é salva', () async {
      await Favoritos.alternarFilme(_ana, _filme);
      expect(await Favoritos.filmes(_sessao('bia')), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        expect('$k ${prefs.get(k)}', isNot(contains('segredo')));
      }
    });
  });

  testWidgets('tema 1: OK no card Favoritos abre a tela; voltar devolve o foco ao card', (tester) async {
    await _montar(tester, const HomeScreen(session: AppSession(type: SessionType.simanplay), debugTheme: 1));
    final icone = find.byIcon(Icons.favorite);
    Focus.of(tester.element(icone)).requestFocus();
    await tester.pump();
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(find.byType(FavoritosScreen), findsOneWidget);
    expect(_chaveFocada(), 'filtro-todos', reason: 'a tela precisa abrir com foco visível');
    expect(find.textContaining('Nenhum favorito aqui ainda'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _espera(tester);
    expect(find.byType(FavoritosScreen), findsNothing);
    expect(Focus.of(tester.element(icone)).hasPrimaryFocus, isTrue);
  });

  testWidgets('tema 2: a tela inicial não tem card Favoritos', (tester) async {
    await _montar(tester, const HomeScreen(session: AppSession(type: SessionType.simanplay), debugTheme: 2));
    expect(find.text('Favoritos'), findsNothing);
    expect(find.byIcon(Icons.favorite), findsNothing);
  });

  testWidgets('lista: canais, filmes e séries; setas, filtro e remover só com o controle', (tester) async {
    await Favoritos.alternarCanal('5');
    await Favoritos.alternarCanal('nao-existe-mais');
    await Favoritos.alternarFilme(_ana, _filme);
    await Favoritos.alternarSerie(_ana, _serie);
    await _montar(tester, FavoritosScreen(session: _ana, debugCanais: () async => [_canal]));
    for (final n in ['Canal Cinco', 'Filme Sete', 'Série Nove']) {
      expect(find.text(n), findsOneWidget);
    }
    await _tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(_chaveFocada(), 'fav-canais-5');
    expect(find.byKey(FocusRing.ringKey), findsOneWidget);
    await _tecla(tester, LogicalKeyboardKey.arrowRight);
    expect(_chaveFocada(), 'fav-filmes-7');

    // Detalhe do filme: direita vai de Assistir para Remover
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(find.byKey(const Key('detalhe_filme')), findsOneWidget);
    expect(find.text('Remover'), findsOneWidget);
    await _tecla(tester, LogicalKeyboardKey.arrowRight);
    expect(_focado(find.byKey(const Key('botao_favorito'))), isTrue);
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('Favoritar'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _espera(tester);
    expect(find.text('Filme Sete'), findsNothing);
    expect(_chaveFocada(), 'filtro-todos', reason: 'sem foco depois de remover');

    // Filtro Séries
    for (var i = 0; i < 3; i++) {
      await _tecla(tester, LogicalKeyboardKey.arrowRight);
    }
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('Canal Cinco'), findsNothing);
    expect(find.text('Série Nove'), findsOneWidget);
  });

  testWidgets('lista: falha ao baixar os canais não esconde os filmes e dá para tentar de novo', (tester) async {
    await Favoritos.alternarCanal('5');
    await Favoritos.alternarFilme(_ana, _filme);
    var falha = true;
    await _montar(
        tester, FavoritosScreen(session: _ana, debugCanais: () async => falha ? throw Exception('rede') : [_canal]));
    expect(find.text('Filme Sete'), findsOneWidget);
    falha = false;
    await tester.tap(find.textContaining('Tentar novamente'));
    await _espera(tester);
    expect(find.text('Canal Cinco'), findsOneWidget);
  });

  final infoSerie = {
    'episodes': {
      '1': [
        {'id': 'e1', 'episode_num': 1, 'title': 'Piloto'},
      ],
    },
  };

  testWidgets('série: da temporada, seta para cima chega no botão e OK favorita', (tester) async {
    await _montar(tester, SeriesDetailScreen(session: _ana, series: _serie, debugSeriesInfo: infoSerie));
    expect(_chaveFocada(), 'season-1');
    await _tecla(tester, LogicalKeyboardKey.arrowUp);
    expect(_focado(find.byKey(const Key('botao_favorito'))), isTrue);
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(await Favoritos.ehSerie(_ana, '9'), isTrue);
    expect(find.text('Remover'), findsOneWidget);
  });

  testWidgets('episódio com posição salva pergunta antes; voltar fica na série', (tester) async {
    await PosicaoService.gravar(
        PosicaoService.chaveEpisodio(_ana, 'e1'), const Duration(minutes: 5), const Duration(minutes: 40));
    await _montar(tester, SeriesDetailScreen(session: _ana, series: _serie, debugSeriesInfo: infoSerie));
    await _tecla(tester, LogicalKeyboardKey.arrowDown);
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(find.text('Continuar de onde parou (00:05:00)'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _espera(tester);
    expect(find.byType(SeriesDetailScreen), findsOneWidget);
    expect(_chaveFocada(), 'episode-1-e1');
  });

  testWidgets('filme com posição salva pergunta antes; voltar fica nos detalhes', (tester) async {
    await PosicaoService.gravar(
        PosicaoService.chaveFilme(_ana, '7'), const Duration(hours: 1), const Duration(hours: 2));
    await _montar(
        tester,
        Builder(
            builder: (c) => TvTap(
                autofocus: true,
                onTap: () => abrirDetalheFilme(c, movie: _filme, session: _ana),
                child: const Text('abrir'))));
    await _tecla(tester, LogicalKeyboardKey.select);
    await _tecla(tester, LogicalKeyboardKey.select); // Assistir já tem o foco
    expect(find.text('Continuar de onde parou (01:00:00)'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _espera(tester);
    expect(find.byKey(const Key('detalhe_filme')), findsOneWidget);
  });

  testWidgets('tema 2: detalhes de filme e série sem botão novo', (tester) async {
    Favoritos.debugTema = 2;
    await _montar(tester, SeriesDetailScreen(session: _ana, series: _serie, debugSeriesInfo: infoSerie));
    expect(find.byKey(const Key('botao_favorito')), findsNothing);
    await _montar(
        tester,
        Builder(
            builder: (c) => TextButton(
                onPressed: () => abrirDetalheFilme(c, movie: _filme, session: _ana), child: const Text('abrir'))));
    await tester.tap(find.text('abrir'));
    await _espera(tester);
    expect(find.byKey(const Key('detalhe_filme_assistir')), findsOneWidget);
    expect(find.byKey(const Key('botao_favorito')), findsNothing);
  });

  testWidgets('player do canal: setas chegam na estrela e OK alterna', (tester) async {
    var fav = false;
    await _montar(
        tester,
        StatefulBuilder(
            builder: (_, set) => PlayerRemoteControls(
                  title: 'Canal',
                  paused: false,
                  onPlayPause: () {},
                  onBack: () {},
                  onRecord: () {},
                  onFavorite: () => set(() => fav = !fav),
                  favorite: fav,
                  child: const ColoredBox(color: Colors.black),
                )));
    for (final k in [LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowRight]) {
      await _tecla(tester, k);
    }
    expect(tester.state<PlayerRemoteControlsState>(find.byType(PlayerRemoteControls)).selectedButton, 'fav');
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(fav, isTrue);
    expect(find.byIcon(Icons.star), findsOneWidget);
  });
}
