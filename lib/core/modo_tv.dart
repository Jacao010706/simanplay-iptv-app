import '../utils/tv_utils.dart';

/// Android TV / TV box / Fire TV, lido uma vez na abertura (a grade de capas usa colunas fixas).
class ModoTv {
  static bool tv = false;

  static Future<void> iniciar() async {
    tv = await TvUtils.isAndroidTV();
  }
}
