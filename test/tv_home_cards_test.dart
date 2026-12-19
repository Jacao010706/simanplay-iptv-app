// Tela inicial do tema 1: na TV (ou tela deitada) os 4 cards ficam em uma linha
// e cabem na tela junto com o menu; no celular em pé continuam em 2 colunas.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:simanplay_iptv/core/modo_tv.dart';
import 'package:simanplay_iptv/models/app_session.dart';
import 'package:simanplay_iptv/screens/home_screen_v2.dart';
import 'package:simanplay_iptv/widgets/tv_focus.dart';

const _icones = [Icons.live_tv, Icons.movie, Icons.video_library, Icons.favorite];
const _cores = [null, Color(0xFF4b7bff), Color(0xFF00c896), Color(0xFFff6b6b)];

// O card é o TvTap que tem o ícone (banner, barra de cima e menu não usam TvTap no tema 1).
Finder _card(int i) => find.ancestor(of: find.byIcon(_icones[i]), matching: find.byType(TvTap));

List<Rect> _cards(WidgetTester tester) => [for (var i = 0; i < 4; i++) tester.getRect(_card(i))];

int _cardFocado() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  final tap = ctx?.findAncestorWidgetOfExactType<TvTap>();
  if (tap == null) return -1;
  for (var i = 0; i < 4; i++) {
    if (_card(i).evaluate().any((e) => e.widget == tap)) return i;
  }
  return -1;
}

bool _focoNoMenu() =>
    FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<NavigationBar>() != null;

void _focarCard(WidgetTester tester, int i) =>
    Focus.of(tester.element(find.descendant(of: _card(i), matching: find.byIcon(_icones[i])))).requestFocus();

Future<void> _tecla(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _montar(WidgetTester tester, Size dp, {required bool tv}) async {
  ModoTv.tv = tv;
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = dp * 2.0;
  addTearDown(tester.view.reset);
  addTearDown(() => ModoTv.tv = false);
  await tester.pumpWidget(MaterialApp(
    shortcuts: appShortcuts,
    builder: (c, child) => FocusRing(child: child!),
    home: const HomeScreen(session: AppSession(type: SessionType.simanplay), debugTheme: 1),
  ));
  await tester.pump(const Duration(seconds: 1));
}

void _confereLinha(WidgetTester tester) {
  final r = _cards(tester);
  for (var i = 0; i < 4; i++) {
    expect(r[i].top, r.first.top, reason: 'card $i fora da linha');
    expect(r[i].height, 110);
    expect(r[i].width, closeTo(r.first.width, 0.01));
    if (i > 0) expect(r[i].left - r[i - 1].right, closeTo(12, 0.01));
    final icone = tester.widget<Icon>(find.descendant(of: _card(i), matching: find.byIcon(_icones[i])));
    expect(icone.size, 32);
    if (_cores[i] != null) expect(icone.color, _cores[i]);
  }
}

void main() {
  testWidgets('TV 960x540: 4 cards na mesma linha e na tela junto com o menu, sem rolar', (tester) async {
    await _montar(tester, const Size(960, 540), tv: true);
    _confereLinha(tester);
    final menu = tester.getRect(find.byType(NavigationBar));
    expect(menu.bottom, lessThanOrEqualTo(540));
    // 5 dp: espaço da borda de foco
    expect(_cards(tester).first.bottom + 5, lessThanOrEqualTo(menu.top));
    final corpo = tester.getRect(find.byType(SingleChildScrollView));
    final titulo = tester.getRect(find.text('O que quer assistir?'));
    expect(titulo.top - 20 - corpo.top, lessThanOrEqualTo(540 * 0.4), reason: 'banner passa de 40% da tela');
  });

  testWidgets('TV: esquerda/direita andam entre os cards; baixo vai ao menu; cima volta', (tester) async {
    await _montar(tester, const Size(960, 540), tv: true);
    _focarCard(tester, 0);
    await tester.pump();
    expect(_cardFocado(), 0);
    for (final i in [1, 2, 3, 3]) {
      await _tecla(tester, LogicalKeyboardKey.arrowRight);
      expect(_cardFocado(), i);
    }
    for (final i in [2, 1, 0, 0]) {
      await _tecla(tester, LogicalKeyboardKey.arrowLeft);
      expect(_cardFocado(), i);
    }
    for (var i = 0; i < 4; i++) {
      _focarCard(tester, i);
      await tester.pump();
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      expect(_focoNoMenu(), isTrue, reason: 'baixo no card $i não foi ao menu');
      await _tecla(tester, LogicalKeyboardKey.arrowUp);
      expect(_cardFocado(), isNonNegative, reason: 'cima no menu não voltou aos cards (card $i)');
    }
  });

  testWidgets('TV: de qualquer item do menu, cima volta para os cards', (tester) async {
    await _montar(tester, const Size(960, 540), tv: true);
    for (var item = 0; item < 5; item++) {
      _focarCard(tester, 0);
      await tester.pump();
      await _tecla(tester, LogicalKeyboardKey.arrowDown);
      for (var n = 0; n < 5; n++) {
        await _tecla(tester, LogicalKeyboardKey.arrowLeft);
      }
      for (var n = 0; n < item; n++) {
        await _tecla(tester, LogicalKeyboardKey.arrowRight);
      }
      expect(_focoNoMenu(), isTrue);
      await _tecla(tester, LogicalKeyboardKey.arrowUp);
      expect(_cardFocado(), isNonNegative, reason: 'item $item do menu');
    }
  });

  testWidgets('fora da TV, tela deitada 800x360: uma linha, sem estouro no banner', (tester) async {
    await _montar(tester, const Size(800, 360), tv: false);
    final r = _cards(tester);
    expect(r.map((c) => c.top).toSet(), hasLength(1));
    expect(r.first.height, 110);
  });

  testWidgets('celular em pé 400x800: continua em 2 colunas', (tester) async {
    await _montar(tester, const Size(400, 800), tv: false);
    final r = _cards(tester);
    expect(r[0].top, r[1].top);
    expect(r[2].top, r[3].top);
    expect(r[2].top, greaterThan(r[0].bottom));
    expect(r[0].left, r[2].left);
    expect(r[1].left, r[3].left);
    expect(r[0].width / r[0].height, closeTo(1.5, 0.01));
    expect(tester.getSize(find.byType(GridView)).width, 360);
  });
}
