import 'package:flutter/material.dart';

import 'avaliacao/avaliacao_hub_page.dart';
import 'configurador/configurador_page.dart';
import 'mercado/mercado_page.dart';
import 'roi/roi_page.dart';
import 'ui/icones_modulos.dart';

class Funcionalidade {
  final String titulo;
  final String descricao;
  final IconeModulo icone;

  /// Tela que a funcionalidade abre. Nula = ainda em breve.
  final Widget Function()? tela;

  const Funcionalidade({
    required this.titulo,
    required this.descricao,
    required this.icone,
    this.tela,
  });

  bool get emBreve => tela == null;
}

/// Funcionalidades na ordem da tela inicial, todas com o mesmo peso.
final funcionalidades = <Funcionalidade>[
  Funcionalidade(
    titulo: 'Avaliação de plantio',
    descricao: 'Plantio, fertilizante e emergência',
    icone: IconeModulo.plantio,
    tela: () => const AvaliacaoHubPage(),
  ),
  Funcionalidade(
    titulo: 'Configurador',
    descricao: 'Configuração do equipamento para cada cliente',
    icone: IconeModulo.configurador,
    tela: () => const ConfiguradorPage(),
  ),
  Funcionalidade(
    titulo: 'ROI',
    descricao: 'Retorno do investimento para o produtor',
    icone: IconeModulo.roi,
    tela: () => const RoiPage(),
  ),
  Funcionalidade(
    titulo: 'Mercado',
    descricao: 'Cotações e informações do mercado agrícola',
    icone: IconeModulo.mercado,
    tela: () => const MercadoPage(),
  ),
  const Funcionalidade(
    titulo: 'Playbook',
    descricao: 'Roteiro da visita e argumentos para o cliente',
    icone: IconeModulo.playbook,
  ),
  const Funcionalidade(
    titulo: 'Conceito',
    descricao: 'Conceitos técnicos por trás das tecnologias J.Assy',
    icone: IconeModulo.conceito,
  ),
  const Funcionalidade(
    titulo: 'Material técnico',
    descricao: 'Catálogos, manuais e fichas técnicas',
    icone: IconeModulo.materialTecnico,
  ),
  const Funcionalidade(
    titulo: 'Relatórios',
    descricao: 'Avaliações salvas e relatórios enviados',
    icone: IconeModulo.relatorios,
  ),
];
