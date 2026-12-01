import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:referencias/referencias.dart';

import '../configurador/configurador_widgets.dart';
import '../tema.dart';
import '../ui/componentes.dart';
import '../ui/formatos.dart';
import 'regiao_estado.dart';

/// Informações públicas do município do cliente: produção e preço médio
/// (IBGE), custo de produção (CONAB), janela de plantio (ZARC) e chuva
/// (NASA POWER). Só consulta: não preenche as outras funcionalidades.
class MercadoPage extends StatefulWidget {
  final RegiaoEstado? estado;

  const MercadoPage({super.key, this.estado});

  @override
  State<MercadoPage> createState() => _MercadoPageState();
}

class _MercadoPageState extends State<MercadoPage> {
  late final RegiaoEstado _estado = widget.estado ?? regiaoCliente;
  var _cultura = CulturaRef.soja;

  @override
  void initState() {
    super.initState();
    _estado.carregar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const CabecalhoFluxo(titulo: 'Mercado'),
          Expanded(
            child: ListenableBuilder(
              listenable: _estado,
              builder: (context, _) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    children: _conteudo(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _conteudo() {
    final e = _estado;
    final m = e.municipio;
    final espaco = const SizedBox(height: 12);
    return [
      _CartaoMunicipio(estado: e),
      if (m != null) ...[
        espaco,
        Seletor<CulturaRef>(
          opcoes: CulturaRef.values,
          selecionada: _cultura,
          rotulo: (c) => c.nome,
          aoEscolher: (c) => setState(() => _cultura = c),
        ),
        espaco,
        _Producao(pam: e.pam(_cultura), cultura: _cultura),
        espaco,
        _CustoProducao(
          custo: e.custo(_cultura),
          pam: e.pam(_cultura),
          uf: e.uf ?? '',
          cultura: _cultura,
        ),
        espaco,
        _JanelaPlantio(zarc: e.zarc(_cultura), cultura: _cultura),
        if (e.dados?.clima case final clima?) ...[
          espaco,
          _Chuva(clima: clima, uf: e.uf ?? ''),
        ],
        espaco,
        Text(
          'Fontes públicas de uso livre, coletadas pelo agrobr'
          '${e.dados?.geradoEm == null ? '' : ' em ${dataBr(e.dados!.geradoEm!.toLocal())}'}'
          '. IBGE e CONAB publicam com atraso: são referências da região, '
          'não números da fazenda.',
          style: const TextStyle(fontSize: 12, color: Cores.textoSecundario),
        ),
      ],
    ];
  }
}

class _CartaoMunicipio extends StatelessWidget {
  final RegiaoEstado estado;

  const _CartaoMunicipio({required this.estado});

  @override
  Widget build(BuildContext context) {
    final m = estado.municipio;
    return CartaoBranco(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: RotuloSecao('Município')),
              if (m != null)
                TextButton.icon(
                  onPressed: () => abrirEscolhaMunicipio(context, estado),
                  icon: const Icon(Icons.place_outlined),
                  label: const Text('Trocar'),
                ),
            ],
          ),
          if (estado.carregando)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(),
            )
          else if (estado.erro != null)
            Aviso(estado.erro!, tipo: TipoAviso.atencao)
          else if (m == null) ...[
            const SizedBox(height: 4),
            const Text(
              'Escolha o município do cliente para ver a produção, o preço '
              'médio, o custo de produção, a janela de plantio e a chuva da '
              'região.',
              style: TextStyle(fontSize: 15, color: Cores.textoSecundario),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => abrirEscolhaMunicipio(context, estado),
              icon: const Icon(Icons.place_outlined),
              label: const Text('Escolher município'),
            ),
          ] else
            Text(
              '${m.nome} – ${estado.uf}',
              style: const TextStyle(
                fontFamily: fonteTitulo,
                fontSize: 28,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}

/// Cartão com título, fonte do dado e conteúdo.
class _Secao extends StatelessWidget {
  final String titulo;
  final String fonte;
  final List<Widget> filhos;

  const _Secao({
    required this.titulo,
    required this.fonte,
    required this.filhos,
  });

  @override
  Widget build(BuildContext context) {
    return CartaoBranco(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          Text(
            fonte,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Cores.verdeTexto,
            ),
          ),
          const SizedBox(height: 12),
          ...filhos,
        ],
      ),
    );
  }
}

/// Indicadores lado a lado; quebram linha no celular.
class _Indicadores extends StatelessWidget {
  final List<(String, String)> itens;

