import 'dart:convert';

import 'package:consultor_campo/main.dart';
import 'package:consultor_campo/mercado/mercado_page.dart';
import 'package:consultor_campo/mercado/regiao_estado.dart';
import 'package:consultor_campo/tema.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:referencias/referencias.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Formato de dados/gerar_referencias.py (valores ilustrativos).
const indice = {
  'versao': 1,
  'gerado_em': '2026-10-19T09:12:00+00:00',
  'fontes': {},
  'ufs': {
    'MT': {'municipios': 2},
  },
};

const mt = {
  'versao': 1,
  'uf': 'MT',
  'gerado_em': '2026-10-19T09:12:00+00:00',
  'custos': {
    'soja': {
      'local': 'Sorriso',
      'ano_referencia': 2026,
      'custo_operacional_efetivo_ha': 4000,
      'custo_total_ha': 5000,
    },
  },
  'clima': {
    'meses': [
      {'mes': '2025-11', 'chuva_mm': 210.0},
      {'mes': '2025-12', 'chuva_mm': 260.0},
    ],
  },
  'municipios': {
    '5103502': {'nome': 'Diamantino'},
    '5107925': {
      'nome': 'Sorriso',
      'pam': {
        'soja': {
          'ano': 2025,
          'rendimento_kg_ha': 3720,
          'area_colhida_ha': 620000,
          'preco_medio_sc': 125,
        },
      },
      'zarc': {
        'soja': {
          'safra': '2026/2027',
          'riscos': '222---------------------------222222',
        },
      },
    },
  },
};

/// Servidor falso: responde o feed acima ou falha (sem internet).
class Rede {
  bool online = true;
  final pedidos = <String>[];

  Future<String> baixar(Uri uri) async {
    pedidos.add(uri.path);
    if (!online) throw Exception('sem internet');
    if (uri.path.endsWith('indice.json')) return jsonEncode(indice);
    if (uri.path.endsWith('uf/MT.json')) return jsonEncode(mt);
    throw Exception('404');
  }

  FonteReferencias fonte() => FonteReferencias(
    base: Uri.parse('https://exemplo.test/dados/'),
    baixar: baixar,
  );
}

Future<RegiaoEstado> regiaoEmSorriso(Rede rede) async {
  final r = RegiaoEstado(fonte: rede.fonte());
  final dados = await r.fonte.uf('MT');
  await r.escolher(dados, dados.municipio('5107925')!);
  return r;
}

void telaAlta(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> abrir(WidgetTester tester, RegiaoEstado estado) {
  return tester.pumpWidget(
    MaterialApp(
      theme: temaConsultor(),
      home: MercadoPage(estado: estado),
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('fonte', () {
    test('sem internet usa a última cópia salva', () async {
      final rede = Rede();
      final fonte = rede.fonte();
      expect((await fonte.uf('MT')).municipios, hasLength(2));
      expect(rede.pedidos, ['/dados/uf/MT.json']);

      rede.online = false;
      final salvo = await fonte.uf('MT');
      expect(salvo.municipio('5107925')!.nome, 'Sorriso');
    });

    test('sem internet e sem cópia, avisa o erro', () async {
      final rede = Rede()..online = false;
      await expectLater(rede.fonte().indice(), throwsException);
    });
  });

  group('região', () {
    test('a escolha volta ao abrir o app de novo', () async {
      final rede = Rede();
      await regiaoEmSorriso(rede);

      final outra = RegiaoEstado(fonte: rede.fonte());
      await outra.carregar();
      expect(outra.municipio!.nome, 'Sorriso');
      expect(outra.uf, 'MT');
      expect(outra.pam(CulturaRef.soja)!.produtividadeScHa, closeTo(62, 1e-9));
      expect(outra.custo(CulturaRef.soja)!.custoTotalHa, 5000);
    });

    test('sem internet e sem cópia mostra o motivo', () async {
      SharedPreferences.setMockInitialValues({
        'regiao.uf': 'MT',
        'regiao.municipio': '5107925',
      });
      final rede = Rede()..online = false;
      final r = RegiaoEstado(fonte: rede.fonte());
      await r.carregar();
      expect(r.municipio, isNull);
      expect(r.erro, contains('MT'));
    });
  });

  group('tela', () {
    testWidgets('o menu abre o Mercado', (tester) async {
      telaAlta(tester);
      await tester.pumpWidget(const ConsultorCampoApp());
      await tester.tap(find.text('Mercado'));
      await tester.pumpAndSettle();
      expect(find.byType(MercadoPage), findsOneWidget);
      expect(find.text('Escolher município'), findsOneWidget);
    });

    testWidgets('escolhe o município na lista', (tester) async {
      telaAlta(tester);
      final estado = RegiaoEstado(fonte: Rede().fonte());
      await abrir(tester, estado);
      await tester.tap(find.text('Escolher município'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('MT').last);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'sorr');
      await tester.pump();
      expect(find.text('Diamantino'), findsNothing);
      await tester.tap(find.text('Sorriso'));
      await tester.pumpAndSettle();
      expect(find.text('Sorriso – MT'), findsOneWidget);
    });

    testWidgets('mostra produção, custo, ZARC e chuva', (tester) async {
      telaAlta(tester);
      final estado = await tester.runAsync(() => regiaoEmSorriso(Rede()));
      await abrir(tester, estado!);

      expect(find.text('Sorriso – MT'), findsOneWidget);
      expect(find.text('IBGE PAM 2025'), findsOneWidget);
      expect(find.text('62,0 sc/ha'), findsOneWidget);
      expect(find.text('620.000 ha'), findsOneWidget);
      expect(find.text('R\$ 125,00/sc'), findsOneWidget);

      expect(find.text('CONAB · Sorriso-MT, 2026'), findsOneWidget);
      expect(find.text('R\$ 5.000/ha'), findsOneWidget);
      // 5.000 ÷ 125 = 40 sc/ha.
      expect(
        find.textContaining('custo total se paga com 40,0 sc/ha'),
        findsOneWidget,
      );

      expect(find.text('1º dec. nov a 3º dec. jan'), findsOneWidget);
      expect(find.text('470 mm'), findsOneWidget);
    });

    testWidgets('cultura sem dados avisa em cada parte', (tester) async {
      telaAlta(tester);
      final estado = await tester.runAsync(() => regiaoEmSorriso(Rede()));
      await abrir(tester, estado!);
      await tester.tap(find.text('Milho'));
      await tester.pump();
      expect(find.text('Sem produção de Milho na última PAM.'), findsOneWidget);
      expect(
        find.text('A CONAB não publica custo de Milho para MT.'),
        findsOneWidget,
      );
      expect(
        find.text('Sem zoneamento de Milho no município.'),
        findsOneWidget,
      );
    });
  });
}
