import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/modo_tv.dart';

/// Campo de busca que funciona com o controle remoto.
///
/// Ao receber o foco pelas setas ele fica somente leitura: o teclado do sistema
/// nao abre sozinho e cima/baixo levam o foco para fora do campo (para a lista).
/// OK (ou toque, no celular) ativa a edicao e abre o teclado; cima/baixo ou
/// confirmar a busca encerram a edicao.
class TvSearchField extends StatefulWidget {
  const TvSearchField({
    super.key,
    required this.controller,
    this.onChanged,
    this.decoration = const InputDecoration(),
    this.style,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final InputDecoration decoration;
  final TextStyle? style;

  @override
  State<TvSearchField> createState() => _TvSearchFieldState();
}

class _TvSearchFieldState extends State<TvSearchField> with WidgetsBindingObserver {
  final _focusNode = FocusNode(debugLabel: 'TvSearchField');
  bool _editing = false;

  static bool _isActivateKey(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.select ||
      k == LogicalKeyboardKey.enter ||
      k == LogicalKeyboardKey.numpadEnter ||
      k == LogicalKeyboardKey.gameButtonA;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _stopEditing();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.dispose();
    super.dispose();
  }

  // Teclado do sistema fechou (ex.: VOLTAR consumido pelo IME): sai da edição.
  @override
  void didChangeMetrics() {
    if (!_editing || !mounted) return;
    if (View.of(context).viewInsets.bottom == 0) _stopEditing();
  }

  void _startEditing() {
    if (_editing) return;
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_editing) return;
      _focusNode.requestFocus();
      // O campo ja estava focado (somente leitura): pede a conexao com o teclado.
      _focusNode.context?.findAncestorStateOfType<EditableTextState>()?.requestKeyboard();
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    });
  }

  void _stopEditing() {
    if (_editing && mounted) setState(() => _editing = false);
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    // Handled: não deixa o mesmo toque acionar o VOLTAR da tela.
    if (_editing && (key == LogicalKeyboardKey.goBack || key == LogicalKeyboardKey.escape)) {
      _stopEditing();
      return KeyEventResult.handled;
    }
    if (!_editing && _isActivateKey(key)) {
      _startEditing();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown) {
      // Na TV em modo edição: deixa o DoNothingAction consumir via Shortcuts,
      // impedindo que o foco saia do campo enquanto o usuário digita.
      if (_editing && ModoTv.tv) return KeyEventResult.ignored;
      FocusManager.instance.primaryFocus?.focusInDirection(
          key == LogicalKeyboardKey.arrowUp ? TraversalDirection.up : TraversalDirection.down);
      _stopEditing();
      return KeyEventResult.handled;
    }
    if (!_editing && (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight)) {
      FocusManager.instance.primaryFocus?.focusInDirection(
          key == LogicalKeyboardKey.arrowLeft ? TraversalDirection.left : TraversalDirection.right);
      return KeyEventResult.handled;
    }
    // Em edicao, esquerda/direita movem o cursor no texto.
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: widget.controller,
      focusNode: _focusNode,
      readOnly: !_editing,
      showCursor: _editing,
      style: widget.style,
      decoration: widget.decoration,
      textInputAction: TextInputAction.search,
      onChanged: widget.onChanged,
      onTap: _startEditing,
      onSubmitted: (_) => _stopEditing(),
    );
    // Actions fica sempre na árvore (trocar a estrutura remontaria o TextField
    // e derrubaria o IME); só o mapa muda. Na TV em edição, as setas não tiram
    // o foco do campo enquanto o usuário navega no teclado virtual.
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKeyEvent,
      child: Actions(
        actions: (_editing && ModoTv.tv)
            ? <Type, Action<Intent>>{DirectionalFocusIntent: DoNothingAction()}
            : const <Type, Action<Intent>>{},
        child: field,
      ),
    );
  }
}
