import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_config.dart';
import '../services/posicao_service.dart';
import 'tv_focus.dart';

/// 1h02m03s -> 01:02:03
String formatarHms(Duration d) {
  String dois(int n) => n.toString().padLeft(2, '0');
  return '${dois(d.inHours)}:${dois(d.inMinutes % 60)}:${dois(d.inSeconds % 60)}';
}

/// Chamar antes de abrir o player de um filme/episódio. Devolve a posição em que o vídeo deve
/// começar (zero = do início) ou null se a pessoa fechou o diálogo com "voltar" (não tocar).
Future<Duration?> perguntarInicio(BuildContext context, {required String chave, required String titulo}) async {
  final salva = await PosicaoService.ler(chave);
  // OK apertado duas vezes seguidas: o primeiro já abriu o diálogo ou o player por cima
  if (!context.mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return null;
  switch (PosicaoService.decidir(salva)) {
    case AcaoAoAbrir.tocarDoInicio:
      return Duration.zero;
    case AcaoAoAbrir.limparETocar:
      await PosicaoService.apagar(chave);
      return Duration.zero;
    case AcaoAoAbrir.perguntar:
      final continuar = await showDialog<bool>(
        context: context,
        builder: (_) => _DialogoContinuar(titulo: titulo, posicao: salva!.posicao),
      );
      if (continuar == null) return null;
      if (continuar) return salva!.posicao;
      await PosicaoService.apagar(chave);
      return Duration.zero;
  }
}

class _DialogoContinuar extends StatelessWidget {
  const _DialogoContinuar({required this.titulo, required this.posicao});
  final String titulo;
  final Duration posicao;

  @override
  Widget build(BuildContext context) {
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    const texto = TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold);
    return Dialog(
      key: const Key('dialogo_continuar'),
      backgroundColor: const Color(0xFF1a1625),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      // O OK que abriu o diálogo, ainda apertado, repete: não pode escolher "Continuar" sozinho.
      // Setas repetem normalmente.
      child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (_, e) =>
              e is KeyRepeatEvent && TvTap.teclaOk(e.logicalKey) ? KeyEventResult.handled : KeyEventResult.ignored,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(titulo,
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  key: const Key('continuar'),
                  autofocus: true,
                  onPressed: () => Navigator.pop(context, true),
                  icon: const Icon(Icons.play_arrow, color: Colors.white),
                  label: Text('Continuar de onde parou (${formatarHms(posicao)})',
                      style: texto, textAlign: TextAlign.center),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(AppConfig.primaryColor),
                      minimumSize: const Size(0, 48),
                      shape: forma),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  key: const Key('reiniciar'),
                  onPressed: () => Navigator.pop(context, false),
                  icon: const Icon(Icons.replay, color: Colors.white),
                  label: const Text('Reiniciar', style: texto),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2a2538), minimumSize: const Size(0, 48), shape: forma),
                ),
              ]),
            ),
          )),
    );
  }
}
