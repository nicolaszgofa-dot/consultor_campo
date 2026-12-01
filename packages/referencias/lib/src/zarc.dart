/// Risco climático publicado em um decêndio (ZARC).
enum Risco {
  vinte(20),
  trinta(30),
  quarenta(40),
  naoIndicado(null);

  /// Probabilidade de perda, em %. Nulo = fora do zoneamento.
  final int? percentual;

  const Risco(this.percentual);

  static Risco deCodigo(String c) => switch (c) {
    '2' => vinte,
    '3' => trinta,
    '4' => quarenta,
    _ => naoIndicado,
  };
}

const _meses = [
  'jan',
  'fev',
  'mar',
  'abr',
  'mai',
  'jun',
  'jul',
  'ago',
  'set',
  'out',
  'nov',
  'dez',
];

/// Decêndio do ano, de 0 a 35 (três por mês).
String nomeDecendio(int i) => '${i % 3 + 1}º dec. ${_meses[i ~/ 3]}';

String nomeMes(int mes) => _meses[mes - 1];

/// Decêndios seguidos com risco até o limite. Pode virar o ano: de 1º dec. out
/// (27) a 2º dec. jan (1).
class Janela {
  final int inicio;
  final int fim;

  const Janela(this.inicio, this.fim);

  int get decendios => (fim - inicio) % 36 + 1;

  String get descricao => inicio == fim
      ? nomeDecendio(inicio)
      : '${nomeDecendio(inicio)} a ${nomeDecendio(fim)}';

  @override
  bool operator ==(Object other) =>
      other is Janela && other.inicio == inicio && other.fim == fim;

  @override
  int get hashCode => Object.hash(inicio, fim);

  @override
  String toString() => 'Janela($inicio, $fim)';
}

/// Janelas em que o risco publicado é no máximo [limite] (20, 30 ou 40%),
/// juntando o fim de dezembro com o começo de janeiro.
List<Janela> janelasDePlantio(List<Risco> riscos, {int limite = 20}) {
  assert(riscos.length == 36);
  final dentro = [
    for (final r in riscos) r.percentual != null && r.percentual! <= limite,
  ];
  if (!dentro.contains(true)) return const [];
  if (!dentro.contains(false)) return const [Janela(0, 35)];

  // Começa logo depois de um decêndio fora, para não partir uma janela que
  // atravessa o ano.
  final partida = dentro.indexOf(false);
  final janelas = <Janela>[];
  int? inicio;
  for (var k = 1; k <= 36; k++) {
    final i = (partida + k) % 36;
    if (dentro[i]) {
      inicio ??= i;
    } else if (inicio != null) {
      janelas.add(Janela(inicio, (i - 1) % 36));
      inicio = null;
    }
  }
  janelas.sort((a, b) => a.inicio.compareTo(b.inicio));
  return janelas;
}
