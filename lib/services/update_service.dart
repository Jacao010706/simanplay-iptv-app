import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_config.dart';
import '../core/erros.dart';
import '../core/plataforma.dart';
import '../core/release_notes.dart';
import '../core/update_check.dart';
import 'atualizacao_windows.dart';
import 'license_service.dart';

// Chave para registrar quando o diálogo de migração foi exibido (máx. 1x por dia).
const _kUltimaMigracao = 'migracao_dialog_last_shown_ms';

/// Chave global do Navigator: permite mostrar avisos em qualquer tela.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

const Color _primary = Color(AppConfig.primaryColor);
const Color _surface = Color(AppConfig.surfaceColor);

class UpdateService {
  static bool _started = false;

  /// Chamado uma vez ao abrir o app (main.dart). Espera a tela inicial
  /// assentar, mostra as novidades (se o app acabou de ser atualizado)
  /// e depois verifica se existe versao mais nova no servidor.
  static Future<void> runStartupChecks() async {
    if (_started) return;
    _started = true;
    await Future.delayed(const Duration(seconds: 4));
    await _showReleaseNotesIfNeeded();
    // PC: aviso de nova versão (JSON público); o atualizador de APK é só do Android
    if (Plataforma.windows) {
      await AtualizacaoWindows.verificar(() => appNavigatorKey.currentContext);
      return;
    }
    if (!Plataforma.atualizadorApk) return;
    final ctx = appNavigatorKey.currentContext;
    if (ctx != null && ctx.mounted) await checkForUpdate(ctx);
  }

