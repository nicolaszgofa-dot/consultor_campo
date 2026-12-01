import 'zarc.dart';

/// Versão do formato do feed que este pacote entende.
const versaoFeed = 1;

/// Feed em formato que o app não entende (versão nova ou arquivo quebrado).
class FeedInvalido implements Exception {
  final String motivo;

  const FeedInvalido(this.motivo);

  @override
  String toString() => 'FeedInvalido: $motivo';
}

double? _numero(Object? v) => v is num ? v.toDouble() : null;

int? _inteiro(Object? v) => v is num ? v.toInt() : null;

Map<String, dynamic> _mapa(Object? v) =>
    v is Map ? v.cast<String, dynamic>() : const {};

void _conferirVersao(Map<String, dynamic> j) {
  final v = j['versao'];
  if (v != versaoFeed) throw FeedInvalido('versão $v, esperada $versaoFeed');
}

/// Culturas do feed, com a mesma chave do gerador.
enum CulturaRef {
  soja('soja', 'Soja'),
  milho('milho', 'Milho'),
  feijao('feijao', 'Feijão');

  final String chave;
  final String nome;

  const CulturaRef(this.chave, this.nome);
}

class Fonte {
  final String nome;
  final String licenca;
  final String url;

  const Fonte({required this.nome, required this.licenca, required this.url});

  factory Fonte.fromJson(Map<String, dynamic> j) => Fonte(
    nome: j['nome'] as String? ?? '',
    licenca: j['licenca'] as String? ?? '',
    url: j['url'] as String? ?? '',
  );
}

/// indice.json: o que foi gerado e quando.
class IndiceReferencias {
  final DateTime? geradoEm;
  final Map<String, Fonte> fontes;

  /// UF → quantidade de municípios com dados.
  final Map<String, int> ufs;

  const IndiceReferencias({
    required this.geradoEm,
    required this.fontes,
    required this.ufs,
  });

  factory IndiceReferencias.fromJson(Map<String, dynamic> j) {
    _conferirVersao(j);
    return IndiceReferencias(
      geradoEm: DateTime.tryParse(j['gerado_em'] as String? ?? ''),
      fontes: {
        for (final MapEntry(:key, :value) in _mapa(j['fontes']).entries)
          key: Fonte.fromJson(_mapa(value)),
      },
      ufs: {
        for (final MapEntry(:key, :value) in _mapa(j['ufs']).entries)
          key: _inteiro(_mapa(value)['municipios']) ?? 0,
      },
    );
  }

  List<String> get siglas => ufs.keys.toList()..sort();
}

/// Última PAM publicada do município.
class Pam {
  final int ano;
  final double rendimentoKgHa;
  final double? areaColhidaHa;

  /// Valor da produção ÷ produção, em R$ por saca de 60 kg. É o preço médio
  /// recebido no ano, não a cotação do dia.
  final double? precoMedioSc;

  const Pam({
    required this.ano,
    required this.rendimentoKgHa,
    this.areaColhidaHa,
    this.precoMedioSc,
  });

  double get produtividadeScHa => rendimentoKgHa / 60;

  static Pam? fromJson(Map<String, dynamic> j) {
    final ano = _inteiro(j['ano']);
    final rendimento = _numero(j['rendimento_kg_ha']);
    if (ano == null || rendimento == null || rendimento <= 0) return null;
    final preco = _numero(j['preco_medio_sc']);
    return Pam(
      ano: ano,
      rendimentoKgHa: rendimento,
      areaColhidaHa: _numero(j['area_colhida_ha']),
      precoMedioSc: preco != null && preco > 0 ? preco : null,
    );
  }
}

/// Risco ZARC por decêndio: o menor publicado entre os solos e ciclos do
/// município (melhor caso).
class Zarc {
  final String safra;
  final List<Risco> riscos;

  const Zarc({required this.safra, required this.riscos});

  static Zarc? fromJson(Map<String, dynamic> j) {
    final texto = j['riscos'];
    if (texto is! String || texto.length != 36) return null;
    return Zarc(
      safra: j['safra'] as String? ?? '',
      riscos: [for (final c in texto.split('')) Risco.deCodigo(c)],
    );
  }

  List<Janela> janelas({int limite = 20}) =>
      janelasDePlantio(riscos, limite: limite);
}

class Municipio {
  final String codigo;
  final String nome;
  final Map<CulturaRef, Pam> pam;
  final Map<CulturaRef, Zarc> zarc;

  const Municipio({
    required this.codigo,
    required this.nome,
    this.pam = const {},
    this.zarc = const {},
  });

  factory Municipio.fromJson(String codigo, Map<String, dynamic> j) {
    Map<CulturaRef, T> porCultura<T>(
      Object? v,
      T? Function(Map<String, dynamic>) ler,
    ) {
      final m = _mapa(v);
      return {
        for (final c in CulturaRef.values)
          if (ler(_mapa(m[c.chave])) case final T valor) c: valor,
      };
    }

    return Municipio(
      codigo: codigo,
      nome: j['nome'] as String? ?? codigo,
      pam: porCultura(j['pam'], Pam.fromJson),
      zarc: porCultura(j['zarc'], Zarc.fromJson),
    );
  }
}

