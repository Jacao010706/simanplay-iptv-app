import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Teclado na tela para a TV, navegável pelo controle (setas + OK).
///
/// Não depende do teclado do sistema (IME): cada tecla altera [controller] e
/// chama [onChanged] na hora, para a lista filtrar enquanto o usuário digita.
/// VOLTAR ou "Pronto" fecham o diálogo.
class TecladoTv extends StatefulWidget {
  const TecladoTv({super.key, required this.controller, this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  static Future<void> abrir(
    BuildContext context, {
    required TextEditingController controller,
    ValueChanged<String>? onChanged,
  }) {
    return showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => TecladoTv(controller: controller, onChanged: onChanged),
    );
  }

  static const linhas = [
    ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0'],
    ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J'],
    ['K', 'L', 'M', 'N', 'O', 'P', 'Q', 'R', 'S', 'T'],
    ['U', 'V', 'W', 'X', 'Y', 'Z', '⌫'],
  ];

  @override
  State<TecladoTv> createState() => _TecladoTvState();
}

class _TecladoTvState extends State<TecladoTv> {
  void _definir(String texto) {
    widget.controller.value = TextEditingValue(
      text: texto,
      selection: TextSelection.collapsed(offset: texto.length),
    );
    widget.onChanged?.call(texto);
    setState(() {});
  }

  void _tecla(String t) {
    final atual = widget.controller.text;
    switch (t) {
      case '⌫':
        if (atual.isNotEmpty) _definir(atual.substring(0, atual.length - 1));
      case 'Espaço':
        _definir('$atual ');
      case 'Limpar':
        if (atual.isNotEmpty) _definir('');
      case 'Pronto':
        Navigator.of(context).pop();
      default:
        _definir(atual + t.toLowerCase());
    }
  }

  @override
  Widget build(BuildContext context) {
    final texto = widget.controller.text;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      // VOLTAR tratado aqui (handled) para não chegar também ao VOLTAR da tela.
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent &&
            (e.logicalKey == LogicalKeyboardKey.goBack || e.logicalKey == LogicalKeyboardKey.escape)) {
          Navigator.of(context).pop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Dialog(
        backgroundColor: const Color(0xFF1a1625),
        insetPadding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 10 * _TeclaTv.passo,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white24),
                ),
                child: Text(
                  texto.isEmpty ? 'Digite para buscar' : texto,
                  key: const ValueKey('teclado-tv-texto'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: texto.isEmpty ? Colors.white38 : Colors.white, fontSize: 24),
                ),
              ),
              const SizedBox(height: 12),
              for (final linha in TecladoTv.linhas)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final t in linha)
                    _TeclaTv(rotulo: t, autofocus: t == 'A', largura: t == '⌫' ? 4 : 1, onTap: () => _tecla(t)),
                ]),
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (final t in const ['Espaço', 'Limpar', 'Pronto'])
                  _TeclaTv(rotulo: t, largura: t == 'Espaço' ? 4 : 3, onTap: () => _tecla(t)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _TeclaTv extends StatefulWidget {
  const _TeclaTv({required this.rotulo, required this.onTap, this.largura = 1, this.autofocus = false});

  static const double tamanho = 56;
  static const double margem = 3;
  static const double passo = tamanho + 2 * margem;

  final String rotulo;
  final VoidCallback onTap;
  final int largura; // em teclas
  final bool autofocus;

  @override
  State<_TeclaTv> createState() => _TeclaTvState();
}

class _TeclaTvState extends State<_TeclaTv> {
  bool _focada = false;

  static bool _ativa(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.select ||
      k == LogicalKeyboardKey.enter ||
      k == LogicalKeyboardKey.numpadEnter ||
      k == LogicalKeyboardKey.gameButtonA;

  @override
  Widget build(BuildContext context) {
    final destaque = widget.rotulo == 'Pronto';
    return Focus(
      debugLabel: 'TeclaTv:${widget.rotulo}',
      autofocus: widget.autofocus,
      onFocusChange: (f) => setState(() => _focada = f),
      onKeyEvent: (_, e) {
        if (e is KeyDownEvent && _ativa(e.logicalKey)) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          margin: const EdgeInsets.all(_TeclaTv.margem),
          width: widget.largura * _TeclaTv.passo - 2 * _TeclaTv.margem,
          height: _TeclaTv.tamanho,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _focada
                ? Colors.white
                : (destaque ? const Color(0xFF16a34a) : const Color(0xFF2a2435)),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _focada ? const Color(0xFFFFC107) : Colors.transparent, width: 4),
          ),
          child: Text(
            widget.rotulo,
            style: TextStyle(
              color: _focada ? Colors.black : Colors.white,
              fontSize: widget.rotulo.length == 1 ? 26 : 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}