  const _Indicadores(this.itens);

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 24,
      runSpacing: 12,
      children: [
        for (final (rotulo, valor) in itens)
          SizedBox(
            width: 170,
            child: Indicador(rotulo: rotulo, valor: valor),
          ),
      ],
    );
  }
}

class _Nota extends StatelessWidget {
  final String texto;

  const _Nota(this.texto);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        texto,
        style: const TextStyle(fontSize: 13, color: Cores.textoSecundario),
      ),
    );
  }
}

class _Producao extends StatelessWidget {
  final Pam? pam;
  final CulturaRef cultura;

  const _Producao({required this.pam, required this.cultura});

  @override
  Widget build(BuildContext context) {
    final pam = this.pam;
    return _Secao(
      titulo: 'Produção no município',
      fonte: pam == null ? 'IBGE PAM' : 'IBGE PAM ${pam.ano}',
      filhos: [
        if (pam == null)
          _Nota('Sem produção de ${cultura.nome} na última PAM.')
        else ...[
          _Indicadores([
            ('PRODUTIVIDADE MÉDIA', '${numeroBr(pam.produtividadeScHa)} sc/ha'),
            if (pam.areaColhidaHa != null)
              ('ÁREA COLHIDA', '${numeroBr(pam.areaColhidaHa!, 0)} ha'),
            if (pam.precoMedioSc != null)
              ('PREÇO MÉDIO RECEBIDO', '${reais(pam.precoMedioSc!)}/sc'),
          ]),
          if (pam.precoMedioSc != null)
            const _Nota(
              'Preço médio recebido = valor da produção ÷ produção, no ano '
              'da pesquisa. Não é a cotação do dia.',
            ),
        ],
      ],
    );
  }
}

class _CustoProducao extends StatelessWidget {
  final Custo? custo;
  final Pam? pam;
  final String uf;
  final CulturaRef cultura;

  const _CustoProducao({
    required this.custo,
    required this.pam,
    required this.uf,
    required this.cultura,
  });

  @override
  Widget build(BuildContext context) {
    final custo = this.custo;
    if (custo == null) {
      return _Secao(
        titulo: 'Custo de produção',
        fonte: 'CONAB',
        filhos: [
          _Nota('A CONAB não publica custo de ${cultura.nome} para $uf.'),
        ],
      );
    }
    final preco = pam?.precoMedioSc;
    final sacas = preco == null ? null : custo.sacasParaCobrir(preco);
    return _Secao(
      titulo: 'Custo de produção',
      fonte:
          'CONAB · ${custo.local}-$uf'
          '${custo.anoReferencia == null ? '' : ', ${custo.anoReferencia}'}',
      filhos: [
        _Indicadores([
          if (custo.custoOperacionalEfetivoHa != null)
            (
              'OPERACIONAL EFETIVO',
              '${reais(custo.custoOperacionalEfetivoHa!, 0)}/ha',
            ),
          if (custo.custoVariavelHa != null)
            ('VARIÁVEL', '${reais(custo.custoVariavelHa!, 0)}/ha'),
          if (custo.custoTotalHa != null)
            ('TOTAL', '${reais(custo.custoTotalHa!, 0)}/ha'),
        ]),
        if (sacas != null)
          _Nota(
            'Ao preço médio recebido de ${reais(preco!)}/sc, o '
            '${custo.nomeReferencia} se paga com ${numeroBr(sacas)} sc/ha'
            '${pam == null ? '' : ' (a média do município é ${numeroBr(pam!.produtividadeScHa)} sc/ha)'}'
            '. Local e ano da CONAB podem ser diferentes dos do IBGE.',
          ),
      ],
    );
  }
}