  static Future<void> _showReleaseNotesIfNeeded() async {
    // buildNumber 0 = build local de teste (nao veio do CI)
    if (AppConfig.buildNumber <= 0 || ReleaseNotes.items.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastSeen = prefs.getInt('last_seen_build') ?? 0;
      if (lastSeen == AppConfig.buildNumber) return;
      await prefs.setInt('last_seen_build', AppConfig.buildNumber);
      final ctx = appNavigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      await showDialog(
        context: ctx,
        builder: (dCtx) => AlertDialog(
          backgroundColor: _surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(children: [
            Icon(Icons.auto_awesome, color: _primary),
            SizedBox(width: 10),
            Expanded(
              child: Text('App atualizado!',
                  style: TextStyle(color: Colors.white, fontSize: 16)),
            ),
          ]),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Novidades desta versao:',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 10),
                for (final item in ReleaseNotes.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('•  ', style: TextStyle(color: _primary, fontSize: 14)),
                        Expanded(
                          child: Text(item,
                              style: const TextStyle(color: Colors.white, fontSize: 13)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            ElevatedButton(
              autofocus: true, // controle remoto da TV ja cai neste botao
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.of(dCtx).pop(),
              child: const Text('OK',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
    } catch (_) {}
  }

  static const _canal = MethodChannel('primetv/device');

  /// Dados do app instalado (pacote, versionCode e certificados de assinatura).
  static Future<ApkInfo> _instalado() async =>
      ApkInfo.fromMap(await _canal.invokeMethod('apkInfo') as Map);

  /// Verifica nova versão DESTE app (revendedor + applicationId) ao abrir o app.
  /// Se houver, exibe dialog com download automático e instalação.
  static Future<void> checkForUpdate(BuildContext context) async {
    if (AppConfig.resellerUsername.isEmpty) return;

    try {
      final instalado = await _instalado();
      final uri = Uri.parse(
        '${AppConfig.backendUrl}/app/versao'
        '?revendedor=${Uri.encodeComponent(AppConfig.resellerUsername)}'
        '&application_id=${Uri.encodeComponent(instalado.package)}',
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return;

      final versao = VersaoServidor.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
      if (!context.mounted) return;
      if (deveOferecer(versao, instalado)) {
        _showUpdateDialog(context, versao, instalado);
      } else if (temMigracao(versao)) {
        await _mostrarMigracaoSeDevido(context, versao);
      }
    } catch (_) {
      // Sem Internet, backend indisponível ou build local sem o canal nativo: segue sem interromper
    }
  }

  static Future<void> _mostrarMigracaoSeDevido(BuildContext ctx, VersaoServidor versao) async {
    if (Platform.isWindows) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final ultimo = prefs.getInt(_kUltimaMigracao) ?? 0;
      final agora = DateTime.now().millisecondsSinceEpoch;
      if (agora - ultimo < const Duration(hours: 24).inMilliseconds) return;
      await prefs.setInt(_kUltimaMigracao, agora);
      if (!ctx.mounted) return;
      showDialog(
        context: ctx,
        barrierDismissible: false,
        builder: (dCtx) => _MigracaoDialog(versao: versao),
      );
    } catch (_) {}
  }

  static void _showUpdateDialog(BuildContext ctx, VersaoServidor versao, ApkInfo instalado) {
    showDialog(
      context: ctx,
      barrierDismissible: false,
      builder: (dialogCtx) => _UpdateDialog(versao: versao, instalado: instalado),
    );
  }
}

class _UpdateDialog extends StatefulWidget {
  final VersaoServidor versao;
  final ApkInfo instalado;
  const _UpdateDialog({required this.versao, required this.instalado});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  double? _progress; // null = aguardando confirmação, 0-1 = baixando
  String? _error;

  Future<void> _downloadAndInstall() async {
    setState(() { _progress = 0; _error = null; });

    try {
      final dir = await getTemporaryDirectory();
      final filePath = '${dir.path}/app_update.apk';
      final file = File(filePath);
      if (await file.exists()) await file.delete();

      final dio = Dio();
      await dio.download(
        widget.versao.apkUrl,
        filePath,
        onReceiveProgress: (received, total) {
          if (total > 0 && mounted) {
            setState(() => _progress = received / total);
          }
        },
      );

      if (!mounted) return;

      // Confere hash, pacote, assinatura e versão antes de abrir o instalador
      final baixado = ApkInfo.fromMap(
          await UpdateService._canal.invokeMethod('apkInfo', {'path': filePath}) as Map);
      final motivo = motivoRecusa(
          anunciada: widget.versao, instalado: widget.instalado, baixado: baixado);
      if (motivo != null) {
        try { await file.delete(); } catch (_) {}
        if (mounted) setState(() { _error = motivo; _progress = null; });
        return;
      }
      if (!mounted) return;
      setState(() => _progress = 1.0);

      // Abre o instalador do sistema (mostra dialog "Instalar?" ao usuário)
      try {
        await UpdateService._canal.invokeMethod('installApk', {'path': filePath});
        if (mounted) Navigator.of(context).pop();
      } on PlatformException catch (e) {
        if (mounted) {
          setState(() { _error = 'Não foi possível abrir o instalador: ${e.message}'; _progress = null; });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() { _error = 'Falha no download: ${mensagemDeErro(e)}'; _progress = null; });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDownloading = _progress != null && _progress! < 1.0;
    final isDone = _progress == 1.0;

    return PopScope(
      canPop: _progress == null,
      child: AlertDialog(
        backgroundColor: _surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(children: [
          Icon(
            isDone ? Icons.check_circle : Icons.system_update,
            color: _primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isDownloading
                  ? 'Baixando atualização...'
                  : isDone
                      ? 'Pronto para instalar'
                      : 'Nova versão disponível',
              style: const TextStyle(color: Colors.white, fontSize: 15),
            ),
          ),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_progress == null && _error == null) ...[
              Text(
                'Uma nova versão do app está disponível, com melhorias e correções.\n\n'
                'A atualização é baixada e instalada aqui mesmo, em poucos segundos.',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
            if (isDownloading) ...[
              Text(
                '${(_progress! * 100).toStringAsFixed(0)}%',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _progress,
                  backgroundColor: Colors.white12,
                  valueColor: const AlwaysStoppedAnimation<Color>(_primary),
                  minHeight: 8,
                ),
              ),
            ],
            if (isDone)
              const Text(
                'Download concluído. Confirme a instalação na tela seguinte.',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            if (_error != null) ...[
              Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              const SizedBox(height: 4),
              TextButton(
                onPressed: _downloadAndInstall,
                child: const Text('Tentar novamente',
                    style: TextStyle(color: _primary)),
              ),
            ],
          ],
        ),
        actions: _progress == null
            ? [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Mais tarde',
                      style: TextStyle(color: Colors.white54)),
                ),
                ElevatedButton.icon(
                  autofocus: true,
                  icon: const Icon(Icons.download, color: Colors.white, size: 18),
                  label: const Text('Atualizar agora',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _downloadAndInstall,
                ),
              ]
            : null,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Diálogo de migração: instala o app novo (packageId diferente)
// ---------------------------------------------------------------------------

class _MigracaoDialog extends StatefulWidget {
  final VersaoServidor versao;
  const _MigracaoDialog({required this.versao});

  @override
  State<_MigracaoDialog> createState() => _MigracaoDialogState();
}

enum _MigStep { confirmacao, semPermissao, baixando, instalando, instalado, erro }

class _MigracaoDialogState extends State<_MigracaoDialog> {
  _MigStep _step = _MigStep.confirmacao;
  double _progress = 0;
  String _erro = '';

  static const _canal = MethodChannel('primetv/device');

  String get _instrucoesFire =>
      'Configurações › Minha Fire TV › Opções do desenvolvedor › '
      'Instalar apps desconhecidos › ${AppConfig.appName} › Ligado\n\n'
      'Em outros Android: Configurações › Aplicativos › '
      '${AppConfig.appName} › Instalar apps desconhecidos › Permitir';

  Future<void> _instalar() async {
    try {
      final pode = await _canal.invokeMethod<bool>('canRequestPackageInstalls') ?? false;
      if (!pode) {
        if (mounted) setState(() => _step = _MigStep.semPermissao);
        return;
      }
    } catch (_) {}

    setState(() { _step = _MigStep.baixando; _progress = 0; _erro = ''; });
    try {
      final dir = await getTemporaryDirectory();
      final filePath = '${dir.path}/migracao_novo.apk';
      final file = File(filePath);
      if (await file.exists()) await file.delete();

      final dio = Dio();
      await dio.download(
        widget.versao.migrarApkUrl,
        filePath,
        onReceiveProgress: (recv, total) {
          if (total > 0 && mounted) setState(() => _progress = recv / total);
        },
      );

      if (!mounted) return;
      setState(() => _step = _MigStep.instalando);

      final baixado = ApkInfo.fromMap(
          await _canal.invokeMethod('apkInfo', {'path': filePath}) as Map);
      final motivo = motivoRecusaMigracao(anunciada: widget.versao, baixado: baixado);
      if (motivo != null) {
        try { await file.delete(); } catch (_) {}
        if (mounted) setState(() { _step = _MigStep.erro; _erro = motivo; });
        return;
      }

      await _canal.invokeMethod('installApk', {'path': filePath});
      if (mounted) setState(() => _step = _MigStep.instalado);
    } catch (e) {
      if (mounted) setState(() { _step = _MigStep.erro; _erro = 'Falha: $e'; });
    }
  }

  Future<void> _abrirConfiguracoes() async {
    try { await _canal.invokeMethod('openInstallUnknownAppsSettings'); } catch (_) {}
  }

  Future<void> _abrirAppNovo() async {
    try {
      final code = LicenseService.current?.deviceCode ?? '';
      final key  = LicenseService.current?.deviceKey  ?? '';
      await _canal.invokeMethod('openApp', {
        'package':              widget.versao.novoApplicationId,
        'migrar_device_code':   code,
        'migrar_device_key':    key,
      });
    } catch (_) {}
  }

  Future<void> _removerEsteApp() async {
    try { await _canal.invokeMethod('deleteThisApp'); } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.versao.migrarMensagem.isNotEmpty
        ? widget.versao.migrarMensagem
        : 'O Sofae mudou! Instale a versão nova para continuar aproveitando. '
          'Sua ativação e suas listas continuam.';

    return PopScope(
      canPop: _step == _MigStep.confirmacao || _step == _MigStep.semPermissao || _step == _MigStep.instalado || _step == _MigStep.erro,
      child: AlertDialog(
        backgroundColor: _surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(children: [
          Icon(_step == _MigStep.instalado ? Icons.check_circle : Icons.system_update_alt,
              color: _primary),
          const SizedBox(width: 10),
          Expanded(child: Text(
            _step == _MigStep.instalado ? 'App novo instalado!' :
            _step == _MigStep.baixando  ? 'Baixando...' :
            _step == _MigStep.instalando ? 'Instalando...' :
            _step == _MigStep.semPermissao ? 'Permissão necessária' :
            _step == _MigStep.erro ? 'Erro na instalação' : 'Atualização importante',
            style: const TextStyle(color: Colors.white, fontSize: 15),
          )),
        ]),
        content: _buildContent(msg),
        actions: _buildActions(),
      ),
    );
  }

  Widget _buildContent(String msg) {
    switch (_step) {
      case _MigStep.confirmacao:
        return Text(msg, style: const TextStyle(color: Colors.white70, fontSize: 13));
      case _MigStep.semPermissao:
        return Text(
          'Para instalar o app novo, permita que ${AppConfig.appName} instale apps:\n\n$_instrucoesFire',
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        );
      case _MigStep.baixando:
        return Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${(_progress * 100).toStringAsFixed(0)}%',
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: _progress,
              backgroundColor: Colors.white12,
              valueColor: const AlwaysStoppedAnimation<Color>(_primary),
              minHeight: 8,
            ),
          ),
        ]);
      case _MigStep.instalando:
        return const Text('Verificando o arquivo. Confirme a instalação na próxima tela.',
            style: TextStyle(color: Colors.white70, fontSize: 13));
      case _MigStep.instalado:
        return const Text('Abra o app novo e, se quiser, remova este.',
            style: TextStyle(color: Colors.white70, fontSize: 13));
      case _MigStep.erro:
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_erro, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
          const SizedBox(height: 4),
          TextButton(
            onPressed: _instalar,
            child: const Text('Tentar novamente', style: TextStyle(color: _primary)),
          ),
        ]);
    }
  }

  List<Widget>? _buildActions() {
    switch (_step) {
      case _MigStep.confirmacao:
        return [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Depois', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton.icon(
            autofocus: true,
            icon: const Icon(Icons.download, color: Colors.white, size: 18),
            label: const Text('Instalar agora',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: _primary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: _instalar,
          ),
        ];
      case _MigStep.semPermissao:
        return [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fechar', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            autofocus: true,
            style: ElevatedButton.styleFrom(
              backgroundColor: _primary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: _abrirConfiguracoes,
            child: const Text('Abrir configurações',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ];
      case _MigStep.instalado:
        return [
          TextButton(
            onPressed: _removerEsteApp,
            child: const Text('Remover este app', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            autofocus: true,
            style: ElevatedButton.styleFrom(
              backgroundColor: _primary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () { _abrirAppNovo(); Navigator.of(context).pop(); },
            child: const Text('Abrir o novo app',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ];
      case _MigStep.erro:
        return [
          ElevatedButton(
            autofocus: true,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white12,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fechar', style: TextStyle(color: Colors.white)),
          ),
        ];
      default:
        return null;
    }
  }
}
