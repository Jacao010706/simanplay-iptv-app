// "Continuar de onde parou": gravar/ler posição, decidir o diálogo e o diálogo com o controle.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simanplay_iptv/models/app_session.dart';
import 'package:simanplay_iptv/services/posicao_service.dart';
import 'package:simanplay_iptv/widgets/dialogo_continuar.dart';
import 'package:simanplay_iptv/widgets/tv_focus.dart';

AppSession _sessao(String usuario, {String host = 'http://servidor.teste'}) =>
    AppSession.xtream(host: host, username: usuario, password: 'x');

const _hora = Duration(hours: 1);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('gravar e ler', () {
    test('ida e volta, e apagar', () async {
      final k = PosicaoService.chaveFilme(_sessao('ana'), '10');
      expect(await PosicaoService.ler(k), isNull);
      await PosicaoService.gravar(k, const Duration(minutes: 12, seconds: 5), _hora);
      final p = await PosicaoService.ler(k);
      expect(p!.posicao, const Duration(minutes: 12, seconds: 5));
      expect(p.duracao, _hora);
      await PosicaoService.apagar(k);
      expect(await PosicaoService.ler(k), isNull);
    });

    test('não mistura usuários, servidores, nem filme com episódio de mesmo id', () {
      final chaves = {
        PosicaoService.chaveFilme(_sessao('ana'), '10'),
        PosicaoService.chaveFilme(_sessao('bia'), '10'),
        PosicaoService.chaveFilme(_sessao('ana', host: 'http://outro.teste'), '10'),
        PosicaoService.chaveEpisodio(_sessao('ana'), '10'),
      };
      expect(chaves, hasLength(4));
    });

    test('a chave não leva a senha nem o link da lista', () {
      final x =
          PosicaoService.chaveFilme(AppSession.xtream(host: 'http://h', username: 'ana', password: 'segredo'), '1');
      final m = PosicaoService.chaveFilme(
          AppSession.simanplay(username: 'm3u', password: '', primaryM3uUrl: 'http://h/l?token=segredo'), '1');
      expect(x, isNot(contains('segredo')));
      expect(m, isNot(contains('segredo')));
    });

    test('valor corrompido ou sem duração é ignorado', () async {
      SharedPreferences.setMockInitialValues({'a': 'lixo', 'b': '5000/0'});
      expect(await PosicaoService.ler('a'), isNull);
      expect(await PosicaoService.ler('b'), isNull);
    });
  });

  test('decidir: abaixo de 30 s, no meio e a partir de 95%', () {
    AcaoAoAbrir em(Duration p) => PosicaoService.decidir(Posicao(p, _hora));
    expect(PosicaoService.decidir(null), AcaoAoAbrir.tocarDoInicio);
    expect(em(const Duration(seconds: 10)), AcaoAoAbrir.tocarDoInicio);
    expect(em(const Duration(seconds: 30)), AcaoAoAbrir.tocarDoInicio);
    expect(em(const Duration(seconds: 31)), AcaoAoAbrir.perguntar);
    expect(em(const Duration(minutes: 30)), AcaoAoAbrir.perguntar);
    expect(em(const Duration(minutes: 56, seconds: 59)), AcaoAoAbrir.perguntar); // 94,97%
    expect(em(const Duration(minutes: 57)), AcaoAoAbrir.limparETocar); // 95%
    expect(em(_hora), AcaoAoAbrir.limparETocar);
  });

  testWidgets('gravador: a cada 10 s, ao mandar salvar e ao encerrar; zeros não apagam', (tester) async {
    final g = GravadorPosicao('k');
    g.atualizar(const Duration(seconds: 40), _hora);
    await tester.pump(const Duration(seconds: 9));
    expect(await PosicaoService.ler('k'), isNull);
    await tester.pump(const Duration(seconds: 1));
    expect((await PosicaoService.ler('k'))!.posicao, const Duration(seconds: 40));

    g.atualizar(const Duration(seconds: 47), _hora);
    await g.salvar();
    expect((await PosicaoService.ler('k'))!.posicao, const Duration(seconds: 47));

    g.atualizar(const Duration(seconds: 52), _hora);
    g.atualizar(Duration.zero, Duration.zero); // o player zera ao fechar
    await g.encerrar();
    expect((await PosicaoService.ler('k'))!.posicao, const Duration(seconds: 52));
  });

  group('diálogo', () {
    late List<Duration?> respostas;

    Future<void> abrir(WidgetTester tester, Duration? salva, {Size tela = const Size(960, 540)}) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = tela;
      addTearDown(tester.view.reset);
      respostas = [];
      if (salva != null) await PosicaoService.gravar('k', salva, _hora);
      await tester.pumpWidget(MaterialApp(
        shortcuts: appShortcuts,
        builder: (c, child) => FocusRing(child: child!),
        home: Builder(
          builder: (c) => Scaffold(
            body: TvTap(
              autofocus: true,
              onTap: () async => respostas.add(await perguntarInicio(c, chave: 'k', titulo: 'Filme')),
              child: const Text('abrir'),
            ),
          ),
        ),
      ));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
    }

    final dialogo = find.byKey(const Key('dialogo_continuar'));

    testWidgets('foco inicial em Continuar; OK devolve a posição salva', (tester) async {
      const p = Duration(hours: 0, minutes: 12, seconds: 5);
      await abrir(tester, p);
      expect(find.text('Continuar de onde parou (00:12:05)'), findsOneWidget);
      expect(respostas, isEmpty, reason: 'não pode tocar antes da escolha');
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(respostas, [p]);
      expect(await PosicaoService.ler('k'), isNotNull);
    });

    testWidgets('seta para baixo + OK em Reiniciar: começa do zero e apaga a posição', (tester) async {
      await abrir(tester, const Duration(minutes: 12));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(respostas, [Duration.zero]);
      expect(await PosicaoService.ler('k'), isNull);
    });

    testWidgets('OK duas vezes seguidas abre um diálogo só', (tester) async {
      await abrir(tester, const Duration(minutes: 12));
      final c = tester.element(find.text('abrir', skipOffstage: false));
      expect(await perguntarInicio(c, chave: 'k', titulo: 'Filme'), isNull);
      await tester.pumpAndSettle();
      expect(dialogo, findsOneWidget);
    });

    testWidgets('segurar o OK não escolhe Continuar sozinho', (tester) async {
      await abrir(tester, const Duration(minutes: 12));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
      expect(respostas, hasLength(1), reason: 'OK novo escolhe');
      await abrir(tester, const Duration(minutes: 12));
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(dialogo, findsOneWidget);
      expect(respostas, isEmpty);
    });

    testWidgets('voltar: fecha sem tocar e mantém a posição', (tester) async {
      await abrir(tester, const Duration(minutes: 12));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(dialogo, findsNothing);
      expect(respostas, [null]);
      expect(await PosicaoService.ler('k'), isNotNull);
    });

    testWidgets('toque no celular (tela estreita) funciona', (tester) async {
      await abrir(tester, const Duration(minutes: 12), tela: const Size(320, 640));
      await tester.tap(find.byKey(const Key('reiniciar')));
      await tester.pumpAndSettle();
      expect(respostas, [Duration.zero]);
    });

    testWidgets('até 30 s não pergunta; a partir de 95% não pergunta e limpa', (tester) async {
      await abrir(tester, const Duration(seconds: 20));
      expect(dialogo, findsNothing);
      expect(respostas, [Duration.zero]);
      await abrir(tester, const Duration(minutes: 58));
      expect(dialogo, findsNothing);
      expect(respostas, [Duration.zero]);
      expect(await PosicaoService.ler('k'), isNull);
    });
  });
}
