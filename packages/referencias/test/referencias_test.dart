import 'package:flutter_test/flutter_test.dart';
import 'package:referencias/referencias.dart';

/// Riscos de 36 decêndios a partir de um texto como o do feed.
List<Risco> riscos(String t) => [
  for (final c in t.split('')) Risco.deCodigo(c),
];

// Formato gerado por dados/gerar_referencias.py (valores ilustrativos).
const ufExemplo = {
  'versao': 1,
  'uf': 'MT',
  'gerado_em': '2026-10-19T09:12:00+00:00',
  'safra_zarc': '2026/2027',
  'custos': {
    'soja': {
      'local': 'Sorriso',
      'ano_referencia': 2026,
      'custo_operacional_efetivo_ha': 4100.5,
      'custo_variavel_ha': 3800.0,
      'custo_total_ha': 5200.0,
    },
    'milho': {'local': 'Sorriso'},
  },
  'clima': {
    'ponto': [-12.6, -56.1],
    'meses': [
      {'mes': '2025-10', 'chuva_mm': 120.5, 'temp_media_c': 27.1},
      {'mes': '2025-11', 'chuva_mm': 210.0, 'temp_media_c': 26.0},
      {'mes': 'quebrado', 'chuva_mm': 1.0},
    ],
  },
  'municipios': {
    '5107925': {
      'nome': 'Sorriso',
      'pam': {
        'soja': {
          'ano': 2025,
          'rendimento_kg_ha': 3720,
          'area_colhida_ha': 620000,
          'preco_medio_sc': 118.4,
        },
        'milho': {'ano': 2025, 'rendimento_kg_ha': 0},
      },
      'zarc': {
        'soja': {
          'safra': '2026/2027',
          'riscos': '222---------------------------222222',
        },
        'milho': {'safra': '2026/2027', 'riscos': 'curto'},
      },
    },
    '5103502': {'nome': 'Diamantino'},
  },
};

void main() {
  group('janelas de plantio', () {
    test('janela que atravessa o ano fica inteira', () {
      final r = riscos('222---------------------------222222');
      expect(janelasDePlantio(r), [const Janela(30, 2)]);
      expect(const Janela(30, 2).decendios, 9);
      expect(const Janela(30, 2).descricao, '1º dec. nov a 3º dec. jan');
    });

    test('limite de risco inclui 30%', () {
      final r = riscos('---3322-----------------------------');
      expect(janelasDePlantio(r), [const Janela(5, 6)]);
      expect(janelasDePlantio(r, limite: 30), [const Janela(3, 6)]);
    });

    test('várias janelas em ordem; nenhuma; o ano todo', () {
      expect(janelasDePlantio(riscos('22----2-----------------------------')), [
        const Janela(0, 1),
        const Janela(6, 6),
      ]);
      expect(janelasDePlantio(riscos('-' * 36)), isEmpty);
      expect(janelasDePlantio(riscos('2' * 36)), [const Janela(0, 35)]);
    });

    test('nome do decêndio', () {
      expect(nomeDecendio(0), '1º dec. jan');
      expect(nomeDecendio(29), '3º dec. out');
      expect(const Janela(4, 4).descricao, '2º dec. fev');
    });
  });

  group('leitura do feed', () {
    final uf = DadosUf.fromJson(ufExemplo);

    test('PAM: produtividade em sc/ha e preço médio', () {
      final pam = uf.municipio('5107925')!.pam[CulturaRef.soja]!;
      expect(pam.ano, 2025);
      expect(pam.produtividadeScHa, closeTo(62, 1e-9));
      expect(pam.precoMedioSc, 118.4);
    });

    test('ignora o que veio incompleto', () {
      final m = uf.municipio('5107925')!;
      expect(m.pam.containsKey(CulturaRef.milho), isFalse);
      expect(m.zarc.containsKey(CulturaRef.milho), isFalse);
      expect(uf.custos.containsKey(CulturaRef.milho), isFalse);
      expect(uf.clima!.meses, hasLength(2));
      expect(uf.municipio('5103502')!.pam, isEmpty);
    });

    test('custo, clima e ZARC', () {
      final custo = uf.custos[CulturaRef.soja]!;
      expect(custo.referenciaHa, 5200);
      expect(custo.nomeReferencia, 'custo total');
      expect(custo.sacasParaCobrir(130), closeTo(40, 1e-9));
      expect(custo.sacasParaCobrir(0), isNull);
      expect(uf.clima!.chuvaTotalMm, closeTo(330.5, 1e-9));
      final zarc = uf.municipio('5107925')!.zarc[CulturaRef.soja]!;
      expect(zarc.janelas(), [const Janela(30, 2)]);
    });

    test('busca sem acento nem caixa', () {
      expect(uf.buscar('DIAM').map((m) => m.nome), ['Diamantino']);
      expect(uf.buscar(''), hasLength(2));
      expect(semAcento('São Gabriel do Oeste'), 'sao gabriel do oeste');
    });

    test('recusa versão desconhecida', () {
      expect(
        () => DadosUf.fromJson({...ufExemplo, 'versao': 2}),
        throwsA(isA<FeedInvalido>()),
      );
      expect(
        () => IndiceReferencias.fromJson({'ufs': {}}),
        throwsA(isA<FeedInvalido>()),
      );
    });

    test('índice', () {
      final i = IndiceReferencias.fromJson({
        'versao': 1,
        'gerado_em': '2026-10-19T09:12:00+00:00',
        'fontes': {
          'zarc': {'nome': 'ZARC', 'licenca': 'CC BY', 'url': 'https://x'},
        },
        'ufs': {
          'MT': {'municipios': 141},
          'GO': {'municipios': 246},
        },
      });
      expect(i.siglas, ['GO', 'MT']);
      expect(i.ufs['MT'], 141);
      expect(i.fontes['zarc']!.licenca, 'CC BY');
      expect(i.geradoEm, DateTime.utc(2026, 10, 19, 9, 12));
    });
  });
}
