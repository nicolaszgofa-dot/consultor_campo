import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:referencias/referencias.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Baixar = Future<String> Function(Uri uri);

/// Site publicado; `--dart-define=DADOS_URL=...` troca (ex.: servidor local).
const _siteDados = String.fromEnvironment(
  'DADOS_URL',
  defaultValue: 'https://nicolaszgofa-dot.github.io/consultor_campo/dados/',
);

Future<String> _baixarHttp(Uri uri) async {
  final r = await http.get(uri).timeout(const Duration(seconds: 10));
  if (r.statusCode != 200) throw http.ClientException('HTTP ${r.statusCode}');
  return utf8.decode(r.bodyBytes);
}

/// Lê o feed de dados de referência (dados/README.md). Busca na rede e guarda
/// uma cópia no aparelho; sem internet, usa a última cópia.
class FonteReferencias {
  final Uri base;
  final Baixar baixar;

  FonteReferencias({Uri? base, Baixar? baixar})
    : base = base ?? _baseDoSite(),
      baixar = baixar ?? _baixarHttp;

  /// No navegador, a mesma origem do app (o feed é publicado junto, sem
  /// CORS); no aparelho, o site publicado.
  static Uri _baseDoSite() => kIsWeb && !const bool.hasEnvironment('DADOS_URL')
      ? Uri.base.resolve('dados/')
      : Uri.parse(_siteDados);

  Future<IndiceReferencias> indice() =>
      _ler('indice.json', IndiceReferencias.fromJson);

  Future<DadosUf> uf(String sigla) => _ler('uf/$sigla.json', DadosUf.fromJson);

  Future<T> _ler<T>(
    String caminho,
    T Function(Map<String, dynamic>) ler,
  ) async {
    final chave = 'referencias.v$versaoFeed.$caminho';
    try {
      final texto = await baixar(base.resolve(caminho));
      final valor = ler(jsonDecode(texto) as Map<String, dynamic>);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(chave, texto);
      } catch (_) {
        // Sem onde guardar: segue com o valor da rede.
      }
      return valor;
    } catch (_) {
      final prefs = await SharedPreferences.getInstance();
      final salvo = prefs.getString(chave);
      if (salvo == null) rethrow;
      return ler(jsonDecode(salvo) as Map<String, dynamic>);
    }
  }
}

/// Município escolhido na tela Mercado, lembrado no aparelho.
class RegiaoEstado extends ChangeNotifier {
  static const _chaveUf = 'regiao.uf';
  static const _chaveMunicipio = 'regiao.municipio';

  final FonteReferencias fonte;

  RegiaoEstado({FonteReferencias? fonte}) : fonte = fonte ?? FonteReferencias();

  DadosUf? dados;
  String? _codigo;
  bool carregando = false;

  /// Por que os dados não vieram (sem internet e sem cópia salva).
  String? erro;
  bool _carregou = false;

  Municipio? get municipio => dados?.municipio(_codigo);

  String? get uf => dados?.uf;

  Pam? pam(CulturaRef c) => municipio?.pam[c];

  Zarc? zarc(CulturaRef c) => municipio?.zarc[c];

  Custo? custo(CulturaRef c) => dados?.custos[c];

  /// Volta à escolha salva no aparelho. Só na primeira chamada.
  Future<void> carregar() async {
    if (_carregou) return;
    _carregou = true;
    String? uf;
    try {
      final prefs = await SharedPreferences.getInstance();
      uf = prefs.getString(_chaveUf);
      _codigo = prefs.getString(_chaveMunicipio);
    } catch (_) {
      return;
    }
    if (uf == null || _codigo == null) return;
    carregando = true;
    notifyListeners();
    try {
      dados = await fonte.uf(uf);
      erro = null;
    } catch (_) {
      erro = 'Sem internet e sem dados salvos para $uf.';
    }
    carregando = false;
    notifyListeners();
  }

  Future<void> escolher(DadosUf dadosUf, Municipio m) async {
    _carregou = true;
    dados = dadosUf;
    _codigo = m.codigo;
    erro = null;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_chaveUf, dadosUf.uf);
      await prefs.setString(_chaveMunicipio, m.codigo);
    } catch (_) {
      // Escolha vale só nesta sessão.
    }
  }
}

/// Região escolhida no app inteiro.
final regiaoCliente = RegiaoEstado();
