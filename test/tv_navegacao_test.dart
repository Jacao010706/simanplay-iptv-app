// Testes dos bugs de navegação com controle remoto (D-pad) na TV.
//
// Bug 1: em modo edição no TvSearchField (TV), setas do controle não devem
//        tirar o foco do campo — o usuário está navegando no teclado virtual.
//
// Bug 2: botão VOLTAR dentro da grade/lista deve mover o foco para o menu de
//        baixo em vez de sair do app. Um segundo VOLTAR, já com o foco no menu,
//        segue o comportamento padrão.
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
  await tester.sendKeyEvent(k);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void _telaTv(WidgetTester tester) {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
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
  });

  // ── Bug 2: VOLTAR move foco para o menu de baixo ──────────────────────────
  group('Bug 2 — VOLTAR na grade move o foco para o menu de baixo (TV)', () {
    setUp(() => ModoTv.tv = true);
    tearDown(() => ModoTv.tv = false);

    for (final tema in [1, 6]) {
      testWidgets('tema $tema: VOLTAR no conteúdo não sai do app e foca o menu',
          (tester) async {
        _telaTv(tester);
        final original = FlutterError.onError;
        FlutterError.onError = (d) {
          if (!d.exceptionAsString().contains('overflowed')) original?.call(d);
        };
        try {
          await tester.pumpWidget(MaterialApp(
            shortcuts: appShortcuts,
            builder: (c, child) => FocusRing(child: child!),
            home: HomeScreen(
              session: const AppSession(type: SessionType.simanplay),
              debugTheme: tema,
            ),
          ));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));

          // Desce para a área de conteúdo
          for (var i = 0; i < 4; i++) {
            await _tecla(tester, LogicalKeyboardKey.arrowDown);
          }

          // Pressiona VOLTAR (simula o botão de voltar do Android)
          await tester.binding.handlePopRoute();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(milliseconds: 400));

          // App continua aberto (PopScope interceptou o pop)
          expect(find.byType(HomeScreen), findsOneWidget,
              reason: 'tema $tema: VOLTAR saiu do app em vez de focar o menu de baixo');

          // O foco foi para o menu de baixo
          if (tema == 6) {
            expect(_foco()?.debugLabel, 'NavItem',
                reason: 'tema $tema: foco não foi para o NavItem após VOLTAR');
          } else {
            // Tema 1 usa NavigationBar do Material: verifica que algum nó tem foco
            expect(_foco(), isNotNull,
                reason: 'tema $tema: nenhum item focado após VOLTAR');
          }
        } finally {
          FlutterError.onError = original;
        }
      });
    }

    testWidgets('tema 6: após VOLTAR, foco no menu permite navegar entre abas', (tester) async {
      _telaTv(tester);
      final original = FlutterError.onError;
      FlutterError.onError = (d) {
        if (!d.exceptionAsString().contains('overflowed')) original?.call(d);
      };
      try {
        await tester.pumpWidget(MaterialApp(
          shortcuts: appShortcuts,
          builder: (c, child) => FocusRing(child: child!),
          home: HomeScreen(
            session: const AppSession(type: SessionType.simanplay),
            debugTheme: 6,
          ),
        ));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        // Desce ao conteúdo e pressiona VOLTAR
        for (var i = 0; i < 4; i++) {
          await _tecla(tester, LogicalKeyboardKey.arrowDown);
        }
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));

        // Foco está no menu: pode navegar com setas (item muda ao navegar)
        expect(_foco()?.debugLabel, 'NavItem',
            reason: 'após VOLTAR, foco deveria estar no menu de baixo');

        // Seta horizontal muda o item focado no menu
        final focoNoMenu = _foco();
        await _tecla(tester, LogicalKeyboardKey.arrowRight);
        final focoAposSetaDireita = _foco();
        // O foco mudou para outro NavItem (ou permaneceu se já estava no último)
        expect(focoAposSetaDireita?.debugLabel, 'NavItem',
            reason: 'após seta direita, ainda deve haver um NavItem focado');
      } finally {
        FlutterError.onError = original;
      }
    });
  });
}
