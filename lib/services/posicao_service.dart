import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/conta.dart';
import '../models/app_session.dart';

/// Onde o filme/episódio parou.
class Posicao {
  const Posicao(this.posicao, this.duracao);
  final Duration posicao;
  final Duration duracao;
}

/// O que fazer ao abrir um filme/episódio.
enum AcaoAoAbrir {
  /// Sem posição útil: toca do início.
  tocarDoInicio,

  /// Entre 30 s e 95%: mostra "Continuar de onde parou" / "Reiniciar".
  perguntar,

  /// 95% ou mais (assistido): apaga a posição e toca do início.
  limparETocar,
}

/// Posição de reprodução de filmes e episódios, guardada no aparelho (SharedPreferences) e
/// separada por conta (ver [chaveDaConta]). Canais ao vivo não usam.
class PosicaoService {
  PosicaoService._();

  static const minimo = Duration(seconds: 30);
  static const fracaoAssistido = 0.95;

  static String chaveFilme(AppSession s, String id) => 'pos_${chaveDaConta(s)}_filme_$id';
  static String chaveEpisodio(AppSession s, String id) => 'pos_${chaveDaConta(s)}_episodio_$id';

  static Future<Posicao?> ler(String chave) async {
    final prefs = await SharedPreferences.getInstance();
    final partes = (prefs.getString(chave) ?? '').split('/');
    if (partes.length != 2) return null;
    final p = int.tryParse(partes[0]);
    final d = int.tryParse(partes[1]);
    if (p == null || d == null || d <= 0) return null;
    return Posicao(Duration(milliseconds: p), Duration(milliseconds: d));
  }

  static Future<void> gravar(String chave, Duration posicao, Duration duracao) async {
    if (duracao <= Duration.zero) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(chave, '${posicao.inMilliseconds}/${duracao.inMilliseconds}');
  }

  static Future<void> apagar(String chave) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(chave);
  }

  static AcaoAoAbrir decidir(Posicao? p) {
    if (p == null || p.duracao <= Duration.zero) return AcaoAoAbrir.tocarDoInicio;
    if (p.posicao.inMilliseconds >= p.duracao.inMilliseconds * fracaoAssistido) {
      return AcaoAoAbrir.limparETocar;
    }
    return p.posicao > minimo ? AcaoAoAbrir.perguntar : AcaoAoAbrir.tocarDoInicio;
  }
}

/// Grava a posição enquanto o vídeo toca: a cada 10 s e quando o player manda ([salvar]).
class GravadorPosicao {
  GravadorPosicao(this.chave) {
    _timer = Timer.periodic(intervalo, (_) => salvar());
  }

  static const intervalo = Duration(seconds: 10);

  final String chave;
  late final Timer _timer;
  Duration _posicao = Duration.zero;
  Duration _duracao = Duration.zero;
  Duration? _gravada;

  /// O player zera a posição ao abrir e ao fechar a mídia: zeros não contam.
  void atualizar(Duration posicao, Duration duracao) {
    if (posicao > Duration.zero) _posicao = posicao;
    if (duracao > Duration.zero) _duracao = duracao;
  }

  Future<void> salvar() async {
    if (_posicao <= Duration.zero || _duracao <= Duration.zero || _posicao == _gravada) return;
    _gravada = _posicao;
    await PosicaoService.gravar(chave, _posicao, _duracao);
  }

  /// Para o relógio e grava uma última vez.
  Future<void> encerrar() {
    _timer.cancel();
    return salvar();
  }
}