/// Custo de produção CONAB por hectare, de uma referência da UF.
class Custo {
  final String local;
  final int? anoReferencia;
  final double? custoOperacionalEfetivoHa;
  final double? custoVariavelHa;
  final double? custoTotalHa;

  const Custo({
    required this.local,
    this.anoReferencia,
    this.custoOperacionalEfetivoHa,
    this.custoVariavelHa,
    this.custoTotalHa,
  });

  static Custo? fromJson(Map<String, dynamic> j) {
    final c = Custo(
      local: j['local'] as String? ?? '',
      anoReferencia: _inteiro(j['ano_referencia']),
      custoOperacionalEfetivoHa: _numero(j['custo_operacional_efetivo_ha']),
      custoVariavelHa: _numero(j['custo_variavel_ha']),
      custoTotalHa: _numero(j['custo_total_ha']),
    );
    return c.custoTotalHa == null && c.custoOperacionalEfetivoHa == null
        ? null
        : c;
  }

  /// Custo total; sem ele, o operacional efetivo.
  double get referenciaHa => custoTotalHa ?? custoOperacionalEfetivoHa!;

  String get nomeReferencia =>
      custoTotalHa != null ? 'custo total' : 'custo operacional efetivo';

  /// Sacas por hectare que pagam o custo de referência ao preço dado.
  double? sacasParaCobrir(double precoSc) =>
      precoSc > 0 ? referenciaHa / precoSc : null;
}

class MesClima {
  final int ano;
  final int mes;
  final double? chuvaMm;
  final double? tempMediaC;

  const MesClima({
    required this.ano,
    required this.mes,
    this.chuvaMm,
    this.tempMediaC,
  });
}

/// Chuva mensal dos últimos 12 meses no ponto representativo da UF.
class Clima {
  final List<MesClima> meses;

  const Clima(this.meses);

  static Clima? fromJson(Map<String, dynamic> j) {
    final lista = j['meses'];
    if (lista is! List) return null;
    final meses = <MesClima>[
      for (final m in lista.map(_mapa))
        if ((m['mes'] as String? ?? '').split('-') case [final a, final b])
          if ((int.tryParse(a), int.tryParse(b)) case (
            final int ano,
            final int mes,
          ))
            MesClima(
              ano: ano,
              mes: mes,
              chuvaMm: _numero(m['chuva_mm']),
              tempMediaC: _numero(m['temp_media_c']),
            ),
    ];
    return meses.isEmpty ? null : Clima(meses);
  }

  /// Soma da chuva nos meses com dado.
  double get chuvaTotalMm => meses.fold(0, (s, m) => s + (m.chuvaMm ?? 0));
}

/// `uf/<UF>.json`.
class DadosUf {
  final String uf;
  final DateTime? geradoEm;
  final Map<CulturaRef, Custo> custos;
  final Clima? clima;

  /// Em ordem alfabética, como no arquivo.
  final List<Municipio> municipios;

  const DadosUf({
    required this.uf,
    required this.geradoEm,
    required this.custos,
    required this.clima,
    required this.municipios,
  });

  factory DadosUf.fromJson(Map<String, dynamic> j) {
    _conferirVersao(j);
    final custos = _mapa(j['custos']);
    return DadosUf(
      uf: j['uf'] as String? ?? '',
      geradoEm: DateTime.tryParse(j['gerado_em'] as String? ?? ''),
      custos: {
        for (final c in CulturaRef.values)
          if (Custo.fromJson(_mapa(custos[c.chave])) case final Custo custo)
            c: custo,
      },
      clima: Clima.fromJson(_mapa(j['clima'])),
      municipios: [
        for (final MapEntry(:key, :value) in _mapa(j['municipios']).entries)
          Municipio.fromJson(key, _mapa(value)),
      ],
    );
  }

  Municipio? municipio(String? codigo) {
    for (final m in municipios) {
      if (m.codigo == codigo) return m;
    }
    return null;
  }

  /// Municípios cujo nome contém o texto, sem diferenciar acento nem caixa.
  List<Municipio> buscar(String texto) {
    final t = semAcento(texto.trim());
    if (t.isEmpty) return municipios;
    return [
      for (final m in municipios)
        if (semAcento(m.nome).contains(t)) m,
    ];
  }
}

const _acentos = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', //
  'é': 'e', 'ê': 'e', 'è': 'e', 'ë': 'e', //
  'í': 'i', 'î': 'i', 'ì': 'i', 'ï': 'i', //
  'ó': 'o', 'ô': 'o', 'õ': 'o', 'ò': 'o', 'ö': 'o', //
  'ú': 'u', 'û': 'u', 'ù': 'u', 'ü': 'u', //
  'ç': 'c', 'ñ': 'n',
};

String semAcento(String t) =>
    t.toLowerCase().split('').map((c) => _acentos[c] ?? c).join();
