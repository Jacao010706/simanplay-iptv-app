import 'package:flutter/material.dart';

/// Botão de adicionar/remover favorito (detalhes do filme e da série).
class BotaoFavorito extends StatelessWidget {
  const BotaoFavorito({super.key, required this.favorito, required this.onPressed});
  final bool favorito;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      key: const Key('botao_favorito'),
      onPressed: onPressed,
      icon: Icon(favorito ? Icons.star : Icons.star_border, color: favorito ? Colors.amber : Colors.white, size: 20),
      label: Text(favorito ? 'Remover' : 'Favoritar',
          semanticsLabel: favorito ? 'Remover dos favoritos' : 'Adicionar aos favoritos',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF2d1f3d),
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
