// Testes dos bugs de navegação com controle remoto (D-pad) na TV.
//
// Bug 1: em modo edição no TvSearchField (TV), setas do controle não devem
//        tirar o foco do campo — o usuário está navegando no teclado virtual.
//
// Bug 2: botão VOLTAR dentro da grade/lista deve mover o foco para o menu de
//        baixo em vez de sair do app. Um segundo VOLTAR, já com o foco no menu,
//        segue o comportamento padrão.
//
// Bug 3: seta para cima a partir do menu de baixo deve voltar para o conteúdo
//        (FocusScopeNode prendia o D-pad; substituído por FocusNode).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:simanplay_iptv/core/modo_tv.dart';
import 'package:simanplay_iptv/models/app_session.dart';
import 'package:simanplay_iptv/screens/home_screen_v2.dart';
import 'package:simanplay_iptv/widgets/tv_focus.dart';
import 'package:simanplay_iptv/widgets/tv_search_field.dart';

FocusNode? _foco() {
  final f = FocusManager.instance.primaryFocus;
  return (f == null || f is FocusScopeNode) ? null : f;
}

Future<void> _tecla(WidgetTester tester, LogicalKeyboardKey k) async {
  // goBack não tem scanCode em nenhum mapa de plataforma do test framework.
  // Usamos keyA (scanCode 30, existe no mapa android/linux) como physical key;
  // o logicalKey goBack é preservado pelo framework na construção do evento.
  final physical =
      k == LogicalKeyboardKey.goBack ? PhysicalKeyboardKey.keyA : null;
  await tester.sendKeyEvent(k, physicalKey: physical);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void _telaTv(WidgetTester tester) {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
}

// Retorna true se o foco está em algum item do menu de baixo do HomeScreen.
// Tema 6: itens TvTap com FocusNode(debugLabel: 'NavItem').
// Tema 1: algum descendente do NavigationBar tem o foco.
bool focoNoMenu(int tema) {
  final f = _foco();
  if (tema == 6) return f?.debugLabel == 'NavItem';
  return f?.context?.findAncestorWidgetOfExactType<NavigationBar>() != null;
}

// Monta o HomeScreen com debugTheme dentro de um navigator com observador.
Future<({GlobalKey<NavigatorState> navKey, _PopObserver obs})> _montarHome(
    WidgetTester tester, int tema) async {
  _telaTv(tester);
  final navKey = GlobalKey<NavigatorState>();
  final obs = _PopObserver();
  await tester.pumpWidget(MaterialApp(
    navigatorKey: navKey,
    navigatorObservers: [obs],
    shortcuts: appShortcuts,
    builder: (c, child) => FocusRing(child: child!),
    home: const Scaffold(body: Text('raiz')),
  ));
  navKey.currentState!.push(MaterialPageRoute<void>(
    builder: (_) => HomeScreen(
      session: const AppSession(type: SessionType.simanplay),
      debugTheme: tema,
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  return (navKey: navKey, obs: obs);
}

void main() {
  // ── Bug 1: digitar na busca na TV ────────────────────────────────────────
  group('Bug 1 — TvSearchField: setas em edição na TV não tiram o foco', () {
    setUp(() => ModoTv.tv = true);
    tearDown(() => ModoTv.tv = false);

    testWidgets('em edição na TV, seta para baixo NÃO sai do campo', (tester) async {
      _telaTv(tester);
      final controller = TextEditingController();
      await tester.pumpWidget(MaterialApp(
        shortcuts: appShortcuts,
        builder: (c, child) => FocusRing(child: child!),
        home: Scaffold(body: Column(children: [
          TvSearchField(controller: controller, decoration: const InputDecoration(hintText: 'Buscar')),
          TvTap(onTap: () {}, child: const SizedBox(height: 60, width: 300, child: Text('canal0'))),
        ])),
      ));
      await tester.pump();

      // Foca o campo e ativa edição
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      await _tecla(tester, LogicalKeyboardKey.select);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse,
          reason: 'OK deveria ter ativado a edição');

      // Seta para baixo enquanto edita na TV: foco permanece no campo
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse,
          reason: 'seta para baixo fechou a edição na TV (texto não apareceria)');
      expect(_foco()?.debugLabel, 'TvSearchField',
          reason: 'foco saiu do campo com seta enquanto editava na TV');
    });

    testWidgets('em edição na TV, seta para cima também NÃO sai do campo', (tester) async {
      _telaTv(tester);
      final controller = TextEditingController();
      await tester.pumpWidget(MaterialApp(
        shortcuts: appShortcuts,
        builder: (c, child) => FocusRing(child: child!),
        home: Scaffold(body: Column(children: [
          TvTap(onTap: () {}, child: const SizedBox(height: 60, width: 300, child: Text('acima'))),
          TvSearchField(controller: controller, decoration: const InputDecoration()),
          TvTap(onTap: () {}, child: const SizedBox(height: 60, width: 300, child: Text('abaixo'))),
        ])),
      ));
      await tester.pump();

      // Navega até o campo e ativa edição
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      await _tecla(tester, LogicalKeyboardKey.select);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);

      // Seta para cima não sai do campo em modo edição na TV
      await _tecla(tester, LogicalKeyboardKey.arrowUp);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse,
          reason: 'seta para cima fechou a edição na TV');
    });

    testWidgets('em edição na TV, texto digitado chega ao controller', (tester) async {
      _telaTv(tester);
      final controller = TextEditingController();
      await tester.pumpWidget(MaterialApp(
        shortcuts: appShortcuts,
        builder: (c, child) => FocusRing(child: child!),
        home: Scaffold(body: Column(children: [
          TvSearchField(controller: controller, decoration: const InputDecoration()),
          TvTap(onTap: () {}, child: const SizedBox(height: 60, child: Text('item'))),
        ])),
      ));
      await tester.pump();

      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      await _tecla(tester, LogicalKeyboardKey.select);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);

      await tester.enterText(find.byType(TextField), 'globo');
      await tester.pump();
      expect(controller.text, 'globo', reason: 'texto não apareceu no campo após digitar na TV');
    });

    testWidgets('fora da TV, seta para baixo em edição ainda sai do campo', (tester) async {
      ModoTv.tv = false; // celular/Windows: comportamento original
      final controller = TextEditingController();
      await tester.pumpWidget(MaterialApp(
        shortcuts: appShortcuts,
        builder: (c, child) => FocusRing(child: child!),
        home: Scaffold(body: Column(children: [
          TvSearchField(controller: controller, decoration: const InputDecoration()),
          TvTap(onTap: () {}, child: const SizedBox(height: 60, child: Text('canal0'))),
        ])),
      ));
      await tester.pump();

      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      await _tecla(tester, LogicalKeyboardKey.select);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);

      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue,
          reason: 'fora da TV, seta para baixo deveria fechar a edição');
    });

    Future<TextEditingController> montarBusca(WidgetTester tester) async {
      _telaTv(tester);
      final controller = TextEditingController();
      await tester.pumpWidget(MaterialApp(
        shortcuts: appShortcuts,
        builder: (c, child) => FocusRing(child: child!),
        home: Scaffold(body: Column(children: [
          TvSearchField(controller: controller, decoration: const InputDecoration()),
          TvTap(onTap: () {}, child: const SizedBox(height: 60, width: 300, child: Text('canal0'))),
        ])),
      ));
      await tester.pump();
      return controller;
    }

    testWidgets('iniciar a edição não remonta o TextField (mesmo EditableTextState)', (tester) async {
      await montarBusca(tester);
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      final antes = tester.state<EditableTextState>(find.byType(EditableText));
      await _tecla(tester, LogicalKeyboardKey.select);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
      final depois = tester.state<EditableTextState>(find.byType(EditableText));
      expect(identical(antes, depois), isTrue,
          reason: 'TextField remontado ao entrar em edição (derruba o IME)');
    });

    for (final k in [LogicalKeyboardKey.goBack, LogicalKeyboardKey.escape]) {
      testWidgets('${k.debugName} em edição encerra a edição e depois seta para baixo sai do campo',
          (tester) async {
        await montarBusca(tester);
        await _tecla(tester, LogicalKeyboardKey.arrowDown);
        await _tecla(tester, LogicalKeyboardKey.select);
        expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);

        await _tecla(tester, k);
        expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue,
            reason: '${k.debugName} não encerrou a edição');
        expect(_foco()?.debugLabel, 'TvSearchField', reason: '${k.debugName} tirou o foco do campo');

        await _tecla(tester, LogicalKeyboardKey.arrowDown);
        expect(_foco()?.debugLabel, isNot('TvSearchField'),
            reason: 'depois de encerrar a edição, seta para baixo deveria sair do campo');
      });
    }

    testWidgets('viewInsets sempre 0 (Android TV teclado fullscreen) NÃO encerra a edição', (tester) async {
      // Nessas TVs o teclado abre em tela cheia; viewInsets.bottom permanece 0
      // durante toda a sessão. A edição só deve terminar por goBack/seta/submit.
      await montarBusca(tester);
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      await _tecla(tester, LogicalKeyboardKey.select);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);

      // viewInsets.bottom permanece 0 — não abre teclado convencional
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse,
          reason: 'viewInsets sempre 0 encerrou a edição (Android TV quebrada)');

      // texto ainda chega ao controller
      await tester.enterText(find.byType(TextField), 'globo');
      await tester.pump();
      expect(find.widgetWithText(TextField, 'globo'), findsOneWidget,
          reason: 'texto não apareceu — edição encerrada prematuramente');
    });

    testWidgets('teclado do sistema fechando (viewInsets.bottom = 0) encerra a edição', (tester) async {
      await montarBusca(tester);
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      await _tecla(tester, LogicalKeyboardKey.select);
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse,
          reason: 'teclado abrindo não deveria encerrar a edição');
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue,
          reason: 'teclado fechou e o campo continuou em edição');
    });
  });

  // ── Bug 2: VOLTAR move foco para o menu de baixo ──────────────────────────
  group('Bug 2 — VOLTAR na grade move o foco para o menu de baixo (TV)', () {
    setUp(() => ModoTv.tv = true);
    tearDown(() => ModoTv.tv = false);

    for (final tema in [1, 6]) {
      testWidgets('tema $tema: VOLTAR no conteúdo foca o menu; segundo VOLTAR fecha a rota',
          (tester) async {
        final original = FlutterError.onError;
        FlutterError.onError = (d) {
          if (!d.exceptionAsString().contains('overflowed')) original?.call(d);
        };
        try {
          final (:navKey, :obs) = await _montarHome(tester, tema);

          // Desce para a área de conteúdo (fora do menu)
          await _tecla(tester, LogicalKeyboardKey.arrowDown);
          await _tecla(tester, LogicalKeyboardKey.arrowDown);
          expect(_foco(), isNotNull);
          expect(focoNoMenu(tema), isFalse, reason: 'pré-condição: foco deveria estar no conteúdo');

          // Primeiro VOLTAR: foco vai para o menu, rota continua
          await tester.binding.handlePopRoute();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));
          expect(obs.pops, 0, reason: 'tema $tema: primeiro VOLTAR fechou a tela');
          expect(find.byType(HomeScreen), findsOneWidget);
          expect(focoNoMenu(tema), isTrue, reason: 'tema $tema: foco não foi para o menu de baixo');

          // Segundo VOLTAR com o foco no menu: comportamento antigo (pop)
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(obs.pops, 1, reason: 'tema $tema: segundo VOLTAR com foco no menu não fez o pop');
          expect(find.byType(HomeScreen), findsNothing);
          expect(find.text('raiz'), findsOneWidget);
          navKey.toString(); // referência para evitar aviso de unused
        } finally {
          FlutterError.onError = original;
        }
      });
    }
  });

  // ── Bug 3: seta para cima a partir do menu volta para o conteúdo ──────────
  group('Bug 3 — seta para cima a partir do menu volta ao conteúdo (TV)', () {
    setUp(() => ModoTv.tv = true);
    tearDown(() => ModoTv.tv = false);

    for (final tema in [1, 6]) {
      testWidgets('tema $tema: seta ↑ a partir do menu vai para o conteúdo', (tester) async {
        final original = FlutterError.onError;
        FlutterError.onError = (d) {
          if (!d.exceptionAsString().contains('overflowed')) original?.call(d);
        };
        try {
          final (:navKey, obs: _) = await _montarHome(tester, tema);

          // Foco no conteúdo → VOLTAR → foco no menu
          await _tecla(tester, LogicalKeyboardKey.arrowDown);
          await _tecla(tester, LogicalKeyboardKey.arrowDown);
          await tester.binding.handlePopRoute();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));
          expect(focoNoMenu(tema), isTrue, reason: 'pré-condição: foco deveria estar no menu');

          // Seta para cima: sai do menu, vai para o conteúdo
          await _tecla(tester, LogicalKeyboardKey.arrowUp);
          expect(focoNoMenu(tema), isFalse,
              reason: 'tema $tema: seta ↑ não saiu do menu (FocusScope prendeu o D-pad?)');
          expect(_foco(), isNotNull,
              reason: 'tema $tema: seta ↑ perdeu o foco completamente');
          navKey.toString();
        } finally {
          FlutterError.onError = original;
        }
      });

      testWidgets('tema $tema: seta ←/→ anda entre os itens do menu', (tester) async {
        final original = FlutterError.onError;
        FlutterError.onError = (d) {
          if (!d.exceptionAsString().contains('overflowed')) original?.call(d);
        };
        try {
          final (:navKey, obs: _) = await _montarHome(tester, tema);

          // Foco no menu
          await _tecla(tester, LogicalKeyboardKey.arrowDown);
          await _tecla(tester, LogicalKeyboardKey.arrowDown);
          await tester.binding.handlePopRoute();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));
          expect(focoNoMenu(tema), isTrue, reason: 'pré-condição: foco deveria estar no menu');

          final inicial = _foco();

          // Seta para a direita: próximo item do menu
          await _tecla(tester, LogicalKeyboardKey.arrowRight);
          expect(focoNoMenu(tema), isTrue,
              reason: 'tema $tema: seta → saiu do menu ao invés de ir para o próximo item');
          expect(_foco(), isNot(same(inicial)),
              reason: 'tema $tema: seta → não andou no menu');

          // Seta para a esquerda: volta ao item inicial
          await _tecla(tester, LogicalKeyboardKey.arrowLeft);
          expect(focoNoMenu(tema), isTrue,
              reason: 'tema $tema: seta ← saiu do menu ao invés de voltar ao item anterior');
          expect(_foco(), same(inicial),
              reason: 'tema $tema: seta ← não voltou ao item anterior');
          navKey.toString();
        } finally {
          FlutterError.onError = original;
        }
      });
    }
  });
}

class _PopObserver extends NavigatorObserver {
  int pops = 0;
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => pops++;
}
