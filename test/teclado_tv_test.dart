// TecladoTv: teclado na tela para a busca na TV (sem o teclado do sistema).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:simanplay_iptv/core/modo_tv.dart';
import 'package:simanplay_iptv/widgets/teclado_tv.dart';
import 'package:simanplay_iptv/widgets/tv_focus.dart';
import 'package:simanplay_iptv/widgets/tv_search_field.dart';

FocusNode? _foco() {
  final f = FocusManager.instance.primaryFocus;
  return (f == null || f is FocusScopeNode) ? null : f;
}

String? _teclaFocada() {
  final l = _foco()?.debugLabel;
  return (l != null && l.startsWith('TeclaTv:')) ? l.substring('TeclaTv:'.length) : null;
}

Future<void> _tecla(WidgetTester tester, LogicalKeyboardKey k) async {
  // goBack não tem scanCode nos mapas do test framework: usa keyA como físico.
  final physical = k == LogicalKeyboardKey.goBack ? PhysicalKeyboardKey.keyA : null;
  await tester.sendKeyEvent(k, physicalKey: physical);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _setas(WidgetTester tester, LogicalKeyboardKey k, int vezes) async {
  for (var i = 0; i < vezes; i++) {
    await _tecla(tester, k);
  }
}

void main() {
  late TextEditingController controller;
  late List<String> digitados;

  Future<void> montar(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2.0; // 960x540 lógico, como nas TVs
    addTearDown(tester.view.reset);
    controller = TextEditingController();
    digitados = [];
    await tester.pumpWidget(MaterialApp(
      shortcuts: appShortcuts,
      builder: (c, child) => FocusRing(child: child!),
      home: Scaffold(body: Column(children: [
        TvSearchField(controller: controller, onChanged: digitados.add),
        Row(children: [
          for (var i = 0; i < 3; i++)
            TvTap(onTap: () {}, child: SizedBox(width: 200, height: 120, child: Text('item$i'))),
        ]),
      ])),
    ));
    await tester.pump();
  }

  Future<void> abrirTeclado(WidgetTester tester) async {
    await _tecla(tester, LogicalKeyboardKey.arrowDown);
    expect(_foco()?.debugLabel, 'TvSearchField', reason: 'pré-condição: busca focada');
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(find.byType(TecladoTv), findsOneWidget, reason: 'OK no campo não abriu o TecladoTv');
  }

  group('na TV (ModoTv.tv = true)', () {
    setUp(() => ModoTv.tv = true);
    tearDown(() => ModoTv.tv = false);

    testWidgets('OK no campo abre o TecladoTv com foco no "A", sem teclado do sistema', (tester) async {
      await montar(tester);
      await abrirTeclado(tester);
      expect(_teclaFocada(), 'A');
      expect(tester.testTextInput.isVisible, isFalse, reason: 'teclado do sistema abriu na TV');
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    });

    testWidgets('toque no campo também abre o TecladoTv', (tester) async {
      await montar(tester);
      await tester.tap(find.byType(TextField));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TecladoTv), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('setas + OK nas letras alteram o controller e chamam onChanged na hora', (tester) async {
      await montar(tester);
      await abrirTeclado(tester);

      await _tecla(tester, LogicalKeyboardKey.select); // A
      await _tecla(tester, LogicalKeyboardKey.arrowRight);
      expect(_teclaFocada(), 'B');
      await _tecla(tester, LogicalKeyboardKey.select); // B
      await _tecla(tester, LogicalKeyboardKey.arrowUp);
      expect(_teclaFocada(), '2');
      await _tecla(tester, LogicalKeyboardKey.select); // 2
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      expect(_teclaFocada(), 'L');
      await _tecla(tester, LogicalKeyboardKey.select); // L

      expect(controller.text, 'ab2l');
      expect(digitados, ['a', 'ab', 'ab2', 'ab2l']);
      expect(find.text('ab2l'), findsWidgets, reason: 'texto atual não aparece no topo do teclado');
    });

    testWidgets('⌫ apaga um caractere e Limpar apaga tudo', (tester) async {
      await montar(tester);
      await abrirTeclado(tester);
      await _tecla(tester, LogicalKeyboardKey.select); // A
      await _tecla(tester, LogicalKeyboardKey.select); // A
      await _tecla(tester, LogicalKeyboardKey.arrowRight);
      await _tecla(tester, LogicalKeyboardKey.select); // B
      expect(controller.text, 'aab');

      await _setas(tester, LogicalKeyboardKey.arrowDown, 2);
      expect(_teclaFocada(), 'V');
      await _setas(tester, LogicalKeyboardKey.arrowRight, 5);
      expect(_teclaFocada(), '⌫');
      await _tecla(tester, LogicalKeyboardKey.select);
      expect(controller.text, 'aa');
      expect(digitados.last, 'aa');

      await _setas(tester, LogicalKeyboardKey.arrowLeft, 6);
      expect(_teclaFocada(), 'U');
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      expect(_teclaFocada(), 'Espaço');
      await _tecla(tester, LogicalKeyboardKey.select);
      expect(controller.text, 'aa ');
      await _tecla(tester, LogicalKeyboardKey.arrowRight);
      expect(_teclaFocada(), 'Limpar');
      await _tecla(tester, LogicalKeyboardKey.select);
      expect(controller.text, '');
      expect(digitados.last, '');
    });

    testWidgets('VOLTAR fecha o teclado, foco volta ao campo e seta para baixo vai para a grade',
        (tester) async {
      await montar(tester);
      await abrirTeclado(tester);
      await _tecla(tester, LogicalKeyboardKey.select); // A

      await _tecla(tester, LogicalKeyboardKey.goBack);
      expect(find.byType(TecladoTv), findsNothing, reason: 'VOLTAR não fechou o teclado');
      expect(_foco()?.debugLabel, 'TvSearchField', reason: 'foco não voltou ao campo');
      expect(controller.text, 'a', reason: 'fechar o teclado perdeu o texto');

      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      expect(_foco()?.debugLabel, 'TvTap', reason: 'seta para baixo não foi para a grade');
    });

    testWidgets('"Pronto" fecha o teclado e devolve o foco ao campo', (tester) async {
      await montar(tester);
      await abrirTeclado(tester);
      await _setas(tester, LogicalKeyboardKey.arrowDown, 2);
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      await _setas(tester, LogicalKeyboardKey.arrowRight, 2);
      expect(_teclaFocada(), 'Pronto');

      await _tecla(tester, LogicalKeyboardKey.select);
      expect(find.byType(TecladoTv), findsNothing);
      expect(_foco()?.debugLabel, 'TvSearchField');
    });
  });

  testWidgets('fora da TV, o campo continua editável pelo teclado do sistema', (tester) async {
    ModoTv.tv = false;
    await montar(tester);
    await _tecla(tester, LogicalKeyboardKey.arrowDown);
    await _tecla(tester, LogicalKeyboardKey.select);
    expect(find.byType(TecladoTv), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.enterText(find.byType(TextField), 'globo');
    await tester.pump();
    expect(controller.text, 'globo');
    expect(digitados, ['globo']);
  });
}