class _JanelaPlantio extends StatelessWidget {
  final Zarc? zarc;
  final CulturaRef cultura;

  const _JanelaPlantio({required this.zarc, required this.cultura});

  @override
  Widget build(BuildContext context) {
    final zarc = this.zarc;
    if (zarc == null) {
      return _Secao(
        titulo: 'Janela de plantio',
        fonte: 'ZARC',
        filhos: [_Nota('Sem zoneamento de ${cultura.nome} no município.')],
      );
    }
    final vinte = zarc.janelas();
    final trinta = zarc.janelas(limite: 30);
    return _Secao(
      titulo: 'Janela de plantio',
      fonte:
          'ZARC ${zarc.safra}${cultura == CulturaRef.soja ? '' : ' · 1ª safra'}',
      filhos: [
        _Indicadores([
          (
            'RISCO 20%',
            vinte.isEmpty ? '–' : vinte.map((j) => j.descricao).join('\n'),
          ),
          if (trinta.isNotEmpty && !listEquals(trinta, vinte))
            ('RISCO ATÉ 30%', trinta.map((j) => j.descricao).join('\n')),
        ]),
        const SizedBox(height: 14),
        FaixaZarc(riscos: zarc.riscos),
        const _Nota(
          'Melhor caso entre os solos e ciclos publicados para o município. '
          'Confira o solo e o ciclo do cliente na tábua do ZARC.',
        ),
      ],
    );
  }
}

class _Chuva extends StatelessWidget {
  final Clima clima;
  final String uf;

  const _Chuva({required this.clima, required this.uf});

  @override
  Widget build(BuildContext context) {
    final maior = clima.meses.fold<double>(
      1,
      (m, c) => math.max(m, c.chuvaMm ?? 0),
    );
    return _Secao(
      titulo: 'Chuva nos últimos ${clima.meses.length} meses',
      fonte: 'NASA POWER · ponto representativo de $uf',
      filhos: [
        _Indicadores([('TOTAL', '${numeroBr(clima.chuvaTotalMm, 0)} mm')]),
        const SizedBox(height: 12),
        SizedBox(
          height: 150,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final m in clima.meses)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          m.chuvaMm == null ? '–' : numeroBr(m.chuvaMm!, 0),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Cores.textoSecundario,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Container(
                          height: 100 * (m.chuvaMm ?? 0) / maior,
                          decoration: const BoxDecoration(
                            color: Cores.dupla,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(3),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          nomeMes(m.mes),
                          style: const TextStyle(
                            fontSize: 11,
                            color: Cores.textoSecundario,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const _Nota('Chuva em mm. É um ponto da UF, não a chuva da fazenda.'),
      ],
    );
  }
}

Color _corRisco(Risco r) => switch (r) {
  Risco.vinte => Cores.verde,
  Risco.trinta => const Color(0xFFE0B341),
  Risco.quarenta => const Color(0xFFD9822B),
  Risco.naoIndicado => Cores.neutro,
};

/// 36 decêndios do ano, coloridos pelo risco, com o mês embaixo.
class FaixaZarc extends StatelessWidget {
  final List<Risco> riscos;

  const FaixaZarc({super.key, required this.riscos});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < riscos.length; i++)
              Expanded(
                child: Tooltip(
                  message:
                      '${nomeDecendio(i)}: '
                      '${riscos[i].percentual == null ? 'não indicado' : 'risco ${riscos[i].percentual}%'}',
                  child: Container(
                    height: 20,
                    margin: EdgeInsets.only(left: i % 3 == 0 ? 2 : 0.5),
                    color: _corRisco(riscos[i]),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            for (var mes = 1; mes <= 12; mes++)
              Expanded(
                child: Text(
                  nomeMes(mes),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Cores.textoSecundario,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        const Wrap(
          spacing: 12,
          children: [
            _Legenda(Risco.vinte, '20%'),
            _Legenda(Risco.trinta, '30%'),
            _Legenda(Risco.quarenta, '40%'),
            _Legenda(Risco.naoIndicado, 'não indicado'),
          ],
        ),
      ],
    );
  }
}

class _Legenda extends StatelessWidget {
  final Risco risco;
  final String texto;

  const _Legenda(this.risco, this.texto);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, color: _corRisco(risco)),
        const SizedBox(width: 4),
        Text(
          texto,
          style: const TextStyle(fontSize: 12, color: Cores.textoSecundario),
        ),
      ],
    );
  }
}

Future<void> abrirEscolhaMunicipio(BuildContext context, RegiaoEstado estado) {
  return showDialog<void>(
    context: context,
    builder: (context) => _EscolhaMunicipio(estado: estado),
  );
}

class _EscolhaMunicipio extends StatefulWidget {
  final RegiaoEstado estado;

  const _EscolhaMunicipio({required this.estado});

  @override
  State<_EscolhaMunicipio> createState() => _EscolhaMunicipioState();
}

class _EscolhaMunicipioState extends State<_EscolhaMunicipio> {
  static const _maximoNaLista = 60;

  List<String>? _ufs;
  late String? _uf = widget.estado.uf;
  DadosUf? _dados;
  String _busca = '';
  String? _erro;
  bool _carregando = true;

  @override
  void initState() {
    super.initState();
    _carregarUfs();
  }

  Future<void> _carregarUfs() async {
    try {
      final indice = await widget.estado.fonte.indice();
      if (!mounted) return;
      setState(() => _ufs = indice.siglas);
      if (_uf != null && indice.ufs.containsKey(_uf)) {
        await _carregarUf(_uf!);
      } else {
        setState(() => _carregando = false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _erro = 'Sem internet e sem dados salvos no aparelho.';
        _carregando = false;
      });
    }
  }

  Future<void> _carregarUf(String uf) async {
    setState(() {
      _uf = uf;
      _dados = null;
      _carregando = true;
      _erro = null;
    });
    try {
      final dados = await widget.estado.fonte.uf(uf);
      if (!mounted || _uf != uf) return;
      setState(() {
        _dados = dados;
        _carregando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _erro = 'Não deu para carregar $uf. Verifique a internet.';
        _carregando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final encontrados = _dados?.buscar(_busca) ?? const <Municipio>[];
    return AlertDialog(
      title: const Text('Município do cliente'),
      content: SizedBox(
        width: 420,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_ufs != null)
              DropdownButtonFormField<String>(
                initialValue: _uf != null && _ufs!.contains(_uf) ? _uf : null,
                decoration: const InputDecoration(labelText: 'UF'),
                items: [
                  for (final uf in _ufs!)
                    DropdownMenuItem(value: uf, child: Text(uf)),
                ],
                onChanged: (uf) {
                  if (uf != null) _carregarUf(uf);
                },
              ),
            if (_dados != null) ...[
              const SizedBox(height: 10),
              TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Buscar município',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (t) => setState(() => _busca = t),
              ),
            ],
            const SizedBox(height: 8),
            if (_carregando) const LinearProgressIndicator(),
            if (_erro != null) Aviso(_erro!, tipo: TipoAviso.atencao),
            if (_dados != null)
              Expanded(
                child: ListView(
                  children: [
                    for (final m in encontrados.take(_maximoNaLista))
                      ListTile(
                        title: Text(m.nome),
                        onTap: () {
                          widget.estado.escolher(_dados!, m);
                          Navigator.of(context).pop();
                        },
                      ),
                    if (encontrados.length > _maximoNaLista)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Digite parte do nome para ver os demais.',
                          style: TextStyle(color: Cores.textoSecundario),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}
